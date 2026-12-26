#!/usr/bin/env python3
"""Find `---@class` declarations lacking the `(exact)` attribute.

LuaLS disables `inject-field` checks on class methods and bound table literals
whenever a class omits `(exact)`, and pollutes the class with inferred fields so
subsequent `undefined-field` diagnostics disappear. Marking closed classes
`---@class (exact)` restores real static field checking.

This module scans all checked Lua scopes (`script/`, `tools/`,
`engine/lib/phx/script/meta/`, `engine/lib/phx/script/meta_manual/`, and
`engine/lib/phx/script/ffi_ext/`, excluding `script/jit/`),
flagging every `---@class` declaration that lacks the `exact` attribute unless
its consecutive `---@field` block declares a non-integer dynamic `[K]` indexer
(such as `---@field [string] V` or generic `---@field [K] V`). `[integer]`-only
indexers still require `(exact)` so LuaLS catches typo'd string fields on list
and array classes.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

_CLASS_RE = re.compile(r"^(\s*)---@class\b(.*)$")
_ATTR_RE = re.compile(r"^\s*\(([^)]*)\)\s*(.*)$")
_CLASS_NAME_RE = re.compile(r"^\s*([A-Za-z_][\w.]*)")
_FIELD_RE = re.compile(r"^\s*---@field\b(.*)$")
# Dynamic `[K]` indexer: bracketed key whose type does not start with a quote
# (literal string key like `["foo"]`) or digit (tuple index like `[1]`).
# `[integer]` alone is excluded in `_block_has_dynamic_indexer` so list/array
# classes still require `(exact)`.
_DYNAMIC_INDEXER_RE = re.compile(
    r"^\s*(?:(?:public|private|protected|package)\s+)?\[\s*([^\]\s\"'\d][^\]]*)\]"
)


@dataclass(frozen=True)
class NonExactClass:
    line: int
    col: int
    name: str
    snippet: str


def _has_exact_attr(attrs_text: str) -> bool:
    return any(part.strip() == "exact" for part in attrs_text.split(","))


def _block_has_dynamic_indexer(lines: list[str], class_idx: int) -> bool:
    """Return True if the consecutive doc block after `class_idx` declares a non-integer `[K]` indexer."""
    j = class_idx + 1
    n = len(lines)
    while j < n:
        stripped = lines[j].lstrip()
        if not stripped:
            break
        if stripped.startswith("---@class"):
            break
        if not stripped.startswith("--"):
            break
        fm = _FIELD_RE.match(lines[j])
        if fm:
            dm = _DYNAMIC_INDEXER_RE.match(fm.group(1))
            if dm and dm.group(1).strip() != "integer":
                return True
        j += 1
    return False


def scan(text: str) -> list[NonExactClass]:
    """Every `---@class` lacking `exact` unless its consecutive `---@field` block has a non-integer dynamic `[K]` indexer."""
    if "---@class" not in text:
        return []
    lines = text.splitlines()
    found: list[NonExactClass] = []
    for idx, line in enumerate(lines):
        if "---@class" not in line:
            continue
        m = _CLASS_RE.match(line)
        if not m:
            continue
        rest = m.group(2)
        m_attr = _ATTR_RE.match(rest)
        if m_attr:
            if _has_exact_attr(m_attr.group(1)):
                continue
            name_rest = m_attr.group(2)
        else:
            name_rest = rest
        if _block_has_dynamic_indexer(lines, idx):
            continue
        m_name = _CLASS_NAME_RE.match(name_rest)
        name = m_name.group(1) if m_name else "<unnamed>"
        found.append(NonExactClass(
            line=idx + 1,
            col=len(m.group(1)) + 1,
            name=name,
            snippet=line.strip(),
        ))
    return found


__all__ = [
    "NonExactClass",
    "scan",
]
