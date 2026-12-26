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

When `check_table_funcs=True` (enabled globally across all checked Lua files,
including `tools/tests/`), non-call table-literal functions
(`{ field = function(p) ... }`) are also checked unless the enclosing table
literal or local declaration carries a `---@type` or `---@class` annotation.

When `check_class_ctors=True` (enabled globally across all checked Lua files,
including `tools/`), anonymous `function(...)` constructors passed directly to
`Class(...)` or `Subclass(...)` must declare every non-`self`, non-`_`-prefixed
parameter (including `...` varargs) with `---@param` (or `---@type fun(...)`)
directly above `function(...)` (or extract the constructor as a typed
`local function`).

`self`, `_`-prefixed names, other inline anonymous call arguments
(`f(function(p) ...)` and `f({ cb = function(p) ... })` /
`f { cb = function(p) ... }`), and `---@meta` stubs with `---@overload fun(...)`
remain exempt.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from bisect import bisect_right
from collections.abc import Iterator, Sequence
from dataclasses import dataclass
from typing import NamedTuple

_FAST_TOKEN_RE = re.compile(
    r"--[^\n]*"
    r"|([A-Za-z_][A-Za-z0-9_]*"
    r"|\n+"
    r"|\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])*'"
    r"|0[xX][0-9a-fA-F.]+(?:[pP][+-]?\d+)?(?:ULL|LL|ull|ll)?"
    r"|\d+\.?\d*(?:[eE][+-]?\d+)?(?:ULL|LL|ull|ll|i)?"
    r"|\.\d+(?:[eE][+-]?\d+)?"
    r"|\.\.\.|\.\.|==|~=|<=|>=|::|[-+*/%^\#<>=(){}\[\];:,.])",
    re.ASCII,
)
_LONG_TOKEN_RE = re.compile(
    r"(--\[(?P<lceq>=*)\[(?:[\s\S]*?\](?P=lceq)\]|[\s\S]*))"
    r"|--[^\n]*"
    r"|(\[(?P<lseq>=*)\[(?:[\s\S]*?\](?P=lseq)\]|[\s\S]*))"
    r"|([A-Za-z_][A-Za-z0-9_]*"
    r"|\n+"
    r"|\"(?:\\.|[^\"\\\n])*\"|'(?:\\.|[^'\\\n])*'"
    r"|0[xX][0-9a-fA-F.]+(?:[pP][+-]?\d+)?(?:ULL|LL|ull|ll)?"
    r"|\d+\.?\d*(?:[eE][+-]?\d+)?(?:ULL|LL|ull|ll|i)?"
    r"|\.\d+(?:[eE][+-]?\d+)?"
    r"|\.\.\.|\.\.|==|~=|<=|>=|::|[-+*/%^\#<>=(){}\[\];:,.])",
    re.ASCII,
)
_CHAR_KIND: dict[str, str] = {chr(c): "op" for c in range(256)}
for _c in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_":
    _CHAR_KIND[_c] = "name"
for _c in "0123456789":
    _CHAR_KIND[_c] = "number"
_CHAR_KIND['"'] = "string"
_CHAR_KIND["'"] = "string"
_CHAR_KIND["\n"] = "nl"
_CHAR_KIND["."] = "dot"

_PARAM_DOC_RE = re.compile(
    r"^---@param\s+([A-Za-z_][A-Za-z0-9_]*|\.\.\.)\??\s+"
    r"(?!(?:nil\s*\|\s*)?(?:table|any)(?:\[\])?(?:\s*\|\s*nil)?\??(?:\s|$|#))\S"
)
_NAME_FIRST_CHARS = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_")
_OPENERS = frozenset(("function", "if", "do", "repeat"))
_CLOSERS = frozenset(("end", "until"))
_INTERESTING = frozenset(("local", "function", "if", "do", "repeat", "end", "until", "{", "}", "(", ")"))
_NON_CALL_KEYWORDS = frozenset((
    "return", "and", "or", "not", "else", "elseif", "then", "do", "in", "repeat", "until", "local",
))


class Token(NamedTuple):
    kind: str  # "name", "string", "number", "op"
    value: str
    line: int


class TokenStream(NamedTuple):
    """Compact token stream storing token values and line-break checkpoints."""

    vals: list[str]
    nl_pos: list[int]
    nl_line: list[int]

    def line_of(self, idx: int) -> int:
        pos = bisect_right(self.nl_pos, idx) - 1
        return self.nl_line[pos] if pos >= 0 else 1


@dataclass(frozen=True)
class UntypedParam:
    line: int  # the function's
    col: int
    param: str


