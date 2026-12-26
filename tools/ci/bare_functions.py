#!/usr/bin/env python3
"""Find bare `function` types and untyped `fun(...)` params/varargs in LuaLS doc comments.

LuaLS disables parameter and return type validation whenever a callback or
handler is typed as a bare `function`, `function?`, `function|nil`, or
`table<string, function>`. Similarly, LuaLS silently parses any parameter in
`fun(...)` / `fun<...>(...)` that lacks `: <Type>` (such as `fun(number)`,
`fun(self)`, or bare `fun(...)`) and any bare `: ...` return ellipsis (such as
`fun(): ...`) as implicit `any`. Replacing bare `function` with an explicit
`fun(...)` signature (or a typed `---@class` / record for method tables) and
typing every `fun(...)` parameter and variadic return (`...: <Type>` or a
concrete return type) restores static checking at call sites and
implementations.

This module scans `---@param`, `---@return`, `---@field`, `---@type`,
`---@cast`, `---@overload`, `---@alias`, and inline `--[[@as ...]]` annotations
for standalone `function` tokens, untyped `fun(...)` parameters (including bare
`...`), and untyped `: ...` returns inside type expressions while ignoring prose
descriptions, string literal types (`"function"` / `'function'`), typed
`...: <Type>` varargs, and the 3 generic runtime value-union aliases
(`RefValue`, `InspectVal`, `SaveValue`) where arbitrary Lua functions are valid
values.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass

from _lua_ratchet import AnnotationLineSpans, extract_annotation_spans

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


def _find_untyped_fun_return(segment: str, start: int) -> int | None:
    """Return the 0-based offset of the first bare `...` return after `fun(...):`."""
    n = len(segment)
    i = start
    while i < n and segment[i].isspace():
        i += 1
    if i >= n or segment[i] != ":":
        return None
    i += 1

    ret_start = i
    depth = 0
    returns: list[tuple[int, int]] = []
    while i < n:
        ch = segment[i]
        if ch in "([{<":
            depth += 1
        elif ch in ")]}>":
            if depth == 0:
                break
            depth -= 1
        elif ch == "," and depth == 0:
            returns.append((ret_start, i))
            ret_start = i + 1
        i += 1
    returns.append((ret_start, i))

    for r_start, r_end in returns:
        while r_start < r_end and segment[r_start].isspace():
            r_start += 1
        while r_end > r_start and segment[r_end - 1].isspace():
            r_end -= 1
        if r_start == r_end:
            continue
        ret = segment[r_start:r_end]
        if ret.startswith("..."):
            rest = ret[3:]
            if not rest:
                return r_start
            if rest.lstrip().startswith(":"):
                continue
            if rest[0].isalnum() or rest[0] in "_(":
                continue
            return r_start
    return None


def _find_untyped_fun_param(segment: str) -> int | None:
    """Return the 0-based offset in `segment` of the first untyped `fun(...)` parameter or bare `: ...` return."""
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

        ret_offset = _find_untyped_fun_return(segment, i + 1)
        if ret_offset is not None:
            return ret_offset
    return None


def _find_in_segment(segment: str) -> int | None:
    """Return the 0-based offset of a bare `function` token or untyped `fun(...)` param/return."""
    if "fun" not in segment:
        return None
    bare_hit = _BARE_FUNCTION_RE.search(segment) if "function" in segment else None
    untyped_offset = _find_untyped_fun_param(segment)
    if bare_hit is not None and untyped_offset is not None:
        return min(bare_hit.start(), untyped_offset)
    if bare_hit is not None:
        return bare_hit.start()
    return untyped_offset


def scan(
    text: str,
    *,
    spans: Sequence[AnnotationLineSpans] | None = None,
) -> list[BareFunction]:
    """Every `---@param`, `---@return`, `---@field`, `---@type`, `---@cast`, `---@overload`, `---@alias`, or `--[[@as ...]]` with a bare `function` type or untyped `fun(...)` param/return."""
    if "fun" not in text:
        return []
    line_spans = extract_annotation_spans(text) if spans is None else spans
    found: list[BareFunction] = []
    for entry in line_spans:
        matched = False
        if (
            entry.doc_tag is not None
            and entry.doc_spans
            and entry.alias_name not in EXCLUDED_VALUE_UNION_ALIASES
        ):
            for start, segment in entry.doc_spans:
                offset = _find_in_segment(segment)
                if offset is not None:
                    found.append(BareFunction(line=entry.line_no, col=start + offset + 1, tag=entry.doc_tag, snippet=entry.stripped))
                    matched = True
                    break
        if not matched and entry.as_spans:
            for start, segment in entry.as_spans:
                offset = _find_in_segment(segment)
                if offset is not None:
                    found.append(BareFunction(line=entry.line_no, col=start + offset + 1, tag="as", snippet=entry.stripped))
                    break
    return found
