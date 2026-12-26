#!/usr/bin/env python3
"""Find unannotated `pcall`/`xpcall` multi-value captures in Lua source files.

LuaLS's built-in `pcall` and `xpcall` signatures return `(boolean, any, ...)`.
When a protected call binds one or more result variables after the boolean
status variable without a preceding `---@type` annotation (e.g.
`local ok, res = pcall(...)`), LuaLS silently types `res` as `any`, turning off
`undefined-field`, `need-check-nil`, and `param-type-mismatch` checks on all
downstream uses.

This scanner flags every `pcall(...)` or `xpcall(...)` assignment that binds at
least one non-underscore result variable after the status variable without a
preceding `---@type` annotation covering those result variables. Calls that
discard results, bind only the boolean status, or use underscore-prefixed
placeholders (`_`, `_err`) are ignored, as are `---@meta` stub files.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass

from _lua_ratchet import type_spans
import untyped_params

_TYPE_DOC_RE = re.compile(r"^---@type\b(.*)$")
_STMT_KEYWORDS = frozenset((
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
    "true", "until", "while",
))


@dataclass(frozen=True)
class UnannotatedPcallCapture:
    line: int
    col: int
    call: str  # "pcall" or "xpcall"
    vars: tuple[str, ...]


def _parse_lhs_targets(
    stream: untyped_params.TokenStream,
    eq_index: int,
) -> tuple[list[str], int] | None:
    """Walk backwards from `=` to extract `(target_names, stmt_line)`."""
    vals = stream.vals
    line_of = stream.line_of
    name_chars = untyped_params._NAME_FIRST_CHARS
    j = eq_index - 1
    if j < 0:
        return None

    targets_rev: list[str] = []
    stmt_line = line_of(eq_index)

    while j >= 0:
        val = vals[j]
        if val[0] in name_chars and val not in _STMT_KEYWORDS:
            targets_rev.append(val)
            stmt_line = line_of(j)
            j -= 1
        elif val == "]":
            # Indexed LHS like `t[k]`: skip balanced `[...]` back to base.
            depth = 1
            j -= 1
            while j >= 0 and depth > 0:
                if vals[j] == "]":
                    depth += 1
                elif vals[j] == "[":
                    depth -= 1
                j -= 1
            if depth != 0:
                return None
            targets_rev.append("[]")
        else:
            break

        # Skip any member/index chain prefix on this LHS target (`a.b.c`, `a[k].b`).
        while j >= 0:
            if vals[j] == ".":
                j -= 1
                if j >= 0 and vals[j][0] in name_chars and vals[j] not in _STMT_KEYWORDS:
                    stmt_line = line_of(j)
                    j -= 1
                else:
                    break
            elif vals[j] == "]":
                depth = 1
                j -= 1
                while j >= 0 and depth > 0:
                    if vals[j] == "]":
                        depth += 1
                    elif vals[j] == "[":
                        depth -= 1
                    j -= 1
                if j >= 0 and vals[j][0] in name_chars and vals[j] not in _STMT_KEYWORDS:
                    stmt_line = line_of(j)
                    j -= 1
                else:
                    break
            else:
                break

        if j >= 0 and vals[j] == ",":
            j -= 1
            continue
        if j >= 0 and vals[j] == "local":
            stmt_line = line_of(j)
        break

    if not targets_rev:
        return None
    return list(reversed(targets_rev)), stmt_line


def _has_covering_type_doc(doc: list[str], required_count: int) -> bool:
    """True when the doc block has a `---@type` with at least `required_count` types."""
    for d in doc:
        m = _TYPE_DOC_RE.match(d)
        if m:
            spans = type_spans("type", m.group(1), m.start(1))
            if len(spans) >= required_count:
                return True
    return False


def scan(
    text: str,
    *,
    tokens: untyped_params.TokenStream | Sequence[untyped_params.Token] | None = None,
    lines: Sequence[str] | None = None,
) -> list[UnannotatedPcallCapture]:
    """Every unannotated `pcall`/`xpcall` capture binding non-underscore result vars."""
    if "pcall" not in text:
        return []
    src_lines = text.splitlines() if lines is None else lines
    if untyped_params._is_meta_file(src_lines):
        return []

    stream = untyped_params._as_token_stream(text, tokens)
    vals = stream.vals
    n = len(vals)
    found: list[UnannotatedPcallCapture] = []

    for i, val in enumerate(vals):
        if val != "pcall" and val != "xpcall":
            continue
        # Skip method/field access (`obj.pcall(...)`, `obj:pcall(...)`).
        if i > 0 and vals[i - 1] in (".", ":"):
            continue
        # Must be a call expression.
        if i + 1 >= n or vals[i + 1] != "(":
            continue
        # Must be directly assigned via `=`.
        if i == 0 or vals[i - 1] != "=":
            continue

        parsed = _parse_lhs_targets(stream, i - 1)
        if parsed is None:
            continue
        targets, stmt_line = parsed
        if len(targets) < 2:
            continue

        non_underscore_indices = [
            idx for idx in range(1, len(targets)) if not targets[idx].startswith("_")
        ]
        if not non_underscore_indices:
            continue

        required_types = non_underscore_indices[-1] + 1
        doc = untyped_params._doc_block(src_lines, stmt_line)
        if _has_covering_type_doc(doc, required_types):
            continue

        captured_vars = tuple(targets[idx] for idx in non_underscore_indices)
        found.append(
            UnannotatedPcallCapture(
                line=stmt_line,
                col=untyped_params._col_of(src_lines, stmt_line),
                call=val,
                vars=captured_vars,
            )
        )

    found.sort(key=lambda item: (item.line, item.col, item.call))
    return found


__all__ = [
    "UnannotatedPcallCapture",
    "scan",
]
