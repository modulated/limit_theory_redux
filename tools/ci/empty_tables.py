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

from collections.abc import Sequence
from dataclasses import dataclass

from _lua_ratchet import _find_doc_tag
import untyped_params

_OPENERS = frozenset(("function", "if", "do", "repeat"))
_CLOSERS = frozenset(("end", "until"))
_SCAN_INTERESTING = frozenset(("local", "function", "if", "do", "repeat", "end", "until"))
_RET_INTERESTING = frozenset(("return", "function", "if", "do", "repeat", "end", "until"))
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


def _top_level_returned_tables(vals: Sequence[str]) -> set[str]:
    """Return identifiers `M` returned at file scope via `return M` or `return M.<field>`."""
    depth = 0
    returned: set[str] = set()
    n = len(vals)
    interesting = _RET_INTERESTING
    openers = _OPENERS
    closers = _CLOSERS
    name_chars = untyped_params._NAME_FIRST_CHARS
    for i, val in enumerate(vals):
        if val not in interesting:
            continue
        if val in openers:
            depth += 1
        elif val in closers:
            if depth > 0:
                depth -= 1
        elif depth == 0:
            if i + 1 < n and vals[i + 1][0] in name_chars:
                name = vals[i + 1]
                j = i + 2
                if j + 1 < n and vals[j] == "." and vals[j + 1][0] in name_chars:
                    j += 2
                if j >= n or vals[j] == ";":
                    returned.add(name)
    return returned


def _has_type_or_class_annotation(lines: Sequence[str], stmt_line: int) -> bool:
    """True when `stmt_line` has a preceding `---@type`/`---@class` block or inline `---@type`."""
    doc = untyped_params._doc_block(lines, stmt_line)
    if any(d.startswith("---@type") or d.startswith("---@class") for d in doc):
        return True
    if 0 < stmt_line <= len(lines):
        inline_tag = _find_doc_tag(lines[stmt_line - 1])
        if inline_tag is not None and inline_tag[0] == "type":
            return True
    return False


def scan(
    text: str,
    *,
    tokens: untyped_params.TokenStream | Sequence[untyped_params.Token] | None = None,
    lines: Sequence[str] | None = None,
) -> list[EmptyTable]:
    """Every unannotated non-module `local ... = {}` declaration in `text`."""
    if "{" not in text or "local" not in text:
        return []
    src_lines = text.splitlines() if lines is None else lines
    if untyped_params._is_meta_file(src_lines):
        return []

    stream = untyped_params._as_token_stream(text, tokens)
    vals = stream.vals
    line_of = stream.line_of
    n = len(vals)
    returned_top: set[str] | None = None

    depth = 0
    found: list[EmptyTable] = []
    interesting = _SCAN_INTERESTING
    openers = _OPENERS
    closers = _CLOSERS
    cont_ops = _CONT_OPS
    cont_words = _CONT_WORDS
    stmt_stops = _STMT_STOPS
    name_chars = untyped_params._NAME_FIRST_CHARS

    for i, val in enumerate(vals):
        if val not in interesting:
            continue
        if val in openers:
            depth += 1
            continue
        if val in closers:
            if depth > 0:
                depth -= 1
            continue
        j = i + 1
        if j >= n or vals[j][0] not in name_chars or vals[j] == "function":
            continue

        lhs = [vals[j]]
        j += 1
        while j + 1 < n and vals[j] == "," and vals[j + 1][0] in name_chars:
            lhs.append(vals[j + 1])
            j += 2

        if j >= n or vals[j] != "=":
            continue
        j += 1

        bare_empty_indices: list[int] = []
        for k in range(len(lhs)):
            if j >= n:
                break
            if vals[j] == "{" and j + 1 < n and vals[j + 1] == "}":
                nxt = vals[j + 2] if j + 2 < n else None
                is_cont = nxt is not None and (nxt in cont_ops or nxt in cont_words)
                if not is_cont:
                    bare_empty_indices.append(k)
                    j += 2
                    if j < n and vals[j] == ",":
                        j += 1
                        continue
                    break

            if k + 1 >= len(lhs):
                break
            expr_depth = 0
            while j < n:
                t_val = vals[j]
                if t_val in ("(", "[", "{"):
                    expr_depth += 1
                elif t_val in (")", "]", "}"):
                    if expr_depth == 0:
                        break
                    expr_depth -= 1
                elif t_val in openers:
                    expr_depth += 1
                elif t_val in closers:
                    if expr_depth == 0:
                        break
                    expr_depth -= 1
                elif expr_depth == 0 and t_val == ",":
                    j += 1
                    break
                elif expr_depth == 0 and (t_val == ";" or t_val in stmt_stops):
                    j = n
                    break
                j += 1

        if not bare_empty_indices:
            continue

        # Exclude top-level module tables (`local M = {}` returned at file scope).
        if depth == 0 and len(lhs) == 1:
            if returned_top is None:
                returned_top = _top_level_returned_tables(vals)
            if lhs[0] in returned_top:
                continue

        stmt_line = line_of(i)
        if _has_type_or_class_annotation(src_lines, stmt_line):
            continue

        vars_flagged = tuple(lhs[idx] for idx in bare_empty_indices)
        snippet = src_lines[stmt_line - 1].strip() if 0 < stmt_line <= len(src_lines) else ""
        found.append(
            EmptyTable(
                line=stmt_line,
                col=untyped_params._col_of(src_lines, stmt_line),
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
