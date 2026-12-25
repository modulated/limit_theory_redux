--- The mark of what is on a hotbar slot: one solid shape, white, for tinting
--- by what the slot is doing (made by tools/art/hotbar_marks.py; the guns'
--- are res/tex2d/ui/weapon_<class>.png, in WeaponsPanel).
local HotbarMark = {}

local Cache = require("Render.Cache")

---@type table<string, Tex2D>
local textures = {}

--- The mark of a mounted tool or a module's ability.
---@param name string `tool_<kind>` or `ability_<key>`
---@param kind "module"|"tool" which plain mark one with none of its own gets
---@return Tex2D
function HotbarMark.texture(name, kind)
    local tex = textures[name]
    if not tex then
        local path = "ui/mark/" .. name
        if not Resource.Exists(ResourceType.Tex2D, path) then path = string.format("ui/mark/%s", kind) end
        tex = Cache.Texture(path, true)
        textures[name] = tex
    end
    return tex
end

return HotbarMark
