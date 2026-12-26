#!/usr/bin/env python3
"""Find unannotated non-module empty local table declarations (`local x = {}`).

When a local variable is initialized with a bare empty table literal `{}` without
a `---@type` or `---@class` annotation, LuaLS infers an open empty table shape
that disables strict element/field checks and can widen downstream types.

This scanner flags every `local <name>[, ...] = <rhs>[, ...]` declaration where
at least one RHS expression is a bare `{}` literal and the declaration has
neither a preceding `---@type` / `---@class` annotation block nor an inline
`---@type` comment on the declaration line.

Top-level module tables (`local M = {}` at file scope where the file returns
`M` or `M.<field>` at file scope) and `---@meta` stub files are excluded.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

from dataclasses import dataclass

from _lua_ratchet import _find_doc_tag
import untyped_params

_OPENERS = frozenset(("function", "if", "do", "repeat"))
_CLOSERS = frozenset(("end", "until"))
_CONT_OPS = frozenset((
    ".", ":", "[", "(", "..", "+", "-", "*", "/", "%", "^",
    "==", "~=", "<", "<=", ">", ">=",
))
_CONT_WORDS = frozenset(("and", "or"))
_STMT_STOPS = frozenset((
    "local", "return", "if", "for", "while", "repeat", "do",
    "end", "else", "elseif", "until", "break", "goto",
))


@dataclass(frozen=True)
class EmptyTable:
    line: int
    col: int
    vars: tuple[str, ...]
    snippet: str


def _top_level_returned_tables(code: list[untyped_params.Token]) -> set[str]:
    """Return identifiers `M` returned at file scope via `return M` or `return M.<field>`."""
    depth = 0
    returned: set[str] = set()
    n = len(code)
    for i, tok in enumerate(code):
        if tok.kind == "name" and tok.value in _OPENERS:
            depth += 1
        elif tok.kind == "name" and tok.value in _CLOSERS:
            depth = max(0, depth - 1)
        elif depth == 0 and tok.kind == "name" and tok.value == "return":
            if i + 1 < n and code[i + 1].kind == "name":
                name = code[i + 1].value
                j = i + 2
                if (
                    j + 1 < n
                    and code[j].kind == "op"
                    and code[j].value == "."
                    and code[j + 1].kind == "name"
                ):
                    j += 2
                nxt = code[j] if j < n else None
                if nxt is None or (nxt.kind == "op" and nxt.value == ";"):
                    returned.add(name)
    return returned


def _has_type_or_class_annotation(lines: list[str], stmt_line: int) -> bool:
    """True when `stmt_line` has a preceding `---@type`/`---@class` block or inline `---@type`."""
    doc = untyped_params._doc_block(lines, stmt_line)
    if any(d.startswith("---@type") or d.startswith("---@class") for d in doc):
        return True
    if 0 < stmt_line <= len(lines):
        inline_tag = _find_doc_tag(lines[stmt_line - 1])
        if inline_tag is not None and inline_tag[0] == "type":
            return True
    return False


def scan(text: str) -> list[EmptyTable]:
    """Every unannotated non-module `local ... = {}` declaration in `text`."""
    lines = text.splitlines()
    if untyped_params._is_meta_file(lines):
        return []

    code = list(untyped_params.tokenize(text))
    n = len(code)
    returned_top = _top_level_returned_tables(code)

    depth = 0
    found: list[EmptyTable] = []

    for i, tok in enumerate(code):
        if tok.kind == "name" and tok.value in _OPENERS:
            depth += 1
        elif tok.kind == "name" and tok.value in _CLOSERS:
            depth = max(0, depth - 1)

        if tok.kind != "name" or tok.value != "local":
            continue
        j = i + 1
        if j >= n or code[j].kind != "name" or code[j].value == "function":
            continue

        lhs = [code[j].value]
        j += 1
        while (
            j + 1 < n
            and code[j].kind == "op"
            and code[j].value == ","
            and code[j + 1].kind == "name"
        ):
            lhs.append(code[j + 1].value)
            j += 2

        if j >= n or code[j].kind != "op" or code[j].value != "=":
            continue
        j += 1

        bare_empty_indices: list[int] = []
        for k in range(len(lhs)):
            if j >= n:
                break
            if (
                code[j].kind == "op"
                and code[j].value == "{"
                and j + 1 < n
                and code[j + 1].kind == "op"
                and code[j + 1].value == "}"
            ):
                nxt = code[j + 2] if j + 2 < n else None
                is_cont = nxt is not None and (
                    (nxt.kind == "op" and nxt.value in _CONT_OPS)
                    or (nxt.kind == "name" and nxt.value in _CONT_WORDS)
                )
                if not is_cont:
                    bare_empty_indices.append(k)
                    j += 2
                    if j < n and code[j].kind == "op" and code[j].value == ",":
                        j += 1
                        continue
                    break

            if k + 1 >= len(lhs):
                break
            expr_depth = 0
            while j < n:
                t = code[j]
                if t.kind == "op" and t.value in ("(", "[", "{"):
                    expr_depth += 1
                elif t.kind == "op" and t.value in (")", "]", "}"):
                    if expr_depth == 0:
                        break
                    expr_depth -= 1
                elif t.kind == "name" and t.value in _OPENERS:
                    expr_depth += 1
                elif t.kind == "name" and t.value in _CLOSERS:
                    if expr_depth == 0:
                        break
                    expr_depth -= 1
                elif expr_depth == 0 and t.kind == "op" and t.value == ",":
                    j += 1
                    break
                elif expr_depth == 0 and (
                    (t.kind == "op" and t.value == ";")
                    or (t.kind == "name" and t.value in _STMT_STOPS)
                ):
                    j = n
                    break
                j += 1

        if not bare_empty_indices:
            continue

        # Exclude top-level module tables (`local M = {}` returned at file scope).
        if depth == 0 and len(lhs) == 1 and lhs[0] in returned_top:
            continue

        stmt_line = tok.line
        if _has_type_or_class_annotation(lines, stmt_line):
            continue

        vars_flagged = tuple(lhs[idx] for idx in bare_empty_indices)
        snippet = lines[stmt_line - 1].strip() if 0 < stmt_line <= len(lines) else ""
        found.append(
            EmptyTable(
                line=stmt_line,
                col=untyped_params._col_of(lines, stmt_line),
                vars=vars_flagged,
                snippet=snippet,
            )
        )

    found.sort(key=lambda item: (item.line, item.col))
    return found


__all__ = [
    "EmptyTable",
    "scan",
]
