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
from collections.abc import Sequence
from dataclasses import dataclass

import untyped_params

_RETURN_DOC_RE = re.compile(r"^---@return\s+\S")
_BLOCK_OPENERS = frozenset(("if", "do", "repeat"))
_END_OPENERS = frozenset(("function", "if", "do"))
_BARE_RETURN_FOLLOW = frozenset(("end", "else", "elseif", "until"))
_INTERESTING = frozenset(("function", "if", "do", "repeat", "end", "until", "return"))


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


def scan(
    text: str,
    *,
    tokens: untyped_params.TokenStream | Sequence[untyped_params.Token] | None = None,
    lines: Sequence[str] | None = None,
) -> list[MissingReturn]:
    """Every value-returning named Lua function whose doc block omits a return contract."""
    if "function" not in text or "return" not in text:
        return []
    src_lines = text.splitlines() if lines is None else lines
    if untyped_params._is_meta_file(src_lines):
        return []

    stream = untyped_params._as_token_stream(text, tokens)
    vals = stream.vals
    line_of = stream.line_of
    n = len(vals)
    block_stack: list[str] = []
    func_stack: list[_FunctionFrame] = []
    found: list[MissingReturn] = []
    interesting = _INTERESTING
    block_openers = _BLOCK_OPENERS
    end_openers = _END_OPENERS
    bare_return_follow = _BARE_RETURN_FOLLOW
    name_chars = untyped_params._NAME_FIRST_CHARS

    for i, val in enumerate(vals):
        if val not in interesting:
            continue

        if val == "function":
            j = i + 1
            name: str | None = None
            if j < n and vals[j][0] in name_chars:
                parts: list[str] = []
                while j < n and (vals[j][0] in name_chars or vals[j] in (".", ":")):
                    parts.append(vals[j])
                    j += 1
                if j < n and vals[j] == "(":
                    name = "".join(parts)
            stmt_line = line_of(i - 1) if (i >= 1 and vals[i - 1] == "local") else line_of(i)
            block_stack.append("function")
            func_stack.append(_FunctionFrame(name=name, line=stmt_line))
        elif val in block_openers:
            block_stack.append(val)
        elif val == "end":
            if block_stack and block_stack[-1] in end_openers:
                opener = block_stack.pop()
                if opener == "function" and func_stack:
                    frame = func_stack.pop()
                    if frame.name is not None and frame.returns_value:
                        doc = untyped_params._doc_block(src_lines, frame.line)
                        if not _has_return_doc(doc):
                            found.append(
                                MissingReturn(
                                    line=frame.line,
                                    col=untyped_params._col_of(src_lines, frame.line),
                                    name=frame.name,
                                )
                            )
        elif val == "until":
            if block_stack and block_stack[-1] == "repeat":
                block_stack.pop()
        elif val == "return":
            if func_stack:
                nxt = vals[i + 1] if i + 1 < n else None
                is_bare = nxt is None or nxt == ";" or nxt in bare_return_follow
                if not is_bare:
                    func_stack[-1].returns_value = True

    found.sort(key=lambda item: (item.line, item.col, item.name))
    return found


__all__ = [
    "MissingReturn",
    "scan",
]
