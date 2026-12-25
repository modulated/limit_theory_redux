--- Shared end-of-frame arbiter for cursor-anchored tooltips (ItemTooltip,
--- EntityTooltip, and HudSlot).
---
--- Each tooltip surface submits its hovered candidate during the frame before
--- any card draws. Once per frame, `TooltipOverlay.renderOverlay()` picks the
--- single winning candidate (topmost / last-submitted UI layer), suppresses all
--- tooltips while `ContextMenu.isOpen()`, steps one unified `HoverIntent` state
--- so warm handoffs across tooltip types are instant with zero fade-tail
--- overlap, and renders only the winning card under full group alpha.

local HoverIntent = require("UI.HmGui.Components.HoverIntent")

---@alias TooltipOwner "item"|"entity"|"slot"

---@class (exact) TooltipCandidate
---@field owner TooltipOwner
---@field key string
---@field seq integer
---@field draw fun(alpha: number)

---@class (exact) TooltipOverlay
---@field submit fun(owner: TooltipOwner, key: string, draw: fun(alpha: number))
---@field dismiss fun(owner: TooltipOwner)
---@field registerEndFrame fun(owner: TooltipOwner, fn: fun())
---@field renderOverlay fun()
local TooltipOverlay = {}

---@type HoverIntentState<TooltipCandidate>
local intent = HoverIntent.new()

---@type table<TooltipOwner, TooltipCandidate>
local pending = {}

---@type table<TooltipOwner, fun()>
local endFrameHooks = {}

---@type integer
local seq = 0

--- Register a per-frame cleanup hook run at the start of `renderOverlay()`.
---@param owner TooltipOwner
---@param fn fun()
function TooltipOverlay.registerEndFrame(owner, fn)
    endFrameHooks[owner] = fn
end

--- Submit a hovered tooltip candidate for `owner` on the current frame.
---@param owner TooltipOwner
---@param key string
---@param draw fun(alpha: number)
function TooltipOverlay.submit(owner, key, draw)
    seq = seq + 1
    pending[owner] = {
        owner = owner,
        key = key,
        seq = seq,
        draw = draw,
    }
end

--- Clear any queued candidate for `owner` and immediately dismiss `owner` if it
--- is currently shown or pending in `HoverIntent`.
---@param owner TooltipOwner
function TooltipOverlay.dismiss(owner)
    pending[owner] = nil
    if intent.shown and intent.shown.owner == owner then
        HoverIntent.reset(intent)
    elseif intent.pendingKey and intent.pendingKey:sub(1, #owner + 1) == (owner .. ":") then
        intent.pendingKey = nil
        intent.pendingSince = 0
    end
end

--- Resolve the single winning cursor-anchored tooltip for this frame and render
--- it under full group alpha. Suppressed whenever `ContextMenu.isOpen()` is true.
function TooltipOverlay.renderOverlay()
    for _, fn in pairs(endFrameHooks) do
        fn()
    end

    ---@type TooltipCandidate|nil
    local winner = nil
    for owner, candidate in pairs(pending) do
        pending[owner] = nil
        if not winner or candidate.seq > winner.seq then
            winner = candidate
        end
    end
    seq = 0

    if require("UI.HmGui.Views.Gameplay.ContextMenu").isOpen() then
        HoverIntent.reset(intent)
        return
    end

    local target, alpha = HoverIntent.step(intent, winner, winner and winner.key or nil)
    if not target then return end

    if Gui and Gui.setGroupAlpha then
        Gui:setGroupAlpha(1)
    end
    target.draw(alpha)
end

return TooltipOverlay
