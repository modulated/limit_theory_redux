#!/usr/bin/env luajit
-- Headless tests of how the collector's work is spread over frames (Core.Util.GC BudgetFor).

---@type string
local repoRoot = (function()
    local src = debug.getinfo(1, "S").source:gsub("^@", "")
    return src:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-gc%-pacing%.lua$") or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. package.path
local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, quietWarn = true })

local GC = require("Core.Util.GC")

-- A cycle that keeps up takes a small share of a frame, however long the cycle has run.
for _, frameMs in ipairs({ 1, 3, 7, 16.7, 33 }) do
    local budget = GC.BudgetFor(frameMs, 0)
    assert(budget <= math.max(0.75, frameMs * 0.15) + 1e-9, "a share of the frame, no more")
    assert(budget == GC.BudgetFor(frameMs, 0.4), "the same while the heap is not far behind")
end
-- One long frame (a load, a window dragged) does not buy the collector another.
assert(GC.BudgetFor(500, 0) <= 4)
assert(GC.BudgetFor(0, 0) > 0, "the first frame's time is not known")

-- Behind the game's allocation the budget rises, without a jump and without a limit.
local last = GC.BudgetFor(3, 0.5)
for i = 51, 300 do
    local budget = GC.BudgetFor(3, i / 100)
    assert(budget > last and budget - last < 0.5, "rises evenly with the pressure")
    last = budget
end
assert(GC.BudgetFor(3, 10) > 100, "a heap far behind is caught up with")

print("test-gc-pacing: passed")
