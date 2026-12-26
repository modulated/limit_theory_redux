#!/usr/bin/env python3
"""Find explicit `unknown` type annotations in LuaLS doc comments.

While `tools/ci/no_unknown.py` enforces LuaLS's inferred `no-unknown`
diagnostics, explicit `unknown` annotations in `---@param`, `---@return`,
`---@field`, `---@type`, `---@cast`, `---@overload`, `---@alias`, and inline
`--[[@as ...]]` spans still erase static field, nil, and argument checking.
Replacing explicit `unknown` with concrete `---@class` records, unions, or
`---@generic` parameters restores static verification.

This module reuses the type-span and string-masking parser from
`tools/ci/_lua_ratchet.py` so prose comments and quoted string literal types
are ignored.

Every finding is enforced strictly with zero allowance.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass

from _lua_ratchet import AnnotationLineSpans, scan_token

_UNKNOWN_TOKEN_RE = re.compile(r"(?<![\w.])unknown(?![\w.])")


@dataclass(frozen=True)
class ExplicitUnknown:
    line: int
    col: int
    tag: str
    snippet: str


def scan(
    text: str,
    *,
    spans: Sequence[AnnotationLineSpans] | None = None,
) -> list[ExplicitUnknown]:
    """Every `---@param`, `---@return`, `---@field`, `---@type`, `---@cast`, `---@overload`, `---@alias`, or `--[[@as ...]]` with an explicit `unknown` type."""
    return [
        ExplicitUnknown(line=line_no, col=col, tag=tag, snippet=snippet)
        for line_no, col, tag, snippet in scan_token(text, _UNKNOWN_TOKEN_RE, spans=spans)
    ]


__all__ = [
    "ExplicitUnknown",
    "scan",
]
