#!/usr/bin/env python3
"""Run luacheck and lua-language-server static/type analysis on Lua scripts.

Supports two modes:
  --mode changed : Fail only on diagnostics in added/modified script/**/*.lua files
                   relative to --base-ref (ideal for PRs and incremental adoption).
  --mode all     : Fail on diagnostics across all script/**/*.lua files.

Both tools run at Warning level and above. LuaLS always analyzes the full
`script/` workspace so cross-file `require(...)` types resolve accurately, then
filters reported diagnostics to the target file set.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable
from urllib.parse import unquote, urlparse


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_DIR = "script"
LUACHECK_LINE_RE = re.compile(
    r"^(?P<file>.+?):(?P<line>\d+):(?P<col>\d+):\s+\((?P<code>[EW]\d+)\)\s+(?P<msg>.+)$"
)
SEVERITY_NAMES = {1: "error", 2: "warning", 3: "info", 4: "hint"}
MAX_GH_ANNOTATIONS = 50


@dataclass(frozen=True)
class Diagnostic:
    tool: str
    file: str
    line: int
    col: int
    severity: str  # "error" or "warning"
    code: str
    message: str


def normalize_rel_path(path: Path) -> str:
    try:
        rel = path.resolve().relative_to(REPO_ROOT.resolve())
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


def get_changed_lua_files(base_ref: str | None) -> list[str]:
    diff_range: list[str]
    if base_ref and not is_zero_sha(base_ref):
        diff_range = [f"{base_ref}...HEAD"]
    else:
        # Fallback for initial branch pushes or local runs without --base-ref
        has_parent = (
            subprocess.run(
                ["git", "rev-parse", "--verify", "HEAD~1"],
                cwd=REPO_ROOT,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            ).returncode
            == 0
        )
        diff_range = ["HEAD~1", "HEAD"] if has_parent else []

    if not diff_range:
        return []

    proc = subprocess.run(
        ["git", "diff", "--name-only", "--diff-filter=ACMR", *diff_range, "--", SCRIPT_DIR],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        # Retry with two-dot diff in case merge-base isn't available in shallow clones
        if base_ref and not is_zero_sha(base_ref):
            proc = subprocess.run(
                ["git", "diff", "--name-only", "--diff-filter=ACMR", base_ref, "HEAD", "--", SCRIPT_DIR],
                cwd=REPO_ROOT,
                capture_output=True,
                text=True,
                check=False,
            )
        if proc.returncode != 0:
            print(f"Warning: git diff failed ({proc.stderr.strip()}); falling back to HEAD~1..HEAD", file=sys.stderr)
            proc = subprocess.run(
                ["git", "diff", "--name-only", "--diff-filter=ACMR", "HEAD~1", "HEAD", "--", SCRIPT_DIR],
                cwd=REPO_ROOT,
                capture_output=True,
                text=True,
                check=False,
            )

    files: list[str] = []
    for line in proc.stdout.splitlines():
        rel = line.strip().replace("\\", "/")
        if rel.endswith(".lua") and (REPO_ROOT / rel).is_file():
            files.append(rel)
    return sorted(set(files))


def run_luacheck(target_files: list[str] | None) -> list[Diagnostic]:
    luacheck_bin = shutil.which("luacheck")
    if not luacheck_bin:
        raise RuntimeError("luacheck executable not found on PATH")

    targets = target_files if target_files is not None else [SCRIPT_DIR]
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
    if proc.returncode not in (0, 1, 2):
        raise RuntimeError(f"luacheck failed with exit code {proc.returncode}:\n{proc.stderr}\n{proc.stdout}")

    diagnostics: list[Diagnostic] = []
    for line in proc.stdout.splitlines():
        m = LUACHECK_LINE_RE.match(line.strip())
        if not m:
            continue
        code = m.group("code")
        severity = "error" if code.startswith("E") else "warning"
        rel_file = m.group("file").replace("\\", "/")
        if rel_file.startswith("./"):
            rel_file = rel_file[2:]
        diagnostics.append(
            Diagnostic(
                tool="luacheck",
                file=rel_file,
                line=int(m.group("line")),
                col=int(m.group("col")),
                severity=severity,
                code=code,
                message=m.group("msg"),
            )
        )
    return diagnostics


def run_luals(luals_bin: str, target_set: set[str] | None, checklevel: str) -> list[Diagnostic]:
    resolved_bin = shutil.which(luals_bin) or (luals_bin if Path(luals_bin).is_file() else None)
    if not resolved_bin:
        raise RuntimeError(f"lua-language-server executable not found: {luals_bin}")

    with tempfile.TemporaryDirectory(prefix="luals_check_") as tmpdir:
        out_path = Path(tmpdir) / "check.json"
        cmd = [
            resolved_bin,
            "--check",
            str(REPO_ROOT),
            "--configpath",
            str(REPO_ROOT / ".luarc.json"),
            f"--checklevel={checklevel}",
            f"--check_out_path={out_path}",
            f"--logpath={tmpdir}",
        ]
        proc = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, check=False)
        report_file = out_path / "check.json" if out_path.is_dir() else out_path
        if proc.returncode not in (0, 1) or (proc.returncode == 1 and not report_file.is_file()):
            raise RuntimeError(
                f"lua-language-server exited with code {proc.returncode}:\n{proc.stdout}\n{proc.stderr}"
            )
        if not report_file.is_file():
            # LuaLS omits check.json when zero diagnostics are found
            return []

        raw = report_file.read_text(encoding="utf-8").strip()
        if not raw:
            return []
        data = json.loads(raw)

    diagnostics: list[Diagnostic] = []
    if not isinstance(data, dict):
        return diagnostics

    for uri, entries in data.items():
        rel_file = uri_to_rel_path(uri)
        if not rel_file.startswith(f"{SCRIPT_DIR}/"):
            continue
        if target_set is not None and rel_file not in target_set:
            continue
        for item in entries or []:
            sev_num = int(item.get("severity", 2))
            if sev_num > 2:
                continue
            start = item.get("range", {}).get("start", {})
            line = int(start.get("line", 0)) + 1
            col = int(start.get("character", 0)) + 1
            code = str(item.get("code", "luals"))
            msg = str(item.get("message", "")).replace("\r\n", "\n").strip()
            diagnostics.append(
                Diagnostic(
                    tool="lua-language-server",
                    file=rel_file,
                    line=line,
                    col=col,
                    severity=SEVERITY_NAMES.get(sev_num, "warning"),
                    code=code,
                    message=msg,
                )
            )
    return diagnostics


def escape_gh_message(msg: str) -> str:
    return msg.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def emit_annotations(diagnostics: Iterable[Diagnostic]) -> None:
    if os.environ.get("GITHUB_ACTIONS") != "true":
        return
    for idx, d in enumerate(diagnostics):
        if idx >= MAX_GH_ANNOTATIONS:
            print(f"::notice::Additional diagnostics omitted from annotations (showing first {MAX_GH_ANNOTATIONS}). See job log for full output.")
            break
        level = "error" if d.severity == "error" else "warning"
        title = f"{d.tool} ({d.code})"
        msg = escape_gh_message(d.message)
        print(f"::{level} file={d.file},line={d.line},col={d.col},title={title}::{msg}")


def write_step_summary(
    mode: str,
    target_files: list[str] | None,
    luacheck_diags: list[Diagnostic],
    luals_diags: list[Diagnostic],
) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not summary_path:
        return

    all_diags = luacheck_diags + luals_diags
    errors = sum(1 for d in all_diags if d.severity == "error")
    warnings = sum(1 for d in all_diags if d.severity == "warning")
    scope_desc = f"{len(target_files)} changed Lua file(s)" if target_files is not None else "all files in `script/`"

    lines = [
        "## Lua Static & Type Analysis",
        "",
        f"- **Scope:** {scope_desc} (`--mode {mode}`)",
        f"- **luacheck:** {len(luacheck_diags)} issue(s)",
        f"- **lua-language-server:** {len(luals_diags)} issue(s)",
        f"- **Total:** {errors} error(s), {warnings} warning(s)",
        "",
    ]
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
    else:
        lines.append("All checks passed with no errors or warnings.")

    with open(summary_path, "a", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="Run luacheck and lua-language-server checks.")
    parser.add_argument("--mode", choices=["changed", "all"], default="changed")
    parser.add_argument("--base-ref", default=None, help="Git base ref/SHA for --mode changed")
    parser.add_argument("--checklevel", choices=["Error", "Warning", "Information"], default="Warning")
    parser.add_argument("--luals-bin", default="lua-language-server", help="Path to lua-language-server binary")
    parser.add_argument("--skip-luacheck", action="store_true")
    parser.add_argument("--skip-luals", action="store_true")
    args = parser.parse_args()

    target_files: list[str] | None = None
    target_set: set[str] | None = None

    if args.mode == "changed":
        target_files = get_changed_lua_files(args.base_ref)
        if not target_files:
            print("No changed Lua files under script/; skipping static analysis.")
            write_step_summary(args.mode, [], [], [])
            return 0
        target_set = set(target_files)
        print(f"Checking {len(target_files)} changed Lua file(s):")
        for f in target_files:
            print(f"  - {f}")
    else:
        print("Checking all Lua files under script/...")

    luacheck_diags: list[Diagnostic] = []
    luals_diags: list[Diagnostic] = []

    if not args.skip_luacheck:
        print("\n=== Running luacheck ===")
        luacheck_diags = run_luacheck(target_files)
        for d in luacheck_diags:
            print(f"{d.file}:{d.line}:{d.col}: [{d.severity.upper()}] ({d.code}) {d.message}")
        print(f"luacheck found {len(luacheck_diags)} issue(s).")

    if not args.skip_luals:
        print("\n=== Running lua-language-server ===")
        luals_diags = run_luals(args.luals_bin, target_set, args.checklevel)
        for d in luals_diags:
            first_line = d.message.splitlines()[0] if d.message else ""
            print(f"{d.file}:{d.line}:{d.col}: [{d.severity.upper()}] ({d.code}) {first_line}")
        print(f"lua-language-server found {len(luals_diags)} issue(s).")

    all_diags = sorted(luacheck_diags + luals_diags, key=lambda d: (d.file, d.line, d.col, d.tool))
    emit_annotations(all_diags)
    write_step_summary(args.mode, target_files, luacheck_diags, luals_diags)

    if all_diags:
        print(f"\nLua static analysis FAILED with {len(all_diags)} issue(s).", file=sys.stderr)
        return 1

    print("\nLua static analysis PASSED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
