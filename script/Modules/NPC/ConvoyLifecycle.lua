local StateMachine = require("Shared.Helpers.StateMachine")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")

--- Escort convoy lifecycle:
---
---   waiting <---> escorting <---> ambushed
---      |  |          |  |           |  |
---      '--+----------+--+-----------+-'+--> arrived   (terminal)
---      '--+----------+--+-----------+-'+--> abandoned (terminal)
---      '--+----------+--+-----------+-'+--> lost      (terminal)
---@enum ConvoyLifecycleState
local ConvoyLifecycleState = {
    Waiting   = "waiting",
    Escorting = "escorting",
    Ambushed  = "ambushed",
    Arrived   = "arrived",
    Abandoned = "abandoned",
    Lost      = "lost",
}

local CONVOY_TRANSITIONS = {
    [ConvoyLifecycleState.Waiting] = {
        [ConvoyLifecycleState.Escorting] = true,
        [ConvoyLifecycleState.Ambushed]  = true,
        [ConvoyLifecycleState.Arrived]   = true,
        [ConvoyLifecycleState.Abandoned] = true,
        [ConvoyLifecycleState.Lost]      = true,
    },
    [ConvoyLifecycleState.Escorting] = {
        [ConvoyLifecycleState.Waiting]   = true,
        [ConvoyLifecycleState.Ambushed]  = true,
        [ConvoyLifecycleState.Arrived]   = true,
        [ConvoyLifecycleState.Abandoned] = true,
        [ConvoyLifecycleState.Lost]      = true,
    },
    [ConvoyLifecycleState.Ambushed] = {
        [ConvoyLifecycleState.Waiting]   = true,
        [ConvoyLifecycleState.Escorting] = true,
        [ConvoyLifecycleState.Arrived]   = true,
        [ConvoyLifecycleState.Abandoned] = true,
        [ConvoyLifecycleState.Lost]      = true,
    },
    [ConvoyLifecycleState.Arrived]   = {},
    [ConvoyLifecycleState.Abandoned] = {},
    [ConvoyLifecycleState.Lost]      = {},
}

--- Validated escort convoy lifecycle StateMachine and canonical status queries.
--- Shared by `Actions/Convoy.lua`, `MissionsAndLaw.lua`, `ContractBoard.lua`,
--- `StatusPanel.lua`, and `StationTabs/Contracts.lua`.
local ConvoyLifecycle = {}

ConvoyLifecycle.State = ConvoyLifecycleState
ConvoyLifecycle.Transitions = CONVOY_TRANSITIONS

--- Build a validated lifecycle StateMachine for a convoy run.
---@param initial ConvoyLifecycleState|nil
---@return StateMachine
function ConvoyLifecycle.create(initial)
    return StateMachine.new(
        "ConvoyLifecycle",
        initial or ConvoyLifecycleState.Waiting,
        CONVOY_TRANSITIONS
    )
end

--- Ensure `run.lifecycle` exists and return it.
---@param run NpcConvoyRun
---@return StateMachine
function ConvoyLifecycle.ensure(run)
    if not run.lifecycle then
        run.lifecycle = ConvoyLifecycle.create(ConvoyLifecycleState.Waiting)
    end
    return run.lifecycle
end

--- Current lifecycle state of a convoy run (defaults to `waiting` if uninitialized).
---@param run NpcConvoyRun|nil
---@return ConvoyLifecycleState|nil
function ConvoyLifecycle.state(run)
    if not run then return nil end
    if run.lifecycle then
        ---@type ConvoyLifecycleState
        local st = run.lifecycle:get()
        return st
    end
    return ConvoyLifecycleState.Waiting
end

--- Transition a convoy run to `to` through its validated StateMachine.
---@param run NpcConvoyRun|nil
---@param to ConvoyLifecycleState
---@param why string|nil
---@return boolean moved
function ConvoyLifecycle.transition(run, to, why)
    if not run then return false end
    return ConvoyLifecycle.ensure(run):to(to, why)
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isWaiting(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Waiting
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isEscorting(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Escorting
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isAmbushed(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Ambushed
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isArrived(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Arrived
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isAbandoned(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Abandoned
end

---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isLost(run)
    return ConvoyLifecycle.state(run) == ConvoyLifecycleState.Lost
end

--- Whether the convoy run has reached a terminal state (`arrived`, `abandoned`, or `lost`).
---@param run NpcConvoyRun|nil
---@return boolean
function ConvoyLifecycle.isTerminal(run)
    local st = ConvoyLifecycle.state(run)
    return st == ConvoyLifecycleState.Arrived
        or st == ConvoyLifecycleState.Abandoned
        or st == ConvoyLifecycleState.Lost
end

--- Canonical convoy status query shared by `Actions/Convoy`, `StatusPanel`,
--- and `StationTabs/Contracts`.
--- When `record` is provided, ship destruction/removal (before arrival) maps
--- to `lost`. When only `run` is provided, returns the run's lifecycle state.
---@param record NpcRecord|nil
---@param run NpcConvoyRun|nil
---@return ConvoyLifecycleState
function ConvoyLifecycle.status(record, run)
    local c = run or (record and record.convoy) or nil
    if c and ConvoyLifecycle.isArrived(c) then
        return ConvoyLifecycleState.Arrived
    end
    if record and (not c or NpcLifecycle:isDead(record) or NpcLifecycle:isRemoved(record)) then
        return ConvoyLifecycleState.Lost
    end
    if not c then
        return ConvoyLifecycleState.Lost
    end
    return ConvoyLifecycle.state(c) or ConvoyLifecycleState.Waiting
end

return ConvoyLifecycle
