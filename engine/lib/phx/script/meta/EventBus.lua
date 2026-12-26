-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@class (exact) EventBus: ffi.cdata*
EventBus = {}

---@return number
function EventBus:getTimeScale() end

---@param scaleFactor number
function EventBus:setTimeScale(scaleFactor) end

---@param eventId integer
---@return boolean
function EventBus:hasRustPayload(eventId) end

---@param eventId integer
---@param eventName string
---@param frameStage FrameStage
---@param rustPayload boolean
function EventBus:register(eventId, eventName, frameStage, rustPayload) end

---@param eventId integer
function EventBus:unregister(eventId) end

---@generic T
---@overload fun(self: EventBus, eventType: integer, ctxTable: T|nil, callbackFunc: fun(ctx: T|nil, eventData: EventData, payload: PayloadValue|nil)): integer
function EventBus:subscribe(eventId, entityId) end

---@param tunnelId integer
function EventBus:unsubscribe(tunnelId) end

---@overload fun(self: EventBus, eventType: integer, ctxTable: EventBusContext|nil, payload: Payload|nil)
function EventBus:send(eventId, entityId, payload) end

function EventBus:startEventIteration() end

-- Iterates over events of the frame.
-- Returns `None`/`nil` when there are no more events.
---@return EventData?
function EventBus:nextEvent() end

function EventBus:printFrameStageMap() end
