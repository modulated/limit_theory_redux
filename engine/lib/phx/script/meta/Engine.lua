-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@class Engine
Engine = {}

---@return Window
function Engine:window() end

---@return Input
function Engine:input() end

---@return EventBus
function Engine:eventBus() end

---@return TaskQueue
function Engine:taskQueue() end

---@return HmGui
function Engine:hmGui() end

---@return Renderer
function Engine:renderer() end

function Engine.Abort() end

---@return integer
function Engine.GetBits() end

-- Return time passed since engine start.
---@return number
function Engine:getTime() end

-- Whether the GPU device was lost: nothing drawn reaches the screen
-- any more, and only a restart brings it back.
---@return boolean
function Engine.GpuLost() end

-- What went wrong with the GPU this run (the device lost, the first
-- error it reported), or "" when nothing did.
---@return string
function Engine.GpuProblem() end

---@return string
function Engine.GetVersion() end

function Engine:exit() end

function Engine.Terminate() end

function Engine.Update() end
