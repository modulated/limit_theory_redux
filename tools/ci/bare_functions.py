#!/usr/bin/env python3
"""Find bare `function` type annotations and untyped `fun(...)` parameters in LuaLS doc comments.

LuaLS disables parameter and return type validation whenever a callback or
handler is typed as a bare `function`, `function?`, `function|nil`, or
`table<string, function>`. Similarly, LuaLS silently parses any non-vararg
parameter in `fun(...)` / `fun<...>(...)` that lacks `: <Type>` (such as
`fun(number)` or `fun(self)`) as an implicit `any` parameter. Replacing bare
`function` with an explicit `fun(...)` signature (or a typed `---@class` /
record for method tables) and typing every non-vararg `fun(...)` parameter
restores static checking at call sites and implementations.

This module scans `---@param`, `---@return`, `---@field`, `---@type`,
`---@cast`, `---@overload`, `---@alias`, and inline `--[[@as ...]]` annotations
for standalone `function` tokens and untyped `fun(...)` parameters inside type
expressions while ignoring prose descriptions, string literal types
(`"function"` / `'function'`), bare `...` varargs (`fun(...): ...`), and the 3
generic runtime value-union aliases (`RefValue`, `InspectVal`, `SaveValue`)
where arbitrary Lua functions are valid values.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

from _lua_ratchet import _find_doc_tag, inline_as_spans, mask_string_literals, type_spans

EXCLUDED_VALUE_UNION_ALIASES: frozenset[str] = frozenset({
    "RefValue",
    "InspectVal",
    "SaveValue",
})

_BARE_FUNCTION_RE = re.compile(r"(?<![\w.])function(?![\w.])")
_FUN_RE = re.compile(r"(?<![\w.])fun(?![\w.])")


@dataclass(frozen=True)
class BareFunction:
    line: int
    col: int
    tag: str
    snippet: str


def _find_untyped_fun_param(segment: str) -> int | None:
    """Return the 0-based offset in `segment` of the first untyped non-vararg `fun(...)` parameter."""
    n = len(segment)
    for m in _FUN_RE.finditer(segment):
        i = m.end()
        while i < n and segment[i].isspace():
            i += 1
        if i < n and segment[i] == "<":
            depth = 1
            i += 1
            while i < n and depth > 0:
                if segment[i] == "<":
                    depth += 1
                elif segment[i] == ">":
                    depth -= 1
                i += 1
            if depth != 0:
                continue
            while i < n and segment[i].isspace():
                i += 1
        if i >= n or segment[i] != "(":
            continue

        i += 1
        param_start = i
        depth = 0
        params: list[tuple[int, int]] = []
        closed = False
        while i < n:
            ch = segment[i]
            if ch in "([{<":
                depth += 1
            elif ch in ")]}>":
                if depth == 0:
                    if ch == ")":
                        params.append((param_start, i))
                        closed = True
                        break
                    break
                depth -= 1
            elif ch == "," and depth == 0:
                params.append((param_start, i))
                param_start = i + 1
            i += 1
        if not closed:
            continue

        for p_start, p_end in params:
            while p_start < p_end and segment[p_start].isspace():
                p_start += 1
            while p_end > p_start and segment[p_end - 1].isspace():
                p_end -= 1
            if p_start == p_end:
                continue
            param = segment[p_start:p_end]
            if param == "...":
                continue
            has_colon = False
            p_depth = 0
            for ch in param:
                if ch in "([{<":
                    p_depth += 1
                elif ch in ")]}>":
                    if p_depth > 0:
                        p_depth -= 1
                elif ch == ":" and p_depth == 0:
                    has_colon = True
                    break
            if not has_colon:
                return p_start
    return None


def _find_in_segment(segment: str) -> int | None:
    """Return the 0-based offset of a bare `function` token or untyped `fun(...)` param."""
    bare_hit = _BARE_FUNCTION_RE.search(segment)
    untyped_offset = _find_untyped_fun_param(segment)
    if bare_hit is not None and untyped_offset is not None:
        return min(bare_hit.start(), untyped_offset)
    if bare_hit is not None:
        return bare_hit.start()
    return untyped_offset


def scan(text: str) -> list[BareFunction]:
    """Every `---@param`, `---@return`, `---@field`, `---@type`, `---@cast`, `---@overload`, `---@alias`, or `--[[@as ...]]` with a bare `function` type or untyped `fun(...)` parameter."""
    found: list[BareFunction] = []
    for line_no, line in enumerate(text.splitlines(), start=1):
        matched = False
        doc_tag = _find_doc_tag(line)
        if doc_tag is not None:
            tag, rest, base_offset = doc_tag
            for start, end in type_spans(
                tag,
                rest,
                base_offset,
                excluded_aliases=EXCLUDED_VALUE_UNION_ALIASES,
            ):
                segment = mask_string_literals(line[start:end])
                offset = _find_in_segment(segment)
                if offset is not None:
                    found.append(BareFunction(line=line_no, col=start + offset + 1, tag=tag, snippet=line.strip()))
                    matched = True
                    break
        if not matched:
            for _at_offset, start, end in inline_as_spans(line):
                segment = mask_string_literals(line[start:end])
                offset = _find_in_segment(segment)
                if offset is not None:
                    found.append(BareFunction(line=line_no, col=start + offset + 1, tag="as", snippet=line.strip()))
                    break
    return found
