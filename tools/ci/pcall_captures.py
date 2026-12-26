#!/usr/bin/env python3
"""Find unannotated `pcall`/`xpcall` multi-value captures in Lua source files.

LuaLS's built-in `pcall` and `xpcall` signatures return `(boolean, any, ...)`.
When a protected call binds one or more result variables after the boolean
status variable without a preceding `---@type` annotation (e.g.
`local ok, res = pcall(...)`), LuaLS silently types `res` as `any`, turning off
`undefined-field`, `need-check-nil`, and `param-type-mismatch` checks on all
downstream uses.

This scanner flags every `pcall(...)` or `xpcall(...)` assignment that binds at
least one non-underscore result variable after the status variable without a
preceding `---@type` annotation covering those result variables. Calls that
discard results, bind only the boolean status, or use underscore-prefixed
placeholders (`_`, `_err`) are ignored, as are `---@meta` stub files.

Existing non-structural occurrences are tracked per file in
`pcall_captures.json` as a downward-only ratchet: a file may not gain any, an
unlisted file may have none, and a file whose count drops must have its
baseline lowered with:
`python3 tools/ci/lua_check.py --update-pcall-captures-baseline`
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

from _lua_ratchet import (
    RatchetResult,
    count_by_file,
    load_baseline as _load_baseline,
    ratchet,
    type_spans,
    write_baseline as _write_baseline,
)
import untyped_params

BASELINE_PATH = Path(__file__).resolve().parent / "pcall_captures.json"
_BASELINE_COMMENT = (
    "Unannotated `pcall`/`xpcall` result captures per file, from before the rule "
    "(tools/ci/pcall_captures.py). Counts only go down: add `---@type boolean, <Type>` "
    "above the capture, then run python3 tools/ci/lua_check.py --update-pcall-captures-baseline"
)

_TYPE_DOC_RE = re.compile(r"^---@type\b(.*)$")
_STMT_KEYWORDS = frozenset((
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
    "true", "until", "while",
))


@dataclass(frozen=True)
class UnannotatedPcallCapture:
    line: int
    col: int
    call: str  # "pcall" or "xpcall"
    vars: tuple[str, ...]


def _parse_lhs_targets(
    code: list[untyped_params.Token],
    eq_index: int,
) -> tuple[list[str], int] | None:
    """Walk backwards from `=` to extract `(target_names, stmt_line)`."""
    j = eq_index - 1
    if j < 0:
        return None

    targets_rev: list[str] = []
    stmt_line = code[eq_index].line

    while j >= 0:
        tok = code[j]
        if tok.kind == "name" and tok.value not in _STMT_KEYWORDS:
            targets_rev.append(tok.value)
            stmt_line = tok.line
            j -= 1
        elif tok.kind == "op" and tok.value == "]":
            # Indexed LHS like `t[k]`: skip balanced `[...]` back to base.
            depth = 1
            j -= 1
            while j >= 0 and depth > 0:
                if code[j].kind == "op" and code[j].value == "]":
                    depth += 1
                elif code[j].kind == "op" and code[j].value == "[":
                    depth -= 1
                j -= 1
            if depth != 0:
                return None
            targets_rev.append("[]")
        else:
            break

        # Skip any member/index chain prefix on this LHS target (`a.b.c`, `a[k].b`).
        while j >= 0:
            if code[j].kind == "op" and code[j].value == ".":
                j -= 1
                if j >= 0 and code[j].kind == "name" and code[j].value not in _STMT_KEYWORDS:
                    stmt_line = code[j].line
                    j -= 1
                else:
                    break
            elif code[j].kind == "op" and code[j].value == "]":
                depth = 1
                j -= 1
                while j >= 0 and depth > 0:
                    if code[j].kind == "op" and code[j].value == "]":
                        depth += 1
                    elif code[j].kind == "op" and code[j].value == "[":
                        depth -= 1
                    j -= 1
                if j >= 0 and code[j].kind == "name" and code[j].value not in _STMT_KEYWORDS:
                    stmt_line = code[j].line
                    j -= 1
                else:
                    break
            else:
                break

        if j >= 0 and code[j].kind == "op" and code[j].value == ",":
            j -= 1
            continue
        if j >= 0 and code[j].kind == "name" and code[j].value == "local":
            stmt_line = code[j].line
        break

    if not targets_rev:
        return None
    return list(reversed(targets_rev)), stmt_line


def _has_covering_type_doc(doc: list[str], required_count: int) -> bool:
    """True when the doc block has a `---@type` with at least `required_count` types."""
    for d in doc:
        m = _TYPE_DOC_RE.match(d)
        if m:
            spans = type_spans("type", m.group(1), m.start(1))
            if len(spans) >= required_count:
                return True
    return False


def scan(text: str) -> list[UnannotatedPcallCapture]:
    """Every unannotated `pcall`/`xpcall` capture binding non-underscore result vars."""
    lines = text.splitlines()
    if untyped_params._is_meta_file(lines):
        return []

    code = list(untyped_params.tokenize(text))
    n = len(code)
    found: list[UnannotatedPcallCapture] = []

    for i, tok in enumerate(code):
        if tok.kind != "name" or tok.value not in ("pcall", "xpcall"):
            continue
        # Skip method/field access (`obj.pcall(...)`, `obj:pcall(...)`).
        if i > 0 and code[i - 1].kind == "op" and code[i - 1].value in (".", ":"):
            continue
        # Must be a call expression.
        if i + 1 >= n or code[i + 1].kind != "op" or code[i + 1].value != "(":
            continue
        # Must be directly assigned via `=`.
        if i == 0 or code[i - 1].kind != "op" or code[i - 1].value != "=":
            continue

        parsed = _parse_lhs_targets(code, i - 1)
        if parsed is None:
            continue
        targets, stmt_line = parsed
        if len(targets) < 2:
            continue

        non_underscore_indices = [
            idx for idx in range(1, len(targets)) if not targets[idx].startswith("_")
        ]
        if not non_underscore_indices:
            continue

        required_types = non_underscore_indices[-1] + 1
        doc = untyped_params._doc_block(lines, stmt_line)
        if _has_covering_type_doc(doc, required_types):
            continue

        captured_vars = tuple(targets[idx] for idx in non_underscore_indices)
        found.append(
            UnannotatedPcallCapture(
                line=stmt_line,
                col=untyped_params._col_of(lines, stmt_line),
                call=tok.value,
                vars=captured_vars,
            )
        )

    found.sort(key=lambda item: (item.line, item.col, item.call))
    return found


def load_baseline(path: Path = BASELINE_PATH) -> dict[str, int]:
    return _load_baseline(path)


def write_baseline(counts: dict[str, int], path: Path = BASELINE_PATH) -> None:
    _write_baseline(counts, path, _BASELINE_COMMENT)


__all__ = [
    "BASELINE_PATH",
    "RatchetResult",
    "UnannotatedPcallCapture",
    "count_by_file",
    "load_baseline",
    "ratchet",
    "scan",
    "write_baseline",
]