_TUPLE_NEW = tuple.__new__


def _tokenize_stream(text: str) -> TokenStream:
    """Tokenize Lua source into a compact `TokenStream` (whitespace and comments dropped)."""
    line = 1
    vals: list[str] = []
    nl_pos: list[int] = []
    nl_line: list[int] = []
    append = vals.append
    nl_pos_append = nl_pos.append
    nl_line_append = nl_line.append
    if "[[" not in text and "[=" not in text:
        for s in _FAST_TOKEN_RE.findall(text):
            if not s:
                continue
            if s[0] == "\n":
                line += len(s)
                cur_len = len(vals)
                if nl_pos and nl_pos[-1] == cur_len:
                    nl_line[-1] = line
                else:
                    nl_pos_append(cur_len)
                    nl_line_append(line)
            else:
                append(s)
    else:
        for lc_m, _, ls_m, _, s in _LONG_TOKEN_RE.findall(text):
            if s:
                if s[0] == "\n":
                    line += len(s)
                    cur_len = len(vals)
                    if nl_pos and nl_pos[-1] == cur_len:
                        nl_line[-1] = line
                    else:
                        nl_pos_append(cur_len)
                        nl_line_append(line)
                else:
                    append(s)
            elif lc_m:
                if "\n" in lc_m:
                    line += lc_m.count("\n")
                    cur_len = len(vals)
                    if nl_pos and nl_pos[-1] == cur_len:
                        nl_line[-1] = line
                    else:
                        nl_pos_append(cur_len)
                        nl_line_append(line)
            elif ls_m:
                append(ls_m)
                if "\n" in ls_m:
                    line += ls_m.count("\n")
                    cur_len = len(vals)
                    if nl_pos and nl_pos[-1] == cur_len:
                        nl_line[-1] = line
                    else:
                        nl_pos_append(cur_len)
                        nl_line_append(line)
    return TokenStream(vals, nl_pos, nl_line)


def _as_token_stream(text: str, tokens: TokenStream | Sequence[Token] | None) -> TokenStream:
    if tokens is None:
        return _tokenize_stream(text)
    if isinstance(tokens, TokenStream):
        return tokens
    vals: list[str] = []
    nl_pos: list[int] = []
    nl_line: list[int] = []
    cur_line = 1
    for i, tok in enumerate(tokens):
        vals.append(tok.value)
        if tok.line != cur_line:
            nl_pos.append(i)
            nl_line.append(tok.line)
            cur_line = tok.line
    return TokenStream(vals, nl_pos, nl_line)


def tokenize(text: str) -> Iterator[Token]:
    """The code tokens of Lua source; whitespace and comments dropped."""
    stream = _tokenize_stream(text)
    vals = stream.vals
    nl_pos = stream.nl_pos
    nl_line = stream.nl_line
    nl_len = len(nl_pos)
    nl_i = 0
    line = 1
    ck = _CHAR_KIND
    token_cls = Token
    tuple_new = _TUPLE_NEW
    for idx, s in enumerate(vals):
        while nl_i < nl_len and nl_pos[nl_i] <= idx:
            line = nl_line[nl_i]
            nl_i += 1
        c0 = s[0]
        k = ck[c0]
        if k == "dot":
            k = "number" if len(s) > 1 and "0" <= s[1] <= "9" else "op"
        elif c0 == "[" and len(s) > 1 and (s[1] == "[" or s[1] == "="):
            k = "string"
        yield tuple_new(token_cls, (k, s, line))


def _doc_block(lines: Sequence[str], def_line: int) -> list[str]:
    """The `---` lines straight above a line."""
    ln = def_line - 1
    if ln < 1 or "---" not in lines[ln - 1]:
        return []
    out: list[str] = []
    while ln >= 1 and lines[ln - 1].lstrip().startswith("---"):
        out.append(lines[ln - 1].strip())
        ln -= 1
    return out


def _col_of(lines: Sequence[str], line: int) -> int:
    text = lines[line - 1] if 0 < line <= len(lines) else ""
    return len(text) - len(text.lstrip()) + 1


