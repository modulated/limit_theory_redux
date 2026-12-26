#!/usr/bin/env python3
"""Discovers and runs all headless LuaJIT test suites under `tools/`.

Matches filenames `test_*.lua`, `test-*.lua`, and `*-test.lua` across `tools/`
(including `tools/tests/` and `tools/ci/`) in sorted POSIX relative-path order. Non-test Lua
scripts (benchmarks, linters, data checks, and simulation smoke tests) are
excluded by filename pattern.

Each matched suite runs in a fresh `luajit` subprocess from the repository
root using a thread pool sized to `--jobs` (defaulting to the available CPU
count) while printing buffered output in deterministic sorted order. When
`GITHUB_ACTIONS` is set in the environment, output for each suite is wrapped
in `::group::` / `::endgroup::` log groups.

Exit status 0 when all suites pass, 1 when zero suites match, `--jobs` is
invalid, `luajit` is missing, or any suite exits non-zero.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import fnmatch
import os
import subprocess
import sys
from collections.abc import Callable, Mapping, Sequence
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
TOOLS_DIR = REPO / "tools"
TEST_PATTERNS = ("test_*.lua", "test-*.lua", "*-test.lua")


def is_lua_test_file(path: Path) -> bool:
    """Return True if `path` matches one of the Lua test filename patterns."""
    name = path.name
    return any(fnmatch.fnmatchcase(name, pattern) for pattern in TEST_PATTERNS)


def discover_lua_tests(
    tools_dir: Path = TOOLS_DIR,
    repo_root: Path = REPO,
) -> list[Path]:
    """Return sorted Lua test file paths under `tools_dir`."""
    if not tools_dir.is_dir():
        return []
    matched = [
        path
        for path in tools_dir.rglob("*.lua")
        if path.is_file() and is_lua_test_file(path)
    ]
    matched.sort(key=lambda p: p.relative_to(repo_root).as_posix())
    return matched


def run_lua_tests(
    tools_dir: Path = TOOLS_DIR,
    repo_root: Path = REPO,
    luajit_bin: str = "luajit",
    env: Mapping[str, str] | None = None,
    runner: Callable[..., subprocess.CompletedProcess] = subprocess.run,
    jobs: int | None = None,
) -> int:
    """Discover and run all LuaJIT test suites; return process exit code."""
    worker_count = (os.cpu_count() or 1) if jobs is None else jobs
    if worker_count < 1:
        print(
            f"error: --jobs must be at least 1 (got {worker_count})",
            file=sys.stderr,
        )
        return 1

    suites = discover_lua_tests(tools_dir=tools_dir, repo_root=repo_root)
    if not suites:
        print(
            f"error: no Lua test suites matching {TEST_PATTERNS} found under {tools_dir}",
            file=sys.stderr,
        )
        return 1

    active_env = os.environ if env is None else env
    use_groups = bool(active_env.get("GITHUB_ACTIONS"))

    rel_suites = [suite.relative_to(repo_root).as_posix() for suite in suites]
    max_workers = min(worker_count, len(rel_suites))
    failed: list[tuple[str, int]] = []

    executor = concurrent.futures.ThreadPoolExecutor(max_workers=max_workers)
    interrupted = False
    try:
        futures = [
            (
                rel,
                executor.submit(
                    runner,
                    [luajit_bin, rel],
                    cwd=str(repo_root),
                    check=False,
                    capture_output=True,
                    text=True,
                    errors="replace",
                ),
            )
            for rel in rel_suites
        ]

        for rel, future in futures:
            if use_groups:
                print(f"::group::{rel}", flush=True)
            else:
                print(f"==> Running {rel}", flush=True)

            try:
                try:
                    result = future.result()
                except FileNotFoundError:
                    for _, pending in futures:
                        pending.cancel()
                    print(
                        f"error: '{luajit_bin}' executable not found on PATH",
                        file=sys.stderr,
                        flush=True,
                    )
                    return 1

                if result.stdout:
                    sys.stdout.write(result.stdout)
                    if not result.stdout.endswith("\n"):
                        sys.stdout.write("\n")
                    sys.stdout.flush()
                if result.stderr:
                    sys.stderr.write(result.stderr)
                    if not result.stderr.endswith("\n"):
                        sys.stderr.write("\n")
                    sys.stderr.flush()
            finally:
                if use_groups:
                    print("::endgroup::", flush=True)

            if result.returncode != 0:
                failed.append((rel, result.returncode))
    except KeyboardInterrupt:
        interrupted = True
        executor.shutdown(wait=False, cancel_futures=True)
        raise
    finally:
        if not interrupted:
            executor.shutdown(wait=True, cancel_futures=True)

    if failed:
        print(
            f"\nLua test runner FAILED: {len(failed)}/{len(suites)} suite(s) failed:",
            file=sys.stderr,
        )
        for rel, rc in failed:
            print(f"  - {rel} (exit code {rc})", file=sys.stderr)
        return 1

    print(f"\nAll {len(suites)} Lua test suites passed.")
    return 0


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Discover and run all headless LuaJIT test suites under tools/.",
    )
    parser.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=None,
        help="Maximum number of LuaJIT test suites to run concurrently (default: CPU count).",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    return run_lua_tests(jobs=args.jobs)


if __name__ == "__main__":
    sys.exit(main())
