#!/usr/bin/env python3
"""Run luacheck and lua-language-server static/type analysis on Lua scripts.

Supports two modes:
  --mode changed : Fail only on diagnostics in added/modified script/**/*.lua files
                   relative to --base-ref (ideal for PRs and incremental adoption).
  --mode all     : Fail on diagnostics across all script/**/*.lua files.

Both tools run at Warning level and above. LuaLS always analyzes the whole
repository workspace (engine `ffi_ext` files contribute types the scripts use)
so cross-file `require(...)` types resolve, then filters reported diagnostics to
the target file set. luacheck and LuaLS run at the same time, and LuaLS splits
its files across one worker per CPU (`--jobs`).

The check fails closed: a LuaLS or luacheck run that crashed, was killed, or
ended without its completion report counts as a failure, never as "no issues".

lua-language-server is pinned to LUALS_VERSION. If it is not on PATH (and no
--luals-bin is given), the pinned release is downloaded once into a cache
directory, so local runs and CI see the same diagnostics.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import hmac
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Iterable, Sequence
from urllib.parse import unquote, urlparse

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _lua_ratchet  # noqa: E402
import any_annotations  # noqa: E402
import bare_functions  # noqa: E402
import catchall_aliases  # noqa: E402
import empty_tables  # noqa: E402
import exact_classes  # noqa: E402
import explicit_unknown  # noqa: E402
import libphx_stub  # noqa: E402
import loose_tables  # noqa: E402
import missing_returns  # noqa: E402
import no_unknown  # noqa: E402
import pcall_captures  # noqa: E402
import runtime_casts  # noqa: E402
import untyped_params  # noqa: E402


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_DIR = "script"
TOOLS_DIR = "tools"
FFI_EXT_DIR = "engine/lib/phx/script/ffi_ext"
FFI_COMMON_DIR = "engine/lib/phx/script/ffi_common"
META_LUA_DIR = "engine/lib/phx/script/meta"
# Engine Lua checked by LuaLS: hand-written wrappers/stubs (ffi_ext,
# ffi_common, meta_manual) plus auto-generated FFI type stubs (meta). Vendored
# libraries (e.g. lfs_ffi.lua) are not checked.
ENGINE_LUA_DIRS = (
    FFI_EXT_DIR,
    FFI_COMMON_DIR,
    "engine/lib/phx/script/meta_manual",
    META_LUA_DIR,
)
CHECKED_DIRS = (SCRIPT_DIR, TOOLS_DIR, *ENGINE_LUA_DIRS)
LUALS_VERSION = "3.19.2"
LUALS_RELEASE_URL = (
    "https://github.com/LuaLS/lua-language-server/releases/download/{v}/lua-language-server-{v}-{plat}.{ext}"
)
# Verified SHA-256 digests for the pinned LUALS_VERSION release archives.
# Update these whenever LUALS_VERSION is bumped.
LUALS_SHA256 = {
    "linux-x64": "93ad326b10f6c00911dd8c450fa098332dbd8f9f45d1052f5636a2d54479b947",
    "linux-arm64": "17b8e401a874440adeb649e5024c364f2bb9d15156c74a40e56d1ae9a1b2e4f2",
    "darwin-x64": "6f2174ece5ec63bcd9d5b22b2c902445c1cd9045fafe48c62602448ebf4c09cc",
    "darwin-arm64": "79149584320a23bd5fcd5bc31f47a1975acd8a4560a0e89036bb1016fa61687f",
    "win32-x64": "4a3dc851b3b31e7b75a23f645d1ba4a2137579a55f5fa4edbb17a3e2a6254044",
}
# LuaLS silently skips files bigger than this (Lua.workspace.preloadFileSize, KB)
# and stops loading after this many files (Lua.workspace.maxPreload).
LUALS_PRELOAD_FILE_KB = 500
LUALS_MAX_PRELOAD = 5000
LUACHECK_LINE_RE = re.compile(
    r"^(?P<file>.+?):(?P<line>\d+):(?P<col>\d+):\s+\((?P<code>[EW]\d+)\)\s+(?P<msg>.+)$"
)
SEVERITY_NAMES = {1: "error", 2: "warning", 3: "info", 4: "hint"}
CHECKLEVEL_MAX_SEVERITY = {"Error": 1, "Warning": 2, "Information": 3}
MAX_GH_ANNOTATIONS = 50


class CheckError(RuntimeError):
    """A checker did not run to completion; its silence proves nothing."""


@dataclass(frozen=True)
class Diagnostic:
    tool: str
    file: str
    line: int
    col: int
    severity: str  # "error", "warning" or "info"
    code: str
    message: str


_RESOLVED_ROOT_CACHE: tuple[Path, Path] | None = None
LuaFileSnapshot = tuple[tuple[str, str], ...]
_AnnotationSpansCache = dict[str, tuple[_lua_ratchet.AnnotationLineSpans, ...]]
_TokenizedFileCache = dict[str, tuple[list[str], untyped_params.TokenStream]]


def _resolved_repo_root() -> Path:
    global _RESOLVED_ROOT_CACHE
    cached = _RESOLVED_ROOT_CACHE
    if cached is not None and cached[0] == REPO_ROOT:
        return cached[1]
    resolved = REPO_ROOT.resolve()
    _RESOLVED_ROOT_CACHE = (REPO_ROOT, resolved)
    return resolved


def normalize_rel_path(path: Path) -> str:
    try:
        rel = path.resolve().relative_to(_resolved_repo_root())
        return rel.as_posix()
    except ValueError:
        return path.as_posix()


def uri_to_rel_path(uri: str) -> str:
    parsed = urlparse(uri)
    raw_path = unquote(parsed.path)
    # Handle Windows file:///C:/... URIs
    if len(raw_path) >= 3 and raw_path[0] == "/" and raw_path[2] == ":":
        raw_path = raw_path[1:]
    return normalize_rel_path(Path(raw_path))


def is_zero_sha(ref: str) -> bool:
    return bool(ref) and set(ref) == {"0"}


def git_diff_names(*diff_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "diff", "--name-only", "--diff-filter=ACMR", *diff_args, "--", *CHECKED_DIRS],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        check=False,
    )


def get_changed_lua_files(base_ref: str | None) -> list[str]:
    attempts: list[list[str]] = []
    if base_ref and not is_zero_sha(base_ref):
        attempts.append([f"{base_ref}...HEAD"])
        # Two-dot diff in case the merge base isn't available in a shallow clone
        attempts.append([base_ref, "HEAD"])
    attempts.append(["HEAD~1", "HEAD"])

    proc = None
    for diff_args in attempts:
        proc = git_diff_names(*diff_args)
        if proc.returncode == 0:
            break
        print(f"Warning: git diff {' '.join(diff_args)} failed: {proc.stderr.strip()}", file=sys.stderr)
    if proc is None or proc.returncode != 0:
        # Unknowable change set: check everything rather than nothing.
        raise CheckError("could not work out which Lua files changed; use --mode all")

    files = {
        rel
        for rel in (line.strip().replace("\\", "/") for line in proc.stdout.splitlines())
        if rel.endswith(".lua") and (REPO_ROOT / rel).is_file()
    }
    return sorted(files)


def list_script_lua_files() -> list[Path]:
    vendored = REPO_ROOT / SCRIPT_DIR / "jit"  # in .luarc.json's workspace.ignoreDir
    return [p for p in (REPO_ROOT / SCRIPT_DIR).rglob("*.lua") if vendored not in p.parents]


def list_checked_lua_files() -> list[Path]:
    files = list_script_lua_files()
    files.extend((REPO_ROOT / TOOLS_DIR).rglob("*.lua"))
    for extra in ENGINE_LUA_DIRS:
        files.extend((REPO_ROOT / extra).rglob("*.lua"))
    return sorted(files)


def load_checked_lua_snapshot(target_set: set[str] | None = None) -> LuaFileSnapshot:
    """Read checked Lua files once into an immutable `(rel_path, text)` snapshot."""
    entries: list[tuple[str, str]] = []
    for path in list_checked_lua_files():
        rel = normalize_rel_path(path)
        if target_set is not None and rel not in target_set:
            continue
        entries.append((rel, path.read_text(encoding="utf-8", errors="replace")))
    return tuple(entries)


def _iter_checked_lua_texts(
    files: LuaFileSnapshot | None,
    target_set: set[str] | None = None,
) -> Iterable[tuple[str, str]]:
    if files is not None:
        if target_set is None:
            return files
        return ((rel, text) for rel, text in files if rel in target_set)
    entries: list[tuple[str, str]] = []
    for path in list_checked_lua_files():
        rel = normalize_rel_path(path)
        if target_set is not None and rel not in target_set:
            continue
        entries.append((rel, path.read_text(encoding="utf-8", errors="replace")))
    return entries


def _get_annotation_spans(
    rel: str,
    text: str,
    cache: _AnnotationSpansCache | None,
) -> tuple[_lua_ratchet.AnnotationLineSpans, ...]:
    if cache is None:
        return _lua_ratchet.extract_annotation_spans(text)
    spans = cache.get(rel)
    if spans is None:
        spans = _lua_ratchet.extract_annotation_spans(text)
        cache[rel] = spans
    return spans


def _get_tokenized_file(
    rel: str,
    text: str,
    cache: _TokenizedFileCache | None,
) -> tuple[list[str], untyped_params.TokenStream]:
    if cache is None:
        return text.splitlines(), untyped_params._tokenize_stream(text)
    entry = cache.get(rel)
    if entry is None:
        entry = (text.splitlines(), untyped_params._tokenize_stream(text))
        cache[rel] = entry
    return entry


def is_checked_path(rel_file: str) -> bool:
    return any(rel_file.startswith(f"{d}/") for d in CHECKED_DIRS)


def check_preload_limits() -> None:
    """LuaLS skips oversized files and stops past maxPreload without saying so."""
    files = list_checked_lua_files()
    too_big = [p for p in files if p.stat().st_size > LUALS_PRELOAD_FILE_KB * 1024]
    if too_big:
        names = ", ".join(normalize_rel_path(p) for p in too_big)
        raise CheckError(
            f"lua-language-server would silently skip files over {LUALS_PRELOAD_FILE_KB} KB: {names}. "
            "Split them, or raise Lua.workspace.preloadFileSize in .luarc.json and LUALS_PRELOAD_FILE_KB here."
        )
    if len(files) > LUALS_MAX_PRELOAD * 0.9:
        raise CheckError(
            f"{len(files)} Lua files is close to lua-language-server's maxPreload ({LUALS_MAX_PRELOAD}); "
            "raise Lua.workspace.maxPreload in .luarc.json and LUALS_MAX_PRELOAD here."
        )


# --------------------------------------------------------------------------- missing requires

# LuaLS does not error on an unresolved `require("...")` string: it silently
# types the result as `unknown`, which also hides invalid method calls on it.
# Check every literal `require` against the runtime search paths so typos and
# renamed modules fail statically instead of crashing on a lazy code path.
REQUIRE_SEARCH_PATTERNS = (
    "script/{m}.lua",
    "script/{m}/__init__.lua",
    "script/{m}.ext.lua",
    "script/{m}.ffi.lua",
    "engine/lib/phx/script/{m}.lua",
    "engine/lib/phx/script/ffi_ext/{m}.lua",
    "engine/lib/phx/script/ffi_gen/{m}.lua",
    "engine/lib/phx/script/ffi_common/{m}.lua",
    "tools/{m}.lua",
)
BUILTIN_LUA_MODULES = frozenset({
    "ffi", "jit", "bit", "string", "table", "math", "io", "os", "debug",
    "package", "coroutine", "lfs", "jit.opt", "jit.util", "jit.v", "jit.dump",
    "jit.p", "jit.zone", "jit.bc", "table.new", "table.clear",
})
# Optional compatibility modules allowed only inside `pcall(require, "...")`.
OPTIONAL_LUA_MODULES = frozenset({
    "compat53.module",
})
REQUIRE_LITERAL_RE = re.compile(
    r"""(?<![.\w:])require\s*(?:\(\s*(["'])([^"']+)\1\s*\)|(["'])([^"']+)\3(?!\s*\.\.))"""
)
PCALL_REQUIRE_LITERAL_RE = re.compile(
    r"""(?<![.\w:])pcall\s*\(\s*require\s*,\s*(["'])([^"']+)\1\s*\)"""
)
BLOCK_COMMENT_RE = re.compile(r"--\[(=*)\[.*?\]\1\]", re.DOTALL)


def module_exists(
    module_name: str,
    repo_root: Path = REPO_ROOT,
    cache: dict[str, bool] | None = None,
) -> bool:
    if cache is not None and module_name in cache:
        return cache[module_name]
    if module_name in BUILTIN_LUA_MODULES:
        exists = True
    else:
        rel = module_name.replace(".", "/")
        exists = any((repo_root / pat.format(m=rel)).is_file() for pat in REQUIRE_SEARCH_PATTERNS)
    if cache is not None:
        cache[module_name] = exists
    return exists


def find_missing_requires(
    rel_path: str,
    text: str,
    repo_root: Path = REPO_ROOT,
    module_exists_cache: dict[str, bool] | None = None,
) -> list[Diagnostic]:
    """Every literal `require(...)` or `pcall(require, ...)` whose target module does not exist on disk."""
    if "require" not in text:
        return []
    stripped = BLOCK_COMMENT_RE.sub(lambda m: "\n" * m.group(0).count("\n"), text)
    found: list[Diagnostic] = []
    for number, line in enumerate(stripped.splitlines(), start=1):
        if "require" not in line:
            continue
        code = re.sub(r"--.*$", "", line)
        if "require" not in code:
            continue
        for match in REQUIRE_LITERAL_RE.finditer(code):
            module_name = match.group(2) if match.group(2) is not None else match.group(4)
            if not module_exists(module_name, repo_root, module_exists_cache):
                found.append(Diagnostic(
                    "require-check",
                    rel_path,
                    number,
                    match.start() + 1,
                    "error",
                    "missing-require",
                    f"module '{module_name}' not found on Lua search path",
                ))
        for match in PCALL_REQUIRE_LITERAL_RE.finditer(code):
            module_name = match.group(2)
            if module_name in OPTIONAL_LUA_MODULES:
                continue
            if not module_exists(module_name, repo_root, module_exists_cache):
                found.append(Diagnostic(
                    "require-check",
                    rel_path,
                    number,
                    match.start() + 1,
                    "error",
                    "missing-require",
                    f"module '{module_name}' not found on Lua search path",
                ))
    return found


def check_requires(
    target_set: set[str] | None,
    files: LuaFileSnapshot | None = None,
) -> list[Diagnostic]:
    found: list[Diagnostic] = []
    exists_cache: dict[str, bool] = {}
    for rel, text in _iter_checked_lua_texts(files, target_set):
        found.extend(find_missing_requires(rel, text, repo_root=REPO_ROOT, module_exists_cache=exists_cache))
    return found


# --------------------------------------------------------------------------- suppressions

# A finding is fixed, not hidden: no checker is told to look away, and no value is
# typed `any` to get past one. A cast to a real type (`--[[@as Engine]]` on an
# ffi.cast) states a fact the checker cannot see, and stays allowed.
SUPPRESSION_PATTERNS: tuple[tuple[re.Pattern[str], str], ...] = (
    (re.compile(r"---@diagnostic\b"), "a `---@diagnostic` directive hides LuaLS findings: fix them"),
    (re.compile(r"--\[=*\[\s*@diagnostic\b"),
     "a `--[[@diagnostic]]` directive hides LuaLS findings: fix them"),
    (re.compile(r"@as\s+any\b"), "`@as any` turns type checking off for a value: give it its real type"),
    (re.compile(r"---@(?:type|cast\s+\w+)\s+any(?:\[\])?\s*$"),
     "a value typed `any` is not checked: give it its real type"),
    (re.compile(r"--\s*luacheck\s*:"), "an inline `luacheck:` directive hides luacheck findings: fix them"),
)


META_MANUAL_DIR = "engine/lib/phx/script/meta_manual"
META_MANUAL_SUPPRESSION_PATTERNS: tuple[tuple[re.Pattern[str], str], ...] = (
    (
        re.compile(r"table\s*<\s*string\s*,\s*any\s*>"),
        "`table<string, any>` in meta_manual/ disables LuaLS field and nil checks: "
        "use an explicit `---@class (exact)` or typed map",
    ),
)


def suppression_files() -> list[Path]:
    return list_checked_lua_files()


def find_suppressions(rel_path: str, text: str) -> list[Diagnostic]:
    """Every line of `text` that tells a checker to look away."""
    if "any" not in text and "@diagnostic" not in text and "luacheck" not in text:
        return []
    patterns = SUPPRESSION_PATTERNS
    if rel_path.startswith(f"{META_MANUAL_DIR}/"):
        patterns = (*SUPPRESSION_PATTERNS, *META_MANUAL_SUPPRESSION_PATTERNS)
    found: list[Diagnostic] = []
    for number, line in enumerate(text.splitlines(), start=1):
        if "any" not in line and "@diagnostic" not in line and "luacheck" not in line:
            continue
        matched = False
        for pattern, message in patterns:
            match = pattern.search(line)
            if match:
                found.append(Diagnostic("suppression", rel_path, number, match.start() + 1, "error",
                                        "suppression", message))
                matched = True
                break
        if not matched:
            as_col = any_annotations.find_inline_as_any(line)
            if as_col is not None:
                found.append(Diagnostic(
                    "suppression",
                    rel_path,
                    number,
                    as_col,
                    "error",
                    "suppression",
                    "`@as` with `any` turns type checking off for a value: give it its real type",
                ))
    return found


def check_suppressions(
    target_set: set[str] | None,
    files: LuaFileSnapshot | None = None,
) -> list[Diagnostic]:
    found: list[Diagnostic] = []
    if files is not None:
        for rel, text in files:
            if target_set is not None and rel not in target_set:
                continue
            found.extend(find_suppressions(rel, text))
        return found
    for path in suppression_files():
        rel = normalize_rel_path(path)
        if target_set is not None and rel not in target_set:
            continue
        found.extend(find_suppressions(rel, path.read_text(encoding="utf-8", errors="replace")))
    return found


# --------------------------------------------------------------------------- untyped parameters


def scan_untyped_params(
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> dict[str, list[untyped_params.UntypedParam]]:
    """Every checked file's functions with parameters of no declared type."""
    found: dict[str, list[untyped_params.UntypedParam]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        # Enforce both table-literal functions and inline Class/Subclass
        # constructors globally across 100% of checked Lua files (including
        # `tools/tests/`).
        if "function" not in text:
            continue
        lines, tokens = _get_tokenized_file(rel, text, tokenized)
        hits = untyped_params.scan(
            text,
            check_table_funcs=True,
            check_class_ctors=True,
            tokens=tokens,
            lines=lines,
        )
        if hits:
            found[rel] = hits
    return found


def check_untyped_params(
    target_set: set[str] | None,
    found: dict[str, list[untyped_params.UntypedParam]] | None = None,
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (untyped_params.py): every untyped parameter fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and tokenized is None:
        hits_by_file = scan_untyped_params()
    else:
        hits_by_file = scan_untyped_params(files=files, tokenized=tokenized)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            diags.append(Diagnostic(
                "untyped-params", rel, hit.line, hit.col, "error", "untyped-param",
                f"parameter `{hit.param}` has no `---@param {hit.param} Type`"))
    return diags


# --------------------------------------------------------------------------- missing returns


_MISSING_RETURNS_PREFIXES = (
    f"{SCRIPT_DIR}/",
    f"{TOOLS_DIR}/",
    f"{FFI_EXT_DIR}/",
    f"{FFI_COMMON_DIR}/",
)


def scan_missing_returns(
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> dict[str, list[missing_returns.MissingReturn]]:
    """Every non-meta Lua file's value-returning named functions without `---@return`."""
    found: dict[str, list[missing_returns.MissingReturn]] = {}
    if files is not None:
        entries: Iterable[tuple[str, str]] = (
            (rel, text) for rel, text in files if rel.startswith(_MISSING_RETURNS_PREFIXES)
        )
    else:
        paths = list_script_lua_files()
        paths.extend((REPO_ROOT / TOOLS_DIR).rglob("*.lua"))
        paths.extend((REPO_ROOT / FFI_EXT_DIR).rglob("*.lua"))
        paths.extend((REPO_ROOT / FFI_COMMON_DIR).rglob("*.lua"))
        entries = (
            (normalize_rel_path(path), path.read_text(encoding="utf-8", errors="replace"))
            for path in sorted(paths)
        )
    for rel, text in entries:
        if "function" not in text or "return" not in text:
            continue
        lines, tokens = _get_tokenized_file(rel, text, tokenized)
        hits = missing_returns.scan(text, tokens=tokens, lines=lines)
        if hits:
            found[rel] = hits
    return found


def check_missing_returns(
    target_set: set[str] | None,
    found: dict[str, list[missing_returns.MissingReturn]] | None = None,
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (missing_returns.py): every value-returning named function without `---@return` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and tokenized is None:
        hits_by_file = scan_missing_returns()
    else:
        hits_by_file = scan_missing_returns(files=files, tokenized=tokenized)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            diags.append(Diagnostic(
                "missing-returns", rel, hit.line, hit.col, "error", "missing-return",
                f"value-returning function `{hit.name}` omits `---@return` "
                "(or `---@type fun(...)` / `---@overload fun(...)`)"))
    return diags


# --------------------------------------------------------------------------- loose tables


def scan_loose_tables(
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> dict[str, list[loose_tables.LooseTable]]:
    """Every checked file's bare `table` annotations (including auto-generated meta/)."""
    found: dict[str, list[loose_tables.LooseTable]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        spans = _get_annotation_spans(rel, text, annotation_spans)
        hits = loose_tables.scan(text, spans=spans)
        if hits:
            found[rel] = hits
    return found


def check_loose_tables(
    target_set: set[str] | None,
    found: dict[str, list[loose_tables.LooseTable]] | None = None,
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (loose_tables.py): every bare `table` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and annotation_spans is None:
        hits_by_file = scan_loose_tables()
    else:
        hits_by_file = scan_loose_tables(files=files, annotation_spans=annotation_spans)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            tag_label = "--[[@as ...]]" if hit.tag == "as" else f"---@{hit.tag}"
            diags.append(Diagnostic(
                "loose-tables", rel, hit.line, hit.col, "error", "loose-table",
                f"bare `table` in `{tag_label}` disables LuaLS field and shape checks: "
                "use a `---@class`, inline record, or `table<K, V>`"))
    return diags


# --------------------------------------------------------------------------- any annotations


def scan_any_annotations(
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> dict[str, list[any_annotations.AnyAnnotation]]:
    """Every checked file's explicit `any` type annotations (including auto-generated meta/)."""
    found: dict[str, list[any_annotations.AnyAnnotation]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        spans = _get_annotation_spans(rel, text, annotation_spans)
        hits = any_annotations.scan(text, spans=spans)
        if hits:
            found[rel] = hits
    return found


def check_any_annotations(
    target_set: set[str] | None,
    found: dict[str, list[any_annotations.AnyAnnotation]] | None = None,
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (any_annotations.py): every explicit `any` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and annotation_spans is None:
        hits_by_file = scan_any_annotations()
    else:
        hits_by_file = scan_any_annotations(files=files, annotation_spans=annotation_spans)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            tag_label = "--[[@as ...]]" if hit.tag == "as" else f"---@{hit.tag}"
            diags.append(Diagnostic(
                "any-annotations", rel, hit.line, hit.col, "error", "any-annotation",
                f"explicit `any` in `{tag_label}` disables LuaLS field, nil, and shape checks: "
                "use a concrete `---@class`, inline record, generic, or `unknown`"))
    return diags


# --------------------------------------------------------------------------- catch-all aliases


def scan_catchall_aliases(
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> dict[str, list[catchall_aliases.CatchallAlias]]:
    """Every checked file's catch-all alias (`TableVal`, `TableKey`, `TableValue`) annotations."""
    found: dict[str, list[catchall_aliases.CatchallAlias]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        spans = _get_annotation_spans(rel, text, annotation_spans)
        hits = catchall_aliases.scan(text, spans=spans)
        if hits:
            found[rel] = hits
    return found


def check_catchall_aliases(
    target_set: set[str] | None,
    found: dict[str, list[catchall_aliases.CatchallAlias]] | None = None,
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (catchall_aliases.py): every catch-all alias fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and annotation_spans is None:
        hits_by_file = scan_catchall_aliases()
    else:
        hits_by_file = scan_catchall_aliases(files=files, annotation_spans=annotation_spans)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            tag_label = "--[[@as ...]]" if hit.tag == "as" else f"---@{hit.tag}"
            diags.append(Diagnostic(
                "catchall-aliases", rel, hit.line, hit.col, "error", "catchall-alias",
                f"catch-all alias (`TableVal`/`TableKey`/`TableValue`) in `{tag_label}` disables LuaLS "
                "field, nil, and argument checks: use a concrete `---@class`, union, or `---@generic`"))
    return diags


# --------------------------------------------------------------------------- explicit unknown


def scan_explicit_unknown(
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> dict[str, list[explicit_unknown.ExplicitUnknown]]:
    """Every checked file's explicit `unknown` type annotations."""
    found: dict[str, list[explicit_unknown.ExplicitUnknown]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        spans = _get_annotation_spans(rel, text, annotation_spans)
        hits = explicit_unknown.scan(text, spans=spans)
        if hits:
            found[rel] = hits
    return found


def check_explicit_unknown(
    target_set: set[str] | None,
    found: dict[str, list[explicit_unknown.ExplicitUnknown]] | None = None,
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (explicit_unknown.py): every explicit `unknown` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and annotation_spans is None:
        hits_by_file = scan_explicit_unknown()
    else:
        hits_by_file = scan_explicit_unknown(files=files, annotation_spans=annotation_spans)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            tag_label = "--[[@as ...]]" if hit.tag == "as" else f"---@{hit.tag}"
            diags.append(Diagnostic(
                "explicit-unknown", rel, hit.line, hit.col, "error", "explicit-unknown",
                f"explicit `unknown` in `{tag_label}` erases LuaLS field, nil, and argument checks: "
                "use a concrete `---@class`, union, or `---@generic`"))
    return diags


# --------------------------------------------------------------------------- bare functions


def scan_bare_functions(
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> dict[str, list[bare_functions.BareFunction]]:
    """Every checked file's bare `function` type annotations (including auto-generated meta/)."""
    found: dict[str, list[bare_functions.BareFunction]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        spans = _get_annotation_spans(rel, text, annotation_spans)
        hits = bare_functions.scan(text, spans=spans)
        if hits:
            found[rel] = hits
    return found


def check_bare_functions(
    target_set: set[str] | None,
    found: dict[str, list[bare_functions.BareFunction]] | None = None,
    files: LuaFileSnapshot | None = None,
    annotation_spans: _AnnotationSpansCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (bare_functions.py): every bare `function` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and annotation_spans is None:
        hits_by_file = scan_bare_functions()
    else:
        hits_by_file = scan_bare_functions(files=files, annotation_spans=annotation_spans)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            tag_label = "--[[@as ...]]" if hit.tag == "as" else f"---@{hit.tag}"
            diags.append(Diagnostic(
                "bare-functions", rel, hit.line, hit.col, "error", "bare-function",
                f"bare `function` or untyped `fun(...)` parameter/vararg in `{tag_label}` disables LuaLS signature checks: "
                "use an explicit `fun(...)` signature with typed params and varargs (`...: <Type>` / concrete return) or a typed `---@class`"))
    return diags


# --------------------------------------------------------------------------- exact classes


def scan_exact_classes(
    files: LuaFileSnapshot | None = None,
) -> dict[str, list[exact_classes.NonExactClass]]:
    """Every checked file's non-exact `---@class` declarations (including auto-generated meta/)."""
    found: dict[str, list[exact_classes.NonExactClass]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        hits = exact_classes.scan(text)
        if hits:
            found[rel] = hits
    return found


def check_exact_classes(
    target_set: set[str] | None,
    found: dict[str, list[exact_classes.NonExactClass]] | None = None,
    files: LuaFileSnapshot | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (exact_classes.py): every non-exact `---@class` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None:
        hits_by_file = scan_exact_classes()
    else:
        hits_by_file = scan_exact_classes(files=files)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            diags.append(Diagnostic(
                "exact-classes", rel, hit.line, hit.col, "error", "exact-class",
                f"`---@class {hit.name}` omits `(exact)`, disabling LuaLS `inject-field` checks: "
                f"mark closed classes `---@class (exact) {hit.name}` or declare a typed `[K]` dynamic indexer"))
    return diags


# --------------------------------------------------------------------------- runtime casts


def scan_runtime_casts(
    files: LuaFileSnapshot | None = None,
) -> dict[str, list[runtime_casts.RuntimeCast]]:
    """Every checked file's unchecked runtime casts (including auto-generated meta/)."""
    found: dict[str, list[runtime_casts.RuntimeCast]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        hits = runtime_casts.scan(text, rel)
        if hits:
            found[rel] = hits
    return found


def check_runtime_casts(
    target_set: set[str] | None,
    found: dict[str, list[runtime_casts.RuntimeCast]] | None = None,
    files: LuaFileSnapshot | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (runtime_casts.py): every unchecked runtime cast fails."""
    if found is not None:
        hits_by_file = found
    elif files is None:
        hits_by_file = scan_runtime_casts()
    else:
        hits_by_file = scan_runtime_casts(files=files)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            if hit.kind == "cast":
                desc = "full-override `---@cast` bypasses LuaLS inference (use narrowing like `---@cast x -nil` or fix upstream types)"
            else:
                desc = "unchecked `--[[@as ...]]` cast bypasses LuaLS type checks (fix upstream types instead)"
            diags.append(Diagnostic("runtime-casts", rel, hit.line, hit.col, "error", "runtime-cast", desc))
    return diags


# --------------------------------------------------------------------------- pcall captures


def scan_pcall_captures(
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> dict[str, list[pcall_captures.UnannotatedPcallCapture]]:
    """Every non-meta Lua file's unannotated `pcall`/`xpcall` result captures."""
    found: dict[str, list[pcall_captures.UnannotatedPcallCapture]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        if "pcall" not in text:
            continue
        lines, tokens = _get_tokenized_file(rel, text, tokenized)
        hits = pcall_captures.scan(text, tokens=tokens, lines=lines)
        if hits:
            found[rel] = hits
    return found


def check_pcall_captures(
    target_set: set[str] | None,
    found: dict[str, list[pcall_captures.UnannotatedPcallCapture]] | None = None,
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (pcall_captures.py): every unannotated `pcall`/`xpcall` capture fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and tokenized is None:
        hits_by_file = scan_pcall_captures()
    else:
        hits_by_file = scan_pcall_captures(files=files, tokenized=tokenized)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            var_list = ", ".join(f"`{v}`" for v in hit.vars)
            diags.append(Diagnostic(
                "pcall-captures", rel, hit.line, hit.col, "error", "pcall-capture",
                f"`{hit.call}` capture {var_list} omits `---@type` (implicit `any`): "
                "add `---@type boolean, <Type>` above the capture"))
    return diags


# --------------------------------------------------------------------------- empty tables


def scan_empty_tables(
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> dict[str, list[empty_tables.EmptyTable]]:
    """Every non-meta Lua file's unannotated non-module empty local table declarations."""
    found: dict[str, list[empty_tables.EmptyTable]] = {}
    for rel, text in _iter_checked_lua_texts(files):
        if "{" not in text or "local" not in text:
            continue
        lines, tokens = _get_tokenized_file(rel, text, tokenized)
        hits = empty_tables.scan(text, tokens=tokens, lines=lines)
        if hits:
            found[rel] = hits
    return found


def check_empty_tables(
    target_set: set[str] | None,
    found: dict[str, list[empty_tables.EmptyTable]] | None = None,
    files: LuaFileSnapshot | None = None,
    tokenized: _TokenizedFileCache | None = None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (empty_tables.py): every unannotated non-module `local x = {}` fails."""
    if found is not None:
        hits_by_file = found
    elif files is None and tokenized is None:
        hits_by_file = scan_empty_tables()
    else:
        hits_by_file = scan_empty_tables(files=files, tokenized=tokenized)
    diags: list[Diagnostic] = []
    for rel in sorted(hits_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in hits_by_file[rel]:
            var_list = ", ".join(f"`{v}`" for v in hit.vars)
            diags.append(Diagnostic(
                "empty-tables", rel, hit.line, hit.col, "error", "empty-table",
                f"unannotated empty local table {var_list} (`= {{}}`): "
                "add a concrete `---@type` annotation above the declaration"))
    return diags


# --------------------------------------------------------------------------- no-unknown


def check_no_unknown(
    no_unknown_by_file: dict[str, list[Diagnostic]],
    target_set: set[str] | None,
) -> list[Diagnostic]:
    """Strict zero-tolerance check (no_unknown.py): every `no-unknown` diagnostic fails."""
    diags: list[Diagnostic] = []
    for rel in sorted(no_unknown_by_file):
        if target_set is not None and rel not in target_set:
            continue
        for hit in no_unknown_by_file[rel]:
            msg = hit.message.splitlines()[0] if hit.message else "Cannot infer type of expression."
            diags.append(Diagnostic("no-unknown", rel, hit.line, hit.col, "error", "no-unknown", msg))
    return diags


def confirm_no_unknown(
    no_unknown_by_file: dict[str, list[Diagnostic]],
    target_set: set[str] | None,
    rerun_luals: Callable[[], list[Diagnostic]] | None = None,
) -> list[Diagnostic]:
    """Run `check_no_unknown`, re-verifying once on failure to filter LuaLS hash-order flakes.

    A finding is confirmed only if it reproduces at the same (file, line, col)
    in both passes.
    """
    diags = check_no_unknown(no_unknown_by_file, target_set)
    if not diags or rerun_luals is None:
        return diags
    failing_files = sorted({d.file for d in diags})
    print(
        f"no-unknown finding(s) in {len(failing_files)} file(s): {', '.join(failing_files)}",
        flush=True,
    )
    for d in sorted(diags, key=lambda d: (d.file, d.line, d.col)):
        first_line = d.message.splitlines()[0] if d.message else ""
        print(f"  pass 1: {d.file}:{d.line}:{d.col}: ({d.code}) {first_line}", flush=True)
    print("Re-running lua-language-server once to confirm no-unknown findings...", flush=True)
    _, second_by_file = no_unknown.partition_diagnostics(rerun_luals())
    confirmed = no_unknown.intersect_findings(no_unknown_by_file, second_by_file)
    result = check_no_unknown(confirmed, target_set)
    if len(result) < len(diags):
        cleared = len(diags) - len(result)
        print(
            f"Confirmation pass cleared {cleared} of {len(diags)} pass-1 no-unknown diagnostic(s) "
            f"({len(result)} confirmed).",
            flush=True,
        )
    return result


def resolve_no_unknown_targets(
    mode: str,
    no_unknown_scope: str | None,
    target_set: set[str] | None,
    base_ref: str | None,
    get_changed_files: Callable[[str | None], list[str]] | None = None,
) -> tuple[str, set[str] | None]:
    """Resolve the effective `(scope, target_set)` for `confirm_no_unknown`."""
    effective_scope = no_unknown_scope or mode
    if mode == "changed":
        if effective_scope == "all":
            raise ValueError("--no-unknown-scope all cannot be combined with --mode changed")
        return "changed", target_set
    if effective_scope == "changed":
        finder = get_changed_lua_files if get_changed_files is None else get_changed_files
        return "changed", set(finder(base_ref))
    return "all", None


# --------------------------------------------------------------------------- .luarc.json globals

META_LUA_DIRS = (
    "engine/lib/phx/script/meta",
    "engine/lib/phx/script/meta_manual",
)
# Top-level global variable or function declaration in a ---@meta file.
# A bare `---@class Foo` without `Foo = ...` or `function Foo(...)` does not
# declare a global value in LuaLS.
META_GLOBAL_DECL_RE = re.compile(
    r"^(?:function\s+(?P<fn>[A-Za-z_]\w*)\s*\(|(?P<var>[A-Za-z_]\w*)\s*=)",
    re.MULTILINE,
)


def declared_meta_globals(meta_dirs: Iterable[Path] | None = None) -> set[str]:
    """Every global name declared as a value or function in meta/ or meta_manual/."""
    dirs = list(meta_dirs) if meta_dirs is not None else [REPO_ROOT / d for d in META_LUA_DIRS]
    declared: set[str] = set()
    for d in dirs:
        if not d.is_dir():
            continue
        for path in sorted(d.rglob("*.lua")):
            text = path.read_text(encoding="utf-8", errors="replace")
            for match in META_GLOBAL_DECL_RE.finditer(text):
                name = match.group("fn") or match.group("var")
                if name:
                    declared.add(name)
    return declared


def _luarc_global_lines(luarc_text: str) -> dict[str, int]:
    """Map each entry in `.luarc.json`'s `diagnostics.globals` to its 1-based line number."""
    lines: dict[str, int] = {}
    in_globals = False
    for number, line in enumerate(luarc_text.splitlines(), start=1):
        if not in_globals:
            if re.search(r'"diagnostics\.globals"\s*:\s*\[', line):
                in_globals = True
                after_open = line.split("[", 1)[1]
                if "]" in after_open:
                    for m in re.finditer(r'"([^"]+)"', after_open.split("]", 1)[0]):
                        lines.setdefault(m.group(1), number)
                    in_globals = False
            continue
        if "]" in line:
            for m in re.finditer(r'"([^"]+)"', line.split("]", 1)[0]):
                lines.setdefault(m.group(1), number)
            break
        for m in re.finditer(r'"([^"]+)"', line):
            lines.setdefault(m.group(1), number)
    return lines


def find_untyped_luarc_globals(
    luarc_path: Path = REPO_ROOT / ".luarc.json",
    meta_dirs: Iterable[Path] | None = None,
) -> list[Diagnostic]:
    """Every entry in `.luarc.json` `diagnostics.globals` that lacks a typed meta stub."""
    text = luarc_path.read_text(encoding="utf-8")
    data = json.loads(text)
    entries = data.get("diagnostics.globals") or []
    if not isinstance(entries, list):
        raise CheckError(f"{luarc_path}: 'diagnostics.globals' must be a list")
    declared = declared_meta_globals(meta_dirs)
    line_map = _luarc_global_lines(text)
    rel = normalize_rel_path(luarc_path)
    found: list[Diagnostic] = []
    for name in entries:
        if not isinstance(name, str):
            continue
        if name not in declared:
            found.append(Diagnostic(
                "luarc-globals",
                rel,
                line_map.get(name, 1),
                1,
                "error",
                "untyped-global",
                f"global '{name}' in .luarc.json has no typed declaration in "
                "engine/lib/phx/script/meta/ or meta_manual/: add a `---@meta` stub in "
                "meta_manual/ and remove it from diagnostics.globals",
            ))
    return found


def check_luarc_globals() -> list[Diagnostic]:
    return find_untyped_luarc_globals()


# --------------------------------------------------------------------------- .luarc.json diagnostics

LUALS_NEEDED_FILE_STATUS_VALUES = frozenset({
    "Any", "Opened", "None", "Any!", "Opened!", "None!",
})
LUALS_SEVERITY_VALUES = frozenset({
    "Error", "Warning", "Information", "Hint",
    "Error!", "Warning!", "Information!", "Hint!",
})
# Diagnostic codes registered in pinned LuaLS 3.19.2 (script/proto/diagnostic.lua).
# LuaLS validates `diagnostics.neededFileStatus` and `diagnostics.severity` with
# `Type.Hash`, silently discarding the entire table if any single key is invalid.
# Update this set whenever LUALS_VERSION is bumped.
LUALS_DIAGNOSTIC_CODES = frozenset({
    "ambiguity-1",
    "assign-type-mismatch",
    "await-in-sync",
    "cast-local-type",
    "cast-type-mismatch",
    "circle-doc-class",
    "close-non-object",
    "code-after-break",
    "codestyle-check",
    "count-down-loop",
    "deprecated",
    "different-requires",
    "discard-returns",
    "doc-field-no-class",
    "duplicate-doc-alias",
    "duplicate-doc-field",
    "duplicate-doc-param",
    "duplicate-index",
    "duplicate-set-field",
    "empty-block",
    "global-element",
    "global-in-nil-env",
    "incomplete-signature-doc",
    "inject-field",
    "invisible",
    "lowercase-global",
    "missing-fields",
    "missing-global-doc",
    "missing-local-export-doc",
    "missing-parameter",
    "missing-return",
    "missing-return-value",
    "name-style-check",
    "need-check-nil",
    "newfield-call",
    "newline-call",
    "no-unknown",
    "not-yieldable",
    "param-type-mismatch",
    "redefined-local",
    "redundant-parameter",
    "redundant-return",
    "redundant-return-value",
    "redundant-value",
    "return-type-mismatch",
    "spell-check",
    "trailing-space",
    "unbalanced-assignments",
    "undefined-doc-class",
    "undefined-doc-name",
    "undefined-doc-param",
    "undefined-env-child",
    "undefined-field",
    "undefined-global",
    "unknown-cast-variable",
    "unknown-diag-code",
    "unknown-operator",
    "unreachable-code",
    "unused-function",
    "unused-label",
    "unused-local",
    "unused-vararg",
})


def load_luals_diagnostic_codes(luals_bin: str | None = None) -> frozenset[str]:
    """Return valid LuaLS diagnostic codes from the installed LuaLS, else the pinned 3.19.2 set."""
    if luals_bin:
        diag_lua = Path(luals_bin).resolve().parent.parent / "script" / "proto" / "diagnostic.lua"
        if diag_lua.is_file():
            text = diag_lua.read_text(encoding="utf-8", errors="replace")
            no_comments = "\n".join(re.sub(r"--.*$", "", line) for line in text.splitlines())
            codes: set[str] = set()
            for block in re.findall(r"m\.register\s*\{(.*?)\}", no_comments, re.DOTALL):
                codes.update(re.findall(r"""['"]([a-z0-9-]+)['"]""", block))
            if codes:
                return frozenset(codes)
    return LUALS_DIAGNOSTIC_CODES


def _luarc_object_key_lines(luarc_text: str, section_key: str) -> tuple[int, dict[str, int]]:
    """Return (section_line, key -> 1-based line) for a JSON object section in `.luarc.json`."""
    section_line = 1
    lines: dict[str, int] = {}
    in_section = False
    section_pat = re.compile(rf'"{re.escape(section_key)}"\s*:\s*\{{')
    key_pat = re.compile(r'^\s*"([^"]+)"\s*:')
    for number, line in enumerate(luarc_text.splitlines(), start=1):
        if not in_section:
            if section_pat.search(line):
                section_line = number
                in_section = True
                if "}" in line.split("{", 1)[1]:
                    in_section = False
            continue
        if "}" in line:
            before_close = line.split("}", 1)[0]
            m = key_pat.match(before_close)
            if m:
                lines.setdefault(m.group(1), number)
            break
        m = key_pat.match(line)
        if m:
            lines.setdefault(m.group(1), number)
    return section_line, lines


def find_invalid_luarc_diagnostics(
    luarc_path: Path = REPO_ROOT / ".luarc.json",
    valid_codes: Iterable[str] | None = None,
    luals_bin: str | None = None,
) -> list[Diagnostic]:
    """Validate `.luarc.json` `diagnostics.neededFileStatus` and `diagnostics.severity`."""
    text = luarc_path.read_text(encoding="utf-8")
    data = json.loads(text)
    rel = normalize_rel_path(luarc_path)
    allowed_codes = frozenset(valid_codes) if valid_codes is not None else load_luals_diagnostic_codes(luals_bin)
    found: list[Diagnostic] = []

    nfs = data.get("diagnostics.neededFileStatus")
    sev = data.get("diagnostics.severity")
    nfs_sec_line, nfs_lines = _luarc_object_key_lines(text, "diagnostics.neededFileStatus")
    sev_sec_line, sev_lines = _luarc_object_key_lines(text, "diagnostics.severity")

    if not isinstance(nfs, dict):
        found.append(Diagnostic(
            "luarc-diagnostics",
            rel,
            nfs_sec_line,
            1,
            "error",
            "invalid-luarc-diagnostics",
            "'diagnostics.neededFileStatus' in .luarc.json must be a JSON object",
        ))
    if not isinstance(sev, dict):
        found.append(Diagnostic(
            "luarc-diagnostics",
            rel,
            sev_sec_line,
            1,
            "error",
            "invalid-luarc-diagnostics",
            "'diagnostics.severity' in .luarc.json must be a JSON object",
        ))

    if isinstance(nfs, dict):
        for key, val in nfs.items():
            line = nfs_lines.get(key, nfs_sec_line)
            if key not in allowed_codes:
                found.append(Diagnostic(
                    "luarc-diagnostics",
                    rel,
                    line,
                    1,
                    "error",
                    "unknown-luarc-diagnostic",
                    f"unknown diagnostic code '{key}' in diagnostics.neededFileStatus "
                    f"(not recognized by LuaLS {LUALS_VERSION}; invalid keys cause LuaLS to "
                    "silently discard the entire diagnostics.neededFileStatus table)",
                ))
            if not isinstance(val, str) or val not in LUALS_NEEDED_FILE_STATUS_VALUES:
                allowed_str = ", ".join(sorted(LUALS_NEEDED_FILE_STATUS_VALUES))
                found.append(Diagnostic(
                    "luarc-diagnostics",
                    rel,
                    line,
                    1,
                    "error",
                    "invalid-luarc-diagnostics",
                    f"invalid value {val!r} for '{key}' in diagnostics.neededFileStatus "
                    f"(expected one of: {allowed_str})",
                ))

    if isinstance(sev, dict):
        for key, val in sev.items():
            line = sev_lines.get(key, sev_sec_line)
            if key not in allowed_codes:
                found.append(Diagnostic(
                    "luarc-diagnostics",
                    rel,
                    line,
                    1,
                    "error",
                    "unknown-luarc-diagnostic",
                    f"unknown diagnostic code '{key}' in diagnostics.severity "
                    f"(not recognized by LuaLS {LUALS_VERSION}; invalid keys cause LuaLS to "
                    "silently discard the entire diagnostics.severity table)",
                ))
            if not isinstance(val, str) or val not in LUALS_SEVERITY_VALUES:
                allowed_str = ", ".join(sorted(LUALS_SEVERITY_VALUES))
                found.append(Diagnostic(
                    "luarc-diagnostics",
                    rel,
                    line,
                    1,
                    "error",
                    "invalid-luarc-diagnostics",
                    f"invalid value {val!r} for '{key}' in diagnostics.severity "
                    f"(expected one of: {allowed_str})",
                ))

    if isinstance(nfs, dict) and isinstance(sev, dict):
        only_nfs = sorted(set(nfs) - set(sev))
        only_sev = sorted(set(sev) - set(nfs))
        for key in only_nfs:
            found.append(Diagnostic(
                "luarc-diagnostics",
                rel,
                nfs_lines.get(key, nfs_sec_line),
                1,
                "error",
                "luarc-diagnostics-mismatch",
                f"diagnostic '{key}' is in diagnostics.neededFileStatus but missing from diagnostics.severity "
                "(keep both tables in sync)",
            ))
        for key in only_sev:
            found.append(Diagnostic(
                "luarc-diagnostics",
                rel,
                sev_lines.get(key, sev_sec_line),
                1,
                "error",
                "luarc-diagnostics-mismatch",
                f"diagnostic '{key}' is in diagnostics.severity but missing from diagnostics.neededFileStatus "
                "(keep both tables in sync)",
            ))

    return found


def check_luarc_diagnostics(luals_bin: str | None = None) -> list[Diagnostic]:
    return find_invalid_luarc_diagnostics(luals_bin=luals_bin)


# --------------------------------------------------------------------------- global namespace sync

GLOBALS_META_REL = "engine/lib/phx/script/meta_manual/Globals.lua"
NAMESPACE_CLASSES = {
    "Enums": "EnumsNamespace",
    "Config": "ConfigNamespace",
    "GameState": "GameStateNamespace",
    "Render": "RenderNamespace",
    "UI": "UINamespace",
    "UICore": "UICoreNamespace",
    "UIComponent": "UIComponentNamespace",
}
META_CLASS_RE = re.compile(r"^---@class(?:\s*\([^)]*\))?\s+([A-Za-z_]\w*)\b")
META_FIELD_RE = re.compile(r"^---@field\s+(?:public\s+)?([A-Za-z_]\w*)\??\b")


def declared_namespace_keys(globals_path: Path) -> tuple[dict[str, set[str]], dict[str, int]]:
    """Return (namespace -> declared top-level field names, namespace -> 1-based class line)."""
    class_to_ns = {cls: ns for ns, cls in NAMESPACE_CLASSES.items()}
    declared: dict[str, set[str]] = {ns: set() for ns in NAMESPACE_CLASSES}
    class_lines: dict[str, int] = {}
    current_ns: str | None = None
    for lineno, line in enumerate(globals_path.read_text(encoding="utf-8", errors="replace").splitlines(), start=1):
        m_cls = META_CLASS_RE.match(line)
        if m_cls:
            current_ns = class_to_ns.get(m_cls.group(1))
            if current_ns is not None:
                class_lines[current_ns] = lineno
            continue
        if current_ns is not None:
            m_fld = META_FIELD_RE.match(line)
            if m_fld:
                declared[current_ns].add(m_fld.group(1))
            elif not line.startswith("---"):
                current_ns = None
    return declared, class_lines


def _scan_prefixed_keys(
    files: Iterable[Path],
    prefix: str,
    repo_root: Path,
    include_methods: bool = False,
) -> dict[str, str]:
    keys: dict[str, str] = {}
    assign_re = re.compile(rf"^{re.escape(prefix)}\.([A-Za-z_]\w*)(?:\s*=|\s*\.)")
    fn_re = re.compile(rf"^function\s+{re.escape(prefix)}[:.]([A-Za-z_]\w*)\s*\(") if include_methods else None
    for path in files:
        rel = path.relative_to(repo_root).as_posix()
        for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
            m = assign_re.match(line)
            if m:
                keys.setdefault(m.group(1), rel)
            elif fn_re:
                m2 = fn_re.match(line)
                if m2:
                    keys.setdefault(m2.group(1), rel)
    return keys


def _scan_gamestate_keys(gamestate_path: Path, repo_root: Path) -> dict[str, str]:
    keys: dict[str, str] = {}
    if not gamestate_path.is_file():
        return keys
    rel = gamestate_path.relative_to(repo_root).as_posix()
    in_root_table = False
    for line in gamestate_path.read_text(encoding="utf-8", errors="replace").splitlines():
        if not in_root_table:
            if re.match(r"^GameState\s*=\s*\{", line):
                in_root_table = True
                continue
        else:
            if line.startswith("}"):
                in_root_table = False
                continue
            m_tbl = re.match(r"^\s+([A-Za-z_]\w*)\s*=", line)
            if m_tbl:
                keys.setdefault(m_tbl.group(1), rel)
            continue
        m_assign = re.match(r"^GameState\.([A-Za-z_]\w*)\s*=", line)
        if m_assign:
            keys.setdefault(m_assign.group(1), rel)
            continue
        m_fn = re.match(r"^function\s+GameState[:.]([A-Za-z_]\w*)\s*\(", line)
        if m_fn:
            keys.setdefault(m_fn.group(1), rel)
    return keys


def expected_namespace_keys(repo_root: Path = REPO_ROOT) -> dict[str, dict[str, str]]:
    """Collect expected top-level keys for each global namespace from script/."""
    expected: dict[str, dict[str, str]] = {ns: {} for ns in NAMESPACE_CLASSES}

    enums_dir = repo_root / "script" / "Enums"
    if enums_dir.is_dir():
        expected["Enums"] = _scan_prefixed_keys(sorted(enums_dir.glob("*.lua")), "Enums", repo_root)

    config_dir = repo_root / "script" / "Config"
    if config_dir.is_dir():
        config_files = [
            p for p in sorted(config_dir.rglob("*.lua"))
            if "Rulesets" not in p.parts and "Scenarios" not in p.parts and p.name != "__init__.lua"
        ]
        expected["Config"] = _scan_prefixed_keys(config_files, "Config", repo_root, include_methods=True)

    expected["GameState"] = _scan_gamestate_keys(repo_root / "script" / "Types" / "GameState.lua", repo_root)

    render_dir = repo_root / "script" / "Render"
    if render_dir.is_dir():
        for p in sorted(render_dir.iterdir()):
            if p.is_file() and p.suffix == ".lua":
                expected["Render"][p.stem] = p.relative_to(repo_root).as_posix()
            elif p.is_dir():
                expected["Render"][p.name] = p.relative_to(repo_root).as_posix()

    ui_dir = repo_root / "script" / "UI"
    if ui_dir.is_dir():
        for p in sorted(ui_dir.iterdir()):
            if p.is_file() and p.suffix == ".lua":
                expected["UI"][p.stem] = p.relative_to(repo_root).as_posix()
            elif p.is_dir():
                expected["UI"][p.name] = p.relative_to(repo_root).as_posix()

    hmgui_dir = ui_dir / "HmGui"
    if (hmgui_dir / "UICore").is_dir():
        expected["UICore"] = _scan_prefixed_keys(sorted((hmgui_dir / "UICore").glob("*.lua")), "UICore", repo_root)
    if (hmgui_dir / "Components").is_dir():
        expected["UIComponent"] = _scan_prefixed_keys(
            sorted((hmgui_dir / "Components").rglob("*.lua")), "UIComponent", repo_root
        )

    return expected


def find_namespace_drift(repo_root: Path = REPO_ROOT) -> list[Diagnostic]:
    """Every runtime top-level namespace key missing from meta_manual/Globals.lua."""
    globals_path = repo_root / GLOBALS_META_REL
    if not globals_path.is_file():
        raise CheckError(f"missing global type stub: {globals_path}")
    declared, class_lines = declared_namespace_keys(globals_path)
    expected = expected_namespace_keys(repo_root)
    found: list[Diagnostic] = []
    for ns, cls_name in NAMESPACE_CLASSES.items():
        if ns not in class_lines:
            found.append(Diagnostic(
                "namespace-sync",
                GLOBALS_META_REL,
                1,
                1,
                "error",
                "namespace-drift",
                f"missing `---@class (exact) {cls_name}` declaration for global namespace '{ns}'",
            ))
            continue
        line = class_lines[ns]
        for key in sorted(set(expected[ns]) - declared[ns]):
            source_rel = expected[ns][key]
            found.append(Diagnostic(
                "namespace-sync",
                GLOBALS_META_REL,
                line,
                1,
                "error",
                "namespace-drift",
                f"global namespace '{ns}' is missing key '{key}' (defined in {source_rel}): "
                f"add `---@field {key} ...` to `{cls_name}` in {GLOBALS_META_REL}",
            ))
    return found


def check_namespace_sync() -> list[Diagnostic]:
    return find_namespace_drift()


# --------------------------------------------------------------------------- libphx stub sync


def check_libphx_stub_sync(repo_root: Path = REPO_ROOT) -> list[Diagnostic]:
    """Verify `meta_manual/LibPhx.lua` matches `ffi.cdef` and `ffi_common/` symbols exist."""
    findings = libphx_stub.check_libphx_stub(repo_root) + libphx_stub.check_ffi_common_symbols(repo_root)
    return [
        Diagnostic("libphx-stub", f.file, f.line, f.col, "error", f.code, f.message)
        for f in findings
    ]


# --------------------------------------------------------------------------- luacheck


def parse_luacheck_output(stdout: str) -> list[Diagnostic]:
    diagnostics: list[Diagnostic] = []
    for line in stdout.splitlines():
        m = LUACHECK_LINE_RE.match(line.strip())
        if not m:
            continue
        code = m.group("code")
        rel_file = m.group("file").replace("\\", "/")
        if rel_file.startswith("./"):
            rel_file = rel_file[2:]
        diagnostics.append(
            Diagnostic(
                tool="luacheck",
                file=rel_file,
                line=int(m.group("line")),
                col=int(m.group("col")),
                severity="error" if code.startswith("E") else "warning",
                code=code,
                message=m.group("msg"),
            )
        )
    return diagnostics


def run_luacheck(target_files: list[str] | None) -> list[Diagnostic]:
    luacheck_bin = shutil.which("luacheck")
    if not luacheck_bin:
        raise CheckError("luacheck executable not found on PATH (or pass --skip-luacheck)")

    if target_files is not None:
        targets = [f for f in target_files if not f.startswith(f"{META_LUA_DIR}/")]
        if not targets:
            return []
    else:
        targets = [SCRIPT_DIR, TOOLS_DIR, FFI_EXT_DIR, FFI_COMMON_DIR]
    cmd = [
        luacheck_bin,
        "--config",
        str(REPO_ROOT / ".luacheckrc"),
        "--no-color",
        "--codes",
        "--formatter",
        "plain",
        *targets,
    ]
    proc = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, check=False)
    return interpret_luacheck(proc.returncode, proc.stdout, proc.stderr)


def interpret_luacheck(returncode: int, stdout: str, stderr: str) -> list[Diagnostic]:
    # Exit codes: 0 clean, 1 warnings, 2 errors, 3 fatal (I/O, bad config), 4+ crash.
    if returncode not in (0, 1, 2):
        raise CheckError(f"luacheck failed with exit code {returncode}:\n{stderr}\n{stdout}")
    diagnostics = parse_luacheck_output(stdout)
    if returncode != 0 and not diagnostics:
        raise CheckError(
            f"luacheck exited with {returncode} but no diagnostic could be parsed from its output:\n{stdout}\n{stderr}"
        )
    if returncode == 0 and diagnostics:
        raise CheckError("luacheck reported issues but exited 0; its output format may have changed")
    return diagnostics


# --------------------------------------------------------------------------- lua-language-server


def luals_platform() -> tuple[str, str, str]:
    """(release platform tag, archive extension, binary name) for this machine."""
    system = platform.system()
    machine = platform.machine().lower()
    arch = "arm64" if machine in ("arm64", "aarch64") else "x64"
    if system == "Windows":
        return "win32-x64", "zip", "lua-language-server.exe"
    if system == "Darwin":
        return f"darwin-{arch}", "tar.gz", "lua-language-server"
    return f"linux-{arch}", "tar.gz", "lua-language-server"


def default_luals_dir() -> Path:
    base = os.environ.get("XDG_CACHE_HOME") or (
        os.environ.get("LOCALAPPDATA") if platform.system() == "Windows" else None
    )
    return Path(base or Path.home() / ".cache") / "meridian" / f"lua-language-server-{LUALS_VERSION}"


def _extract_zip_safely(zf: zipfile.ZipFile, dest: Path) -> None:
    dest_root = dest.resolve()
    for info in zf.infolist():
        name = info.filename
        parts = re.split(r"[/\\]", name)
        member_path = Path(name)
        if (
            member_path.is_absolute()
            or name.startswith(("/", "\\"))
            or (len(name) >= 2 and name[1] == ":")
            or ".." in parts
        ):
            raise CheckError(f"unsafe path in lua-language-server zip archive: {name!r}")
        resolved = (dest_root / member_path).resolve()
        if not resolved.is_relative_to(dest_root):
            raise CheckError(f"zip archive member escapes extraction directory: {name!r}")
    zf.extractall(dest)


def install_luals(dest: Path) -> Path:
    plat, ext, exe = luals_platform()
    binary = dest / "bin" / exe
    if binary.is_file():
        return binary
    expected_sha256 = LUALS_SHA256.get(plat)
    if not expected_sha256:
        raise CheckError(
            f"no pinned SHA-256 digest in LUALS_SHA256 for lua-language-server {LUALS_VERSION} platform {plat!r}"
        )
    url = LUALS_RELEASE_URL.format(v=LUALS_VERSION, plat=plat, ext=ext)
    print(f"Downloading lua-language-server {LUALS_VERSION} ({plat}) into {dest} ...")
    staging = Path(tempfile.mkdtemp(prefix="luals_dl_", dir=dest.parent if dest.parent.exists() else None))
    try:
        archive = staging / f"luals.{ext}"
        hasher = hashlib.sha256()
        with urllib.request.urlopen(url, timeout=120) as resp, open(archive, "wb") as fh:
            while chunk := resp.read(65536):
                fh.write(chunk)
                hasher.update(chunk)
        actual_sha256 = hasher.hexdigest()
        if not hmac.compare_digest(actual_sha256, expected_sha256.lower()):
            raise CheckError(
                f"SHA-256 mismatch for lua-language-server {LUALS_VERSION} ({plat}) from {url}; "
                f"expected {expected_sha256.lower()} (from LUALS_SHA256), got {actual_sha256}"
            )
        unpacked = staging / "unpacked"
        if ext == "zip":
            with zipfile.ZipFile(archive) as zf:
                _extract_zip_safely(zf, unpacked)
        else:
            with tarfile.open(archive) as tf:
                if hasattr(tarfile, "data_filter"):
                    tf.extractall(unpacked, filter="data")
                else:
                    tf.extractall(unpacked)
        if not (unpacked / "bin" / exe).is_file():
            raise CheckError(f"downloaded lua-language-server archive has no bin/{exe}: {url}")
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists():
            shutil.rmtree(dest)
        shutil.move(str(unpacked), dest)
    finally:
        shutil.rmtree(staging, ignore_errors=True)
    return binary


def resolve_luals(luals_bin: str | None, luals_dir: Path, allow_install: bool) -> str:
    if luals_bin:
        resolved = shutil.which(luals_bin) or (luals_bin if Path(luals_bin).is_file() else None)
        if not resolved:
            raise CheckError(f"lua-language-server executable not found: {luals_bin}")
        return resolved
    _, _, exe = luals_platform()
    cached = luals_dir / "bin" / exe
    if cached.is_file():
        return str(cached)
    on_path = shutil.which("lua-language-server")
    if on_path and luals_version(on_path) == LUALS_VERSION:
        return on_path
    if allow_install:
        return str(install_luals(luals_dir))
    if on_path:
        return on_path  # wrong version; main() warns
    raise CheckError("lua-language-server not found on PATH or in the cache, and --no-install was given")


def luals_version(binary: str) -> str:
    proc = subprocess.run([binary, "--version"], capture_output=True, text=True, check=False)
    return proc.stdout.strip() or proc.stderr.strip()


def run_luals(
    luals_bin: str,
    target_set: set[str] | None,
    checklevel: str,
    jobs: int,
) -> list[Diagnostic]:
    with tempfile.TemporaryDirectory(prefix="luals_check_") as tmpdir:
        out_path = Path(tmpdir) / "check.json"
        cmd = [
            luals_bin,
            "--check",
            str(REPO_ROOT),
            "--configpath",
            str(REPO_ROOT / ".luarc.json"),
            f"--checklevel={checklevel}",
            f"--check_out_path={out_path}",
            f"--logpath={tmpdir}",
            f"--num_threads={jobs}",
            # Completion is recognised by LuaLS's English summary line.
            "--locale=en-us",
            # JSON only: no pretty-printed source snippets in the output, so a
            # line of Lua can't be mistaken for LuaLS's own messages.
            "--check_format=json",
        ]
        proc = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, check=False)
        partials_missing = [
            i for i in range(1, jobs + 1) if jobs > 1 and not (Path(tmpdir) / f"check-partial-{i}.json").is_file()
        ]
        report_file = out_path / "check.json" if out_path.is_dir() else out_path
        report = report_file.read_text(encoding="utf-8") if report_file.is_file() else None
        return interpret_luals(proc.returncode, proc.stdout + proc.stderr, report, partials_missing, target_set, checklevel)


def interpret_luals(
    returncode: int,
    output: str,
    report: str | None,
    partials_missing: list[int],
    target_set: set[str] | None,
    checklevel: str,
) -> list[Diagnostic]:
    # LuaLS catches a crash inside its check loop, prints the traceback, and then
    # reports whatever it had diagnosed so far as a complete, successful run.
    if re.search(r"^stack traceback:", output, re.MULTILINE):
        raise CheckError(f"lua-language-server crashed during the check:\n{output}")
    if partials_missing:
        raise CheckError(
            f"lua-language-server worker(s) {partials_missing} wrote no results (killed or crashed):\n{output}"
        )
    if "Diagnosis complete" not in output:
        raise CheckError(f"lua-language-server ended without its completion report (exit {returncode}):\n{output}")
    if returncode not in (0, 1):
        raise CheckError(f"lua-language-server exited with code {returncode}:\n{output}")
    if report is None:
        raise CheckError(f"lua-language-server wrote no report file:\n{output}")

    data = json.loads(report.strip() or "{}")
    if isinstance(data, list) and not data:
        data = {}  # LuaLS serialises an empty result table as []
    if not isinstance(data, dict):
        raise CheckError(f"unexpected lua-language-server report format: {type(data).__name__}")

    raw_count = sum(len(entries or []) for entries in data.values())
    if returncode == 1 and raw_count == 0:
        raise CheckError(f"lua-language-server exited 1 but reported no diagnostics (a worker failed?):\n{output}")

    max_severity = CHECKLEVEL_MAX_SEVERITY[checklevel]
    diagnostics: list[Diagnostic] = []
    for uri, entries in data.items():
        rel_file = uri_to_rel_path(uri)
        if not is_checked_path(rel_file):
            continue
        if target_set is not None and rel_file not in target_set:
            continue
        for item in entries or []:
            sev_num = int(item.get("severity", 2))
            if sev_num > max_severity:
                continue
            start = item.get("range", {}).get("start", {})
            diagnostics.append(
                Diagnostic(
                    tool="lua-language-server",
                    file=rel_file,
                    line=int(start.get("line", 0)) + 1,
                    col=int(start.get("character", 0)) + 1,
                    severity=SEVERITY_NAMES.get(sev_num, "warning"),
                    code=str(item.get("code", "luals")),
                    message=str(item.get("message", "")).replace("\r\n", "\n").strip(),
                )
            )
    return diagnostics


# --------------------------------------------------------------------------- reporting


def escape_gh_message(msg: str) -> str:
    return msg.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def escape_gh_property(value: str) -> str:
    return escape_gh_message(value).replace(":", "%3A").replace(",", "%2C")


def emit_annotations(diagnostics: Iterable[Diagnostic]) -> None:
    if os.environ.get("GITHUB_ACTIONS") != "true":
        return
    for idx, d in enumerate(diagnostics):
        if idx >= MAX_GH_ANNOTATIONS:
            print(
                f"::notice::Additional diagnostics omitted from annotations (showing first {MAX_GH_ANNOTATIONS}). "
                "See job log for full output."
            )
            break
        level = "error" if d.severity == "error" else "warning"
        title = escape_gh_property(f"{d.tool} ({d.code})")
        print(f"::{level} file={escape_gh_property(d.file)},line={d.line},col={d.col},title={title}::{escape_gh_message(d.message)}")


def write_step_summary(
    mode: str,
    target_files: list[str] | None,
    luacheck_diags: list[Diagnostic],
    luals_diags: list[Diagnostic],
    failures: list[str],
    suppression_diags: Sequence[Diagnostic] = (),
    no_unknown_scope: str | None = None,
) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not summary_path:
        return

    all_diags = luacheck_diags + luals_diags + list(suppression_diags)
    errors = sum(1 for d in all_diags if d.severity == "error")
    warnings = len(all_diags) - errors
    scope_desc = f"{len(target_files)} changed Lua file(s)" if target_files is not None else "all files in `script/` and `tools/`"
    scope_flags = f"`--mode {mode}`"
    if no_unknown_scope and no_unknown_scope != mode:
        scope_flags += f", `--no-unknown-scope {no_unknown_scope}`"

    lines = [
        "## Lua Static & Type Analysis",
        "",
        f"- **Scope:** {scope_desc} ({scope_flags})",
        f"- **luacheck:** {len(luacheck_diags)} issue(s)",
        f"- **lua-language-server:** {len(luals_diags)} issue(s)",
        f"- **suppressions, untyped parameters, missing returns, loose tables, any annotations, bare functions, exact classes, runtime casts, pcall captures, empty tables, and no-unknown:** {len(suppression_diags)}",
        f"- **Total:** {errors} error(s), {warnings} warning(s)",
        "",
    ]
    for failure in failures:
        lines.append(f"> **Check did not complete:** {failure.splitlines()[0]}")
    if all_diags:
        lines.extend([
            "| Tool | Severity | Location | Code | Message |",
            "|------|----------|----------|------|---------|",
        ])
        for d in all_diags[:100]:
            safe_msg = d.message.replace("\n", " ").replace("|", "\\|")
            lines.append(f"| `{d.tool}` | {d.severity} | `{d.file}:{d.line}:{d.col}` | `{d.code}` | {safe_msg} |")
        if len(all_diags) > 100:
            lines.append(f"\n_...and {len(all_diags) - 100} more issue(s) in the workflow log._")
    elif not failures:
        lines.append("All checks passed with no errors or warnings.")

    with open(summary_path, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


# --------------------------------------------------------------------------- main


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run luacheck and lua-language-server checks.")
    parser.add_argument("--mode", choices=["changed", "all"], default="changed")
    parser.add_argument(
        "--no-unknown-scope",
        choices=["changed", "all"],
        default=None,
        help="Scope for the no-unknown check and confirmation pass (default: matches --mode)",
    )
    parser.add_argument(
        "--base-ref",
        default=None,
        help="Git base ref/SHA for --mode changed or --no-unknown-scope changed",
    )
    parser.add_argument("--checklevel", choices=list(CHECKLEVEL_MAX_SEVERITY), default="Warning")
    parser.add_argument(
        "--luals-bin",
        default=None,
        help="lua-language-server binary (default: the pinned version from the cache, else PATH, else download)",
    )
    parser.add_argument("--luals-dir", type=Path, default=None, help="Where the pinned lua-language-server lives")
    parser.add_argument("--no-install", action="store_true", help="Never download lua-language-server")
    parser.add_argument("--install-only", action="store_true", help="Download the pinned lua-language-server and exit")
    parser.add_argument("--print-luals-version", action="store_true", help="Print the pinned LuaLS version and exit")
    parser.add_argument(
        "--jobs",
        type=int,
        default=os.cpu_count() or 1,
        help="lua-language-server worker processes (default: CPU count)",
    )
    parser.add_argument("--skip-luacheck", action="store_true")
    parser.add_argument("--skip-luals", action="store_true")
    parser.add_argument(
        "--skip-python-checks",
        action="store_true",
        help="Skip the pure-Python checks (requires, suppressions, ratchets, and sync checks)",
    )
    args = parser.parse_args(argv)

    if args.print_luals_version:
        print(LUALS_VERSION)
        return 0
    luals_dir = args.luals_dir or default_luals_dir()
    if args.install_only:
        print(install_luals(luals_dir))
        return 0
    jobs = max(1, args.jobs)

    target_files: list[str] | None = None
    target_set: set[str] | None = None
    if args.mode == "changed":
        target_files = get_changed_lua_files(args.base_ref)
        if not target_files:
            early_diags = (
                []
                if args.skip_python_checks
                else check_luarc_globals() + check_luarc_diagnostics() + check_libphx_stub_sync()
            )
            if early_diags:
                print("\n=== .luarc.json config & libphx stub sync ===")
                for d in early_diags:
                    print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
                emit_annotations(early_diags)
                write_step_summary(args.mode, [], [], [], [], early_diags)
                print(f"\nLua static analysis FAILED with {len(early_diags)} issue(s).", file=sys.stderr)
                return 1
            print("No changed Lua files under " + ", ".join(CHECKED_DIRS) + "; skipping static analysis.")
            write_step_summary(args.mode, [], [], [], [])
            return 0
        target_set = set(target_files)
        print(f"Checking {len(target_files)} changed Lua file(s):")
        for f in target_files:
            print(f"  - {f}")
    else:
        print("Checking all Lua files under script/ and tools/...")

    try:
        no_unknown_scope, no_unknown_target_set = resolve_no_unknown_targets(
            args.mode, args.no_unknown_scope, target_set, args.base_ref
        )
    except ValueError as e:
        parser.error(str(e))
    if args.mode == "all" and no_unknown_scope == "changed":
        assert no_unknown_target_set is not None
        if no_unknown_target_set:
            print(f"Scoping no-unknown check to {len(no_unknown_target_set)} changed Lua file(s):")
            for f in sorted(no_unknown_target_set):
                print(f"  - {f}")
        else:
            print("Scoping no-unknown check to 0 changed Lua file(s).")

    luals_bin: str | None = None
    if not args.skip_luals:
        check_preload_limits()
        luals_bin = resolve_luals(args.luals_bin, luals_dir, not args.no_install)
        version = luals_version(luals_bin)
        print(f"lua-language-server {version} ({luals_bin}), {jobs} worker(s)")
        if version != LUALS_VERSION:
            print(
                f"Warning: lua-language-server {version} is not the pinned {LUALS_VERSION} that CI uses; "
                "diagnostics may differ. Drop --luals-bin to use the pinned build.",
                file=sys.stderr,
            )

    # luacheck (single-threaded, seconds) runs alongside LuaLS (minutes).
    failures: list[str] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        luacheck_future = None if args.skip_luacheck else pool.submit(run_luacheck, target_files)
        luals_future = (
            None if luals_bin is None else pool.submit(run_luals, luals_bin, target_set, args.checklevel, jobs)
        )

        luacheck_diags: list[Diagnostic] = []
        if luacheck_future is not None:
            print("\n=== luacheck ===")
            try:
                luacheck_diags = luacheck_future.result()
                for d in luacheck_diags:
                    print(f"{d.file}:{d.line}:{d.col}: [{d.severity.upper()}] ({d.code}) {d.message}")
                print(f"luacheck found {len(luacheck_diags)} issue(s).")
            except CheckError as e:
                failures.append(f"luacheck: {e}")
                print(f"luacheck did not complete: {e}", file=sys.stderr)

        luals_diags: list[Diagnostic] = []
        no_unknown_by_file: dict[str, list[Diagnostic]] | None = None
        if luals_future is not None:
            print("\n=== lua-language-server ===", flush=True)
            try:
                raw_luals_diags = luals_future.result()
                luals_diags, no_unknown_by_file = no_unknown.partition_diagnostics(raw_luals_diags)
                for d in luals_diags:
                    first_line = d.message.splitlines()[0] if d.message else ""
                    print(f"{d.file}:{d.line}:{d.col}: [{d.severity.upper()}] ({d.code}) {first_line}")
                print(f"lua-language-server found {len(luals_diags)} issue(s).")
            except CheckError as e:
                failures.append(f"lua-language-server: {e}")
                print(f"lua-language-server did not complete: {e}", file=sys.stderr)

    require_diags: list[Diagnostic] = []
    suppression_diags: list[Diagnostic] = []
    untyped_diags: list[Diagnostic] = []
    missing_return_diags: list[Diagnostic] = []
    loose_table_diags: list[Diagnostic] = []
    any_annotation_diags: list[Diagnostic] = []
    catchall_alias_diags: list[Diagnostic] = []
    explicit_unknown_diags: list[Diagnostic] = []
    bare_function_diags: list[Diagnostic] = []
    exact_class_diags: list[Diagnostic] = []
    runtime_cast_diags: list[Diagnostic] = []
    pcall_capture_diags: list[Diagnostic] = []
    empty_table_diags: list[Diagnostic] = []
    if not args.skip_python_checks:
        file_snapshot = load_checked_lua_snapshot(target_set)
        annotation_spans_cache: _AnnotationSpansCache = {}
        tokenized_cache: _TokenizedFileCache = {}

        print("\n=== missing requires ===")
        require_diags = check_requires(target_set, files=file_snapshot)
        for d in require_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(require_diags)} missing require(s).")

        print("\n=== suppressions ===")
        suppression_diags = check_suppressions(target_set, files=file_snapshot)
        for d in suppression_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(suppression_diags)} suppression(s).")

        print("\n=== untyped parameters ===")
        untyped_diags = check_untyped_params(target_set, files=file_snapshot, tokenized=tokenized_cache)
        for d in untyped_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(untyped_diags)} untyped parameter(s).")

        print("\n=== missing returns ===")
        missing_return_diags = check_missing_returns(target_set, files=file_snapshot, tokenized=tokenized_cache)
        for d in missing_return_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(missing_return_diags)} missing ---@return annotation(s).")

        print("\n=== loose tables ===")
        loose_table_diags = check_loose_tables(target_set, files=file_snapshot, annotation_spans=annotation_spans_cache)
        for d in loose_table_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(loose_table_diags)} bare `table` annotation(s).")

        print("\n=== any annotations ===")
        any_annotation_diags = check_any_annotations(target_set, files=file_snapshot, annotation_spans=annotation_spans_cache)
        for d in any_annotation_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(any_annotation_diags)} `any` annotation(s).")

        print("\n=== catch-all aliases ===")
        catchall_alias_diags = check_catchall_aliases(target_set, files=file_snapshot, annotation_spans=annotation_spans_cache)
        for d in catchall_alias_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(catchall_alias_diags)} catch-all alias annotation(s).")

        print("\n=== explicit unknown ===")
        explicit_unknown_diags = check_explicit_unknown(target_set, files=file_snapshot, annotation_spans=annotation_spans_cache)
        for d in explicit_unknown_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(explicit_unknown_diags)} explicit `unknown` annotation(s).")

        print("\n=== bare functions ===")
        bare_function_diags = check_bare_functions(target_set, files=file_snapshot, annotation_spans=annotation_spans_cache)
        for d in bare_function_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(bare_function_diags)} bare `function` annotation(s).")

        print("\n=== exact classes ===")
        exact_class_diags = check_exact_classes(target_set, files=file_snapshot)
        for d in exact_class_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(exact_class_diags)} non-exact `---@class` annotation(s).")

        print("\n=== runtime casts ===")
        runtime_cast_diags = check_runtime_casts(target_set, files=file_snapshot)
        for d in runtime_cast_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(runtime_cast_diags)} unchecked runtime cast(s).")

        print("\n=== pcall captures ===")
        pcall_capture_diags = check_pcall_captures(target_set, files=file_snapshot, tokenized=tokenized_cache)
        for d in pcall_capture_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(pcall_capture_diags)} unannotated pcall/xpcall capture(s).")

        print("\n=== empty tables ===")
        empty_table_diags = check_empty_tables(target_set, files=file_snapshot, tokenized=tokenized_cache)
        for d in empty_table_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(empty_table_diags)} unannotated empty local table(s).")

    no_unknown_diags: list[Diagnostic] = []
    if no_unknown_by_file is not None:
        print("\n=== no-unknown ===")
        try:
            rerun: Callable[[], list[Diagnostic]] | None = None
            if luals_bin is not None:
                confirmed_luals_bin = luals_bin

                def _rerun_luals() -> list[Diagnostic]:
                    return run_luals(confirmed_luals_bin, no_unknown_target_set, args.checklevel, jobs)

                rerun = _rerun_luals
            no_unknown_diags = confirm_no_unknown(no_unknown_by_file, no_unknown_target_set, rerun_luals=rerun)
        except CheckError as e:
            failures.append(f"lua-language-server (no-unknown confirmation): {e}")
            print(f"lua-language-server confirmation pass did not complete: {e}", file=sys.stderr)
        for d in no_unknown_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(no_unknown_diags)} `no-unknown` diagnostic(s).")

    luarc_global_diags: list[Diagnostic] = []
    luarc_diag_diags: list[Diagnostic] = []
    namespace_sync_diags: list[Diagnostic] = []
    libphx_stub_diags: list[Diagnostic] = []
    if not args.skip_python_checks:
        print("\n=== .luarc.json globals ===")
        luarc_global_diags = check_luarc_globals()
        for d in luarc_global_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(luarc_global_diags)} untyped global(s) in .luarc.json.")

        print("\n=== .luarc.json diagnostics ===")
        luarc_diag_diags = check_luarc_diagnostics(luals_bin=luals_bin)
        for d in luarc_diag_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(luarc_diag_diags)} invalid diagnostic config issue(s) in .luarc.json.")

        print("\n=== global namespace sync ===")
        namespace_sync_diags = check_namespace_sync()
        for d in namespace_sync_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(namespace_sync_diags)} global namespace drift issue(s).")

        print("\n=== libphx stub sync ===")
        libphx_stub_diags = check_libphx_stub_sync()
        for d in libphx_stub_diags:
            print(f"{d.file}:{d.line}:{d.col}: [ERROR] ({d.code}) {d.message}")
        print(f"found {len(libphx_stub_diags)} libphx stub sync issue(s).")

    suppression_diags = (
        require_diags
        + suppression_diags
        + untyped_diags
        + missing_return_diags
        + loose_table_diags
        + any_annotation_diags
        + catchall_alias_diags
        + explicit_unknown_diags
        + bare_function_diags
        + exact_class_diags
        + runtime_cast_diags
        + pcall_capture_diags
        + empty_table_diags
        + no_unknown_diags
        + luarc_global_diags
        + luarc_diag_diags
        + namespace_sync_diags
        + libphx_stub_diags
    )

    all_diags = sorted(luacheck_diags + luals_diags + suppression_diags,
                       key=lambda d: (d.file, d.line, d.col, d.tool))
    emit_annotations(all_diags)
    for failure in failures:
        if os.environ.get("GITHUB_ACTIONS") == "true":
            print(f"::error title=Lua check did not complete::{escape_gh_message(failure)}")
    write_step_summary(
        args.mode,
        target_files,
        luacheck_diags,
        luals_diags,
        failures,
        suppression_diags,
        no_unknown_scope=no_unknown_scope,
    )

    if failures:
        print(f"\nLua static analysis could NOT COMPLETE ({len(failures)} tool failure(s)).", file=sys.stderr)
        return 2
    if all_diags:
        print(f"\nLua static analysis FAILED with {len(all_diags)} issue(s).", file=sys.stderr)
        return 1
    print("\nLua static analysis PASSED.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except CheckError as e:
        print(f"Lua static analysis could NOT RUN: {e}", file=sys.stderr)
        sys.exit(2)
