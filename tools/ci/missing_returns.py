#!/usr/bin/env python3
"""Find value-returning named and statement-assigned Lua functions that omit `---@return` annotations.

LuaLS skips `incomplete-signature-doc` whenever it can infer a concrete return
type from a function body, allowing value-returning functions to omit explicit
`---@return` contracts. This scanner tracks Lua block depth alongside
table-literal (`{`/`}`) and paren (`(`/`)`) nesting inside every named function
declaration (`function f`, `function M.f`, `function M:f`, `local function f`)
and non-table-literal statement-assigned function (`M.f = function(...)`,
`mt.__index.f = function(...)`, `t[k] = function(...)`,
`local f = function(...)`, `f = function(...)`) across non-`---@meta` Lua
files, detects `return <expr>` statements at the function's own scope (ignoring
bare `return` statements and returns inside nested inner functions), and flags
any function whose doc block omits `---@return`, `---@type fun(...)`, and
`---@overload fun(...)`.

Table-literal functions (`{ f = function(...) ... }`) and inline call arguments
(`foo(function(...) ...)`) remain excluded.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

import untyped_params

_RETURN_DOC_RE = re.compile(r"^---@return\s+\S")
_BLOCK_OPENERS = frozenset(("if", "do", "repeat"))
_END_OPENERS = frozenset(("function", "if", "do"))
_BARE_RETURN_FOLLOW = frozenset(("end", "else", "elseif", "until"))


@dataclass(frozen=True)
class MissingReturn:
    line: int
    col: int
    name: str


@dataclass
class _FunctionFrame:
    name: str | None
    line: int
    returns_value: bool = False


def _has_return_doc(doc: list[str]) -> bool:
    return any(
        _RETURN_DOC_RE.match(d)
        or (d.startswith("---@type") and "fun(" in d)
        or (d.startswith("---@overload") and "fun(" in d)
        for d in doc
    )


def _extract_assigned_lhs(
    code: list[untyped_params.Token],
    eq_idx: int,
) -> tuple[str, int] | None:
    """Extract `(lhs_name, stmt_line)` for `<lhs> = function(...)` ending at `eq_idx`."""
    k = eq_idx - 1
    if k < 0 or (code[k].kind != "name" and code[k].value != "]"):
        return None
    end = eq_idx
    while k >= 0:
        if code[k].value == "]":
            depth = 1
            k -= 1
            while k >= 0 and depth > 0:
                if code[k].value == "]":
                    depth += 1
                elif code[k].value == "[":
                    depth -= 1
                k -= 1
            if depth != 0:
                return None
            if k >= 0 and (code[k].kind == "name" or code[k].value == "]"):
                continue
            break
        elif code[k].kind == "name":
            if (
                k >= 2
                and code[k - 1].value == "."
                and (code[k - 2].kind == "name" or code[k - 2].value == "]")
            ):
                k -= 2
                continue
            k -= 1
            break
        else:
            break
    start = k + 1
    if start >= end:
        return None
    lhs_name = "".join(t.value for t in code[start:end])
    stmt_line = code[start].line
    if start >= 1 and code[start - 1].kind == "name" and code[start - 1].value == "local":
        stmt_line = code[start - 1].line
    return lhs_name, stmt_line


def scan(text: str) -> list[MissingReturn]:
    """Every value-returning named or statement-assigned Lua function whose doc block omits a return contract."""
    lines = text.splitlines()
    if untyped_params._is_meta_file(lines):
        return []

    code = list(untyped_params.tokenize(text))
    n = len(code)
    block_stack: list[str] = []
    func_stack: list[_FunctionFrame] = []
    found: list[MissingReturn] = []

    for i, tok in enumerate(code):
        if tok.kind == "op":
            if tok.value in ("{", "("):
                block_stack.append(tok.value)
            elif tok.value == "}":
                if block_stack and block_stack[-1] == "{":
                    block_stack.pop()
            elif tok.value == ")":
                if block_stack and block_stack[-1] == "(":
                    block_stack.pop()
            continue

        if tok.kind != "name":
            continue

        val = tok.value
        if val == "function":
            in_table = bool(block_stack) and block_stack[-1] == "{"
            in_paren = bool(block_stack) and block_stack[-1] == "("
            j = i + 1
            name: str | None = None
            stmt_line = tok.line
            if j < n and code[j].kind == "name":
                parts: list[str] = []
                while j < n and (code[j].kind == "name" or code[j].value in (".", ":")):
                    parts.append(code[j].value)
                    j += 1
                if j < n and code[j].value == "(":
                    name = "".join(parts)
                    stmt_line = (
                        code[i - 1].line
                        if (i >= 1 and code[i - 1].kind == "name" and code[i - 1].value == "local")
                        else tok.line
                    )
            elif (
                not in_table
                and not in_paren
                and j < n
                and code[j].value == "("
                and i >= 2
                and code[i - 1].kind == "op"
                and code[i - 1].value == "="
            ):
                lhs = _extract_assigned_lhs(code, i - 1)
                if lhs is not None:
                    name, stmt_line = lhs
            block_stack.append("function")
            func_stack.append(_FunctionFrame(name=name, line=stmt_line))
        elif val in _BLOCK_OPENERS:
            block_stack.append(val)
        elif val == "end":
            if block_stack and block_stack[-1] in _END_OPENERS:
                opener = block_stack.pop()
                if opener == "function" and func_stack:
                    frame = func_stack.pop()
                    if frame.name is not None and frame.returns_value:
                        doc = untyped_params._doc_block(lines, frame.line)
                        if not _has_return_doc(doc):
                            found.append(
                                MissingReturn(
                                    line=frame.line,
                                    col=untyped_params._col_of(lines, frame.line),
                                    name=frame.name,
                                )
                            )
        elif val == "until":
            if block_stack and block_stack[-1] == "repeat":
                block_stack.pop()
        elif val == "return":
            if func_stack:
                nxt = code[i + 1] if i + 1 < n else None
                is_bare = (
                    nxt is None
                    or (nxt.kind == "op" and nxt.value == ";")
                    or (nxt.kind == "name" and nxt.value in _BARE_RETURN_FOLLOW)
                )
                if not is_bare:
                    func_stack[-1].returns_value = True

    found.sort(key=lambda item: (item.line, item.col, item.name))
    return found


__all__ = [
    "MissingReturn",
    "scan",
]
