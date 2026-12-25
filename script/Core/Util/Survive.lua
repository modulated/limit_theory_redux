--- What has failed, and when it is tried again.
---@class (exact) SurviveFailure
---@field at number the engine time it is tried again
---@field rest number seconds of this rest

--- Seconds a part that failed is left out before it is tried again, doubled
--- each time it fails again: one bad moment costs a blink, and a part that
--- always fails is reported now and then, not every frame.
local REST = 2

--- A script error costs the game only what failed: one panel, one effect
--- (`UICore/View`, `RenderCoreSystem`), or at worst the frame
--- (`Application:dispatch`).
---@class (exact) Survive
---@field enabled boolean set by Application when it starts; not in a run without a window or one that takes a picture: those are tests, and a test must fail
---@field resting fun(failure: SurviveFailure|nil, now: number): boolean
---@field failed fun(what: string, failure: SurviveFailure|nil, now: number): SurviveFailure
local Survive = { enabled = false }

--- Whether a part is left out now.
---@param failure SurviveFailure|nil its last failure, if any
---@param now number
---@return boolean
function Survive.resting(failure, now)
    return failure ~= nil and now < failure.at
end

--- Note that a part failed at `now`: how long it rests.
---@param what string for the log
---@param failure SurviveFailure|nil its last failure, if any
---@param now number
---@return SurviveFailure
function Survive.failed(what, failure, now)
    local rest = failure and failure.rest * 2 or REST
    Log.Warn("%s failed: left out for %d s", what, rest)
    return { at = now + rest, rest = rest }
end

return Survive
