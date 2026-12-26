--- A slot of the action bar that something is jamming: what is in it can't be
--- started, and guns in it hold their fire, until it wears off. What runs
--- already runs on. Never more than one slot at once.
---@class (exact) SlotJam
---@field ref string|nil what is jammed (ActionBar), wherever it is dragged to
---@field ends number game time it wears off
---@field start fun(ref: string, ends: number)
---@field left fun(ref: string|nil, now: number): number|nil
---@field clear fun()
local SlotJam = { ref = nil, ends = 0 }

---@param ref string
---@param ends number
function SlotJam.start(ref, ends) SlotJam.ref, SlotJam.ends = ref, ends end

--- The seconds left of it, or nil for what is not jammed.
---@param ref string|nil
---@param now number
---@return number|nil
function SlotJam.left(ref, now)
    if not ref or ref ~= SlotJam.ref or now >= SlotJam.ends then return nil end
    return SlotJam.ends - now
end

function SlotJam.clear() SlotJam.ref, SlotJam.ends = nil, 0 end

return SlotJam
