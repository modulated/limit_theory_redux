-- Manual LuaLS type definitions for the ffi_ext Event extension
-- (ffi_ext/Event.lua). Kept in meta_manual/ so luajit_ffi_gen never overwrites them.

---@meta

--- Add events of the scripts' own after the engine's. Each name must be new.
---@param newEvents string[] the names of the new events
---@return table<string, integer> ids the new events' ids, by name
function Event.AddEvents(newEvents) end
