#!/usr/bin/env python3
"""Find functions with parameters whose types were never declared.

LuaLS checks a value against the type it was declared with. Because
`.luarc.json` disables `type.inferParamType`, any parameter without a
`---@param` type is implicitly `any`, so call sites can pass wrong argument
types without any static analysis error. With `---@param p Type` the mistake
fails the static check instead.

The rule: every named function declaration (`function f(p)`, `function M.f(p)`,
`function M:f(p)`, `local function f(p)`), non-table-literal statement
assignment (`M.f = function(p)`, `t[k] = function(p)`, `local f = function(p)`,
`f = function(p)`), and returned closure (`return function(p)`) without an
enclosing `---@return fun(...)` declares each parameter's type (including `...`
varargs) with `---@param p Type` (or the whole signature with `---@type fun(...)`),
rejecting bare `table` and `any`.

When `check_table_funcs=True` (enabled for runtime paths `script/` and
`engine/lib/phx/script/ffi_ext/`, disabled for `tools/` so headless test mocks
and benchmark fixture tables stay concise), non-call table-literal functions
(`{ field = function(p) ... }`) are also checked unless the enclosing table
literal or local declaration carries a `---@type` or `---@class` annotation.

When `check_class_ctors=True` (enabled for the same runtime paths `script/` and
`engine/lib/phx/script/ffi_ext/`, disabled for `tools/`), anonymous
`function(...)` constructors passed directly to `Class(...)` or `Subclass(...)`
must declare every non-`self`, non-`_`-prefixed parameter (including `...`
varargs) with `---@param` (or `---@type fun(...)`) directly above `function(...)`
(or extract the constructor as a typed `local function`).

`self`, `_`-prefixed names, other inline anonymous call arguments
(`f(function(p) ...)` and `f({ cb = function(p) ... })` /
`f { cb = function(p) ... }`), and `---@meta` stubs with `---@overload fun(...)`
remain exempt.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Iterator

_TOKEN_RE = re.compile(
    r"""
    (?P<ws>\s+)
  | (?P<lcomment>--\[(?P<lceq>=*)\[)
  | (?P<comment>--[^\n]*)
  | (?P<lstring>\[(?P<lseq>=*)\[)
  | (?P<string>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<number>0[xX][0-9a-fA-F.]+(?:[pP][+-]?\d+)?(?:ULL|LL|ull|ll)?
               |\d+\.?\d*(?:[eE][+-]?\d+)?(?:ULL|LL|ull|ll|i)?
               |\.\d+(?:[eE][+-]?\d+)?)
  | (?P<op>\.\.\.|\.\.|==|~=|<=|>=|::|[-+*/%^\#<>=(){}\[\];:,.])
    """,
    re.VERBOSE,
)
_PARAM_DOC_RE = re.compile(
    r"^---@param\s+([A-Za-z_][A-Za-z0-9_]*|\.\.\.)\??\s+"
    r"(?!(?:nil\s*\|\s*)?(?:table|any)(?:\[\])?(?:\s*\|\s*nil)?\??(?:\s|$|#))\S"
)
_OPENERS = frozenset(("function", "if", "do", "repeat"))
_CLOSERS = frozenset(("end", "until"))
_NON_CALL_KEYWORDS = frozenset((
    "return", "and", "or", "not", "else", "elseif", "then", "do", "in", "repeat", "until", "local",
))


@dataclass(frozen=True)
class Token:
    kind: str  # "name", "string", "number", "op"
    value: str
    line: int


@dataclass(frozen=True)
class UntypedParam:
    line: int  # the function's
    col: int
    param: str


def tokenize(text: str) -> Iterator[Token]:
    """The code tokens of Lua source; whitespace and comments dropped."""
    pos, line, n = 0, 1, len(text)
    while pos < n:
        m = _TOKEN_RE.match(text, pos)
        if not m:  # a stray byte: step over it
            line += text[pos] == "\n"
            pos += 1
            continue
        kind = m.lastgroup or ""
        start_line = line
        if kind in ("lcomment", "lstring"):
            close = "]" + (m.group("lceq") if kind == "lcomment" else m.group("lseq")) + "]"
            end = text.find(close, m.end())
            end = n if end < 0 else end + len(close)
            value = text[pos:end]
            pos = end
            kind = "comment" if kind == "lcomment" else "string"
        else:
            value = m.group(0)
            pos = m.end()
        line += value.count("\n")
        if kind not in ("ws", "comment"):
            yield Token(kind, value, start_line)


def _doc_block(lines: list[str], def_line: int) -> list[str]:
    """The `---` lines straight above a line."""
    out = []
    ln = def_line - 1
    while ln >= 1 and lines[ln - 1].lstrip().startswith("---"):
        out.append(lines[ln - 1].strip())
        ln -= 1
    return out


def _col_of(lines: list[str], line: int) -> int:
    text = lines[line - 1] if 0 < line <= len(lines) else ""
    return len(text) - len(text.lstrip()) + 1


def _is_meta_file(lines: list[str]) -> bool:
    """True when the file header declares a LuaLS `---@meta` stub."""
    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        if stripped.startswith("---@meta") and (len(stripped) == 8 or stripped[8].isspace()):
            return True
        if not stripped.startswith("--"):
            return False
    return False


def scan(
    text: str,
    check_table_funcs: bool = False,
    check_class_ctors: bool = False,
) -> list[UntypedParam]:
    """Every checkable parameter without a declared type on checked Lua functions."""
    code = list(tokenize(text))
    lines = text.splitlines()
    is_meta = _is_meta_file(lines)
    found: list[UntypedParam] = []
    # Stack entries are (opener, meta):
    # - opener == "function": meta == "return_fun" when the function declares `---@return ... fun(...)`
    # - opener == "(": meta == "class_ctor" when opening a direct `Class(...)` or `Subclass(...)` call,
    #                  "" otherwise
    # - opener == "{": meta == "call" for Lua table-call syntax `f { ... }`,
    #                  "typed" for tables with `---@type`/`---@class` (or assigned to a typed local),
    #                  "" otherwise
    stack: list[tuple[str, str]] = []
    typed_locals_stack: list[set[str]] = [set()]
    for i, tok in enumerate(code):
        if tok.kind == "name" and tok.value == "local":
            if i + 1 < len(code) and code[i + 1].kind == "name" and code[i + 1].value != "function":
                local_doc = _doc_block(lines, tok.line)
                if any(d.startswith("---@type") or d.startswith("---@class") for d in local_doc):
                    typed_locals_stack[-1].add(code[i + 1].value)

        in_table = bool(stack) and stack[-1][0] == "{"
        if tok.kind == "op" and tok.value == "{":
            prev = code[i - 1] if i >= 1 else None
            is_table_call = prev is not None and (
                (prev.kind == "name" and prev.value not in _NON_CALL_KEYWORDS)
                or prev.value in (")", "]")
            )
            if is_table_call:
                stack.append(("{", "call"))
                continue
            table_doc = _doc_block(lines, tok.line)
            is_typed = any(d.startswith("---@type") or d.startswith("---@class") for d in table_doc)
            if not is_typed and i >= 2 and code[i - 1].value == "=" and code[i - 2].kind == "name":
                var_name = code[i - 2].value
                if any(var_name in scope for scope in typed_locals_stack):
                    is_typed = True
            if not is_typed:
                for opener, meta in reversed(stack):
                    if opener == "function":
                        break
                    if opener == "{" and meta == "typed":
                        is_typed = True
                        break
            stack.append(("{", "typed" if is_typed else ""))
            continue
        elif tok.kind == "op" and tok.value == "(":
            prev = code[i - 1] if i >= 1 else None
            is_class_call = (
                prev is not None
                and prev.kind == "name"
                and prev.value in ("Class", "Subclass")
                and not (i >= 2 and code[i - 2].value in (".", ":"))
            )
            stack.append(("(", "class_ctor" if is_class_call else ""))
            continue
        elif tok.kind == "op" and tok.value == "}":
            if stack and stack[-1][0] == "{":
                stack.pop()
            continue
        elif tok.kind == "op" and tok.value == ")":
            if stack and stack[-1][0] == "(":
                stack.pop()
            continue
        elif tok.kind == "name" and tok.value in _OPENERS:
            if tok.value != "function":
                stack.append((tok.value, ""))
                continue
        elif tok.kind == "name" and tok.value in _CLOSERS:
            if stack and stack[-1][0] in _OPENERS:
                popped_opener, _ = stack.pop()
                if popped_opener == "function" and len(typed_locals_stack) > 1:
                    typed_locals_stack.pop()
            continue
        else:
            continue

        # Inspect enclosing context BEFORE pushing this `function` frame.
        in_class_ctor = bool(stack) and stack[-1] == ("(", "class_ctor")
        enclosing_return_fun = False
        for opener, meta in reversed(stack):
            if opener == "function":
                enclosing_return_fun = meta == "return_fun"
                break

        in_call = False
        in_typed_table = False
        for opener, meta in reversed(stack):
            if opener == "function":
                break
            if opener == "(" or (opener == "{" and meta == "call"):
                in_call = True
            elif opener == "{" and meta == "typed":
                in_typed_table = True

        # (the doc sits above the line the function starts on)
        stmt_line = tok.line
        doc = _doc_block(lines, stmt_line)
        has_return_fun = any(d.startswith("---@return") and "fun(" in d for d in doc)
        stack.append(("function", "return_fun" if has_return_fun else ""))
        typed_locals_stack.append(set())

        j = i + 1
        checked = False
        if j < len(code) and code[j].kind == "name":
            checked = True  # function f / M.f / M:f / local function f
            while j < len(code) and (code[j].kind == "name" or code[j].value in (".", ":")):
                j += 1
        elif (
            not in_table
            and i >= 2
            and code[i - 1].value == "="
            and (code[i - 2].kind == "name" or code[i - 2].value == "]")
        ):
            checked = True  # statement assignment `f = function(...)`, `M.f = ...`, `t[k] = ...`
        elif i >= 1 and code[i - 1].kind == "name" and code[i - 1].value == "return":
            checked = not enclosing_return_fun  # returned closure without enclosing `---@return fun(...)`
        elif (
            check_table_funcs
            and in_table
            and not in_call
            and not in_typed_table
            and i >= 2
            and code[i - 1].value == "="
            and (code[i - 2].kind == "name" or code[i - 2].value == "]")
        ):
            checked = True  # non-call table-literal function without enclosing `---@type`/`---@class`
        elif check_class_ctors and in_class_ctor:
            checked = True  # direct anonymous constructor argument to `Class(...)` / `Subclass(...)`

        if not checked or j >= len(code) or code[j].value != "(":
            continue
        params: list[str] = []
        j += 1
        while j < len(code) and code[j].value != ")":
            if code[j].kind == "name" or (code[j].kind == "op" and code[j].value == "..."):
                params.append(code[j].value)
            j += 1

        if any(d.startswith("---@type") and "fun(" in d for d in doc):
            continue  # the whole signature is typed
        if is_meta and any(d.startswith("---@overload") and "fun(" in d for d in doc):
            continue  # meta stub signature is typed via overload
        typed = {m.group(1) for d in doc if (m := _PARAM_DOC_RE.match(d))}
        for p in params:
            if p == "self" or p.startswith("_") or p in typed:
                continue
            found.append(UntypedParam(stmt_line, _col_of(lines, stmt_line), p))
    return found


__all__ = [
    "Token",
    "UntypedParam",
    "scan",
    "tokenize",
]