def _is_meta_file(lines: Sequence[str]) -> bool:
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
    *,
    tokens: TokenStream | Sequence[Token] | None = None,
    lines: Sequence[str] | None = None,
) -> list[UntypedParam]:
    """Every checkable parameter without a declared type on checked Lua functions."""
    if "function" not in text:
        return []
    stream = _as_token_stream(text, tokens)
    vals = stream.vals
    line_of = stream.line_of
    src_lines = text.splitlines() if lines is None else lines
    is_meta = _is_meta_file(src_lines)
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
    code_len = len(vals)
    interesting = _INTERESTING
    openers = _OPENERS
    closers = _CLOSERS
    non_call_keywords = _NON_CALL_KEYWORDS
    name_chars = _NAME_FIRST_CHARS
    for i, val in enumerate(vals):
        if val not in interesting:
            continue
        if val == "{":
            prev = vals[i - 1] if i >= 1 else None
            is_table_call = prev is not None and (
                (prev[0] in name_chars and prev not in non_call_keywords)
                or prev in (")", "]")
            )
            if is_table_call:
                stack.append(("{", "call"))
                continue
            table_doc = _doc_block(src_lines, line_of(i))
            is_typed = any(d.startswith("---@type") or d.startswith("---@class") for d in table_doc)
            if not is_typed and i >= 2 and vals[i - 1] == "=" and vals[i - 2][0] in name_chars:
                var_name = vals[i - 2]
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
        if val == "(":
            prev = vals[i - 1] if i >= 1 else None
            is_class_call = (
                prev is not None
                and prev in ("Class", "Subclass")
                and not (i >= 2 and vals[i - 2] in (".", ":"))
            )
            stack.append(("(", "class_ctor" if is_class_call else ""))
            continue
        if val == "}":
            if stack and stack[-1][0] == "{":
                stack.pop()
            continue
        if val == ")":
            if stack and stack[-1][0] == "(":
                stack.pop()
            continue
        if val == "local":
            if i + 1 < code_len and vals[i + 1][0] in name_chars and vals[i + 1] != "function":
                local_doc = _doc_block(src_lines, line_of(i))
                if any(d.startswith("---@type") or d.startswith("---@class") for d in local_doc):
                    typed_locals_stack[-1].add(vals[i + 1])
            continue
        if val in openers:
            if val != "function":
                stack.append((val, ""))
                continue
        elif val in closers:
            if stack and stack[-1][0] in openers:
                popped_opener, _ = stack.pop()
                if popped_opener == "function" and len(typed_locals_stack) > 1:
                    typed_locals_stack.pop()
            continue

        # Inspect enclosing context BEFORE pushing this `function` frame.
        in_table = bool(stack) and stack[-1][0] == "{"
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
        stmt_line = line_of(i)
        doc = _doc_block(src_lines, stmt_line)
        has_return_fun = any(d.startswith("---@return") and "fun(" in d for d in doc)
        stack.append(("function", "return_fun" if has_return_fun else ""))
        typed_locals_stack.append(set())

        j = i + 1
        checked = False
        if j < code_len and vals[j][0] in name_chars:
            checked = True  # function f / M.f / M:f / local function f
            while j < code_len and (vals[j][0] in name_chars or vals[j] in (".", ":")):
                j += 1
        elif (
            not in_table
            and i >= 2
            and vals[i - 1] == "="
            and (vals[i - 2][0] in name_chars or vals[i - 2] == "]")
        ):
            checked = True  # statement assignment `f = function(...)`, `M.f = ...`, `t[k] = ...`
        elif i >= 1 and vals[i - 1] == "return":
            checked = not enclosing_return_fun  # returned closure without enclosing `---@return fun(...)`
        elif (
            check_table_funcs
            and in_table
            and not in_call
            and not in_typed_table
            and i >= 2
            and vals[i - 1] == "="
            and (vals[i - 2][0] in name_chars or vals[i - 2] == "]")
        ):
            checked = True  # non-call table-literal function without enclosing `---@type`/`---@class`
        elif check_class_ctors and in_class_ctor:
            checked = True  # direct anonymous constructor argument to `Class(...)` / `Subclass(...)`

        if not checked or j >= code_len or vals[j] != "(":
            continue
        params: list[str] = []
        j += 1
        while j < code_len and vals[j] != ")":
            vj = vals[j]
            if vj[0] in name_chars or vj == "...":
                params.append(vj)
            j += 1

        if any(d.startswith("---@type") and "fun(" in d for d in doc):
            continue  # the whole signature is typed
        if is_meta and any(d.startswith("---@overload") and "fun(" in d for d in doc):
            continue  # meta stub signature is typed via overload
        typed = {m.group(1) for d in doc if (m := _PARAM_DOC_RE.match(d))}
        for p in params:
            if p == "self" or p.startswith("_") or p in typed:
                continue
            found.append(UntypedParam(stmt_line, _col_of(src_lines, stmt_line), p))
    return found


__all__ = [
    "Token",
    "UntypedParam",
    "scan",
    "tokenize",
]
