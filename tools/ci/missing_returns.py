#!/usr/bin/env python3
"""Find value-returning named Lua functions that omit `---@return` annotations.

LuaLS skips `incomplete-signature-doc` whenever it can infer a concrete return
type from a function body, allowing value-returning functions to omit explicit
`---@return` contracts. This scanner tracks Lua block depth inside every named
function declaration (`function f`, `function M.f`, `function M:f`,
`local function f`) across non-`---@meta` Lua files, detects `return <expr>`
statements at the function's own scope (ignoring bare `return` statements and
returns inside nested inner functions), and flags any function whose doc block
omits `---@return`, `---@type fun(...)`, and `---@overload fun(...)`.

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


def scan(text: str) -> list[MissingReturn]:
    """Every value-returning named Lua function whose doc block omits a return contract."""
    lines = text.splitlines()
    if untyped_params._is_meta_file(lines):
        return []

    code = list(untyped_params.tokenize(text))
    n = len(code)
    block_stack: list[str] = []
    func_stack: list[_FunctionFrame] = []
    found: list[MissingReturn] = []

    for i, tok in enumerate(code):
        if tok.kind != "name":
            continue

        val = tok.value
        if val == "function":
            j = i + 1
            name: str | None = None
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
