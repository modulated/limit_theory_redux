---@type UIView
local LoadgameView = UICore.View {
    name = "Loadgame",
    noDarken = true -- the sidebar and the modal carry their own backgrounds
}

---@type UIRouter
local UIRouter = require("UI.HmGui.UICore.UIRouter")
local MenuStyle = require("UI.HmGui.Styles.MenuStyle")

local SaveGame = require("Shared.Save.SaveGame")
local ControlsHelp = require("Input.ControlsHelp")
local AppActions = require("Input.ActionBindings.AppActions")

-- The pilots: one character per slot, what each has, Load (resumes that
-- character where it last saved) and Delete (arms confirmation with a danger
-- Confirm button and explicit Cancel; frees the slot for a new game). The
-- slots are read when the screen opens (SaveGame.listCached), not every frame.

-- The slot currently armed for deleting, or nil.
---@type string|nil
local armed = nil

function LoadgameView:onInput() end
function LoadgameView:onUpdate(_dt) end
function LoadgameView:onViewOpen(_isPageOpen)
    armed = nil
    SaveGame.invalidate()
end
function LoadgameView:onViewClose(_isPageClose)
    armed = nil
end

--- The slot at a row of the list (SaveGame.SLOTS order), read when shown.
---@param index integer
---@return SaveSlotEntry|nil row
local function slotRow(index)
    return SaveGame.listCached()[index]
end

---@param index integer
---@return SaveSummaryFields
local function slotFields(index)
    local r = slotRow(index)
    return SaveGame.describeFields(r and r.meta)
end

---@param index integer
---@return boolean
local function hasSlotEntry(index)
    local r = slotRow(index)
    return r ~= nil and (r.meta ~= nil or r.problem ~= nil)
end

local function switchToMainScreen()
    UIRouter:getCurrentPage():setView("Main")
end

function LoadgameView:onBack()
    if armed ~= nil then
        armed = nil
        return
    end
    switchToMainScreen()
end

---@param slot string
---@return boolean
local function isArmed(slot)
    return armed ~= nil and armed == slot
end

---@param index integer
local function deleteRow(index)
    local r = slotRow(index)
    if not r or not (r.meta or r.problem) then return end
    if isArmed(r.slot) then
        armed = nil
        SaveGame.remove(r.slot)
    else
        armed = r.slot
    end
end

-- Panel geometry matches Newgame.lua (x = 432, y = 52, w = 1508, h = 1018).
local PANEL_X, PANEL_Y = 432, 52
local PANEL_W, PANEL_H = 1508, 1018
local PAD_X = 72
local CONTENT_W = PANEL_W - PAD_X * 2 -- 1364

-- Structured columns inside the panel:
--   Pilot & location | Ship & credits | Play time & saved timestamp | Load & Delete
local COL_PILOT_X, COL_PILOT_W = PAD_X, 540
local COL_SHIP_X, COL_SHIP_W = 644, 240
local COL_TIME_RIGHT, COL_TIME_W = 1124, 216
local COL_STATUS_W = COL_TIME_RIGHT - COL_PILOT_X -- wide span for armed/problem notices

local BTN_W, BTN_H, BTN_GAP = 132, 44, 12
local BTN_LOAD_X = PANEL_W - PAD_X - BTN_W * 2 - BTN_GAP -- 1160
local BTN_DELETE_X = PANEL_W - PAD_X - BTN_W             -- 1304
local FOOT_BTN_W, FOOT_BTN_H = 200, MenuStyle.footer.buttonHeight

local HEADER_Y = 56
local HEADER_RULE_Y = 94
local ROW_TOP = 100
local ROW_H = 148

--- A horizontal hairline divider spanning the panel content width.
---@param y number
---@return MenuWidget
local function hairline(y)
    return UIComponent.MenuRaw {
        x = PAD_X, y = y, w = CONTENT_W, h = 4,
        fn = function(ctx)
            Gui:rect()
            Gui:setPosition(0, 0)
            Gui:setFixedSize(CONTENT_W, MenuStyle.line(1, ctx.s))
            Gui:setBackgroundColor(MenuStyle.color.rule)
        end,
    }
end

--- The widgets of row `i`: quiet single-line empty slot, or structured metadata
--- columns with Load/Cancel and Delete/Confirm buttons.
---@param i integer
---@return MenuWidget[]
local function rowWidgets(i)
    local y = ROW_TOP + (i - 1) * ROW_H
    local topY = y + 32
    local subY = y + 72
    local btnY = y + (ROW_H - BTN_H) / 2

    ---@return boolean
    local function rowArmed()
        local r = slotRow(i)
        return r ~= nil and isArmed(r.slot)
    end

    ---@return boolean
    local function showMetaColumns()
        local r = slotRow(i)
        return r ~= nil and r.meta ~= nil and not isArmed(r.slot)
    end

    ---@return Color
    local function primaryColor()
        local r = slotRow(i)
        return (r and r.meta and r.compatible) and MenuStyle.color.text or MenuStyle.color.dim
    end

    ---@return Color
    local function secondaryColor()
        local r = slotRow(i)
        return (r and r.meta and r.compatible) and MenuStyle.color.label or MenuStyle.color.dim
    end

    return {
        -- Empty slot: quiet single-line row, no buttons.
        UIComponent.MenuLabel {
            x = COL_PILOT_X, y = y + (ROW_H - 34) / 2, w = COL_PILOT_W, h = 34, size = 24,
            text = function() local r = slotRow(i); return r and r.name or "Empty slot" end,
            color = MenuStyle.color.dim,
            visible = function() return not hasSlotEntry(i) end,
        },
        -- Populated or unreadable slot: structured columns + actions.
        UIComponent.MenuGroup {
            visible = function() return hasSlotEntry(i) end,
            contents = {
                -- Left column: pilot name
                UIComponent.MenuLabel {
                    x = COL_PILOT_X, y = topY, w = COL_PILOT_W, h = 34, size = 26,
                    text = function() local r = slotRow(i); return r and r.name or "" end,
                    color = primaryColor,
                },
                -- Left column line 2 (normal populated / incompatible): location or version warning
                UIComponent.MenuLabel {
                    x = COL_PILOT_X, y = subY, w = COL_PILOT_W, h = 44, size = 18, font = "regular", wrap = true,
                    text = function()
                        local r = slotRow(i)
                        if r and r.incompatibleReason then return r.incompatibleReason end
                        return slotFields(i).location
                    end,
                    color = function()
                        local r = slotRow(i)
                        if r and r.incompatibleReason then return MenuStyle.color.error end
                        return MenuStyle.color.dim
                    end,
                    visible = showMetaColumns,
                },
                -- Wide notice for unreadable slot (no metadata columns to collide with)
                UIComponent.MenuLabel {
                    x = COL_PILOT_X, y = subY, w = COL_STATUS_W, h = 44, size = 18, font = "regular", wrap = true,
                    text = function() local r = slotRow(i); return r and r.problem or "" end,
                    color = MenuStyle.color.error,
                    visible = function()
                        local r = slotRow(i)
                        return r ~= nil and r.problem ~= nil and not isArmed(r.slot)
                    end,
                },
                -- Wide two-line prompt when armed for deletion
                UIComponent.MenuLabel {
                    x = COL_PILOT_X, y = subY, w = COL_STATUS_W, h = 28, size = 18, font = "regular",
                    text = "Click Confirm to permanently delete this pilot.",
                    color = MenuStyle.color.error,
                    visible = rowArmed,
                },
                UIComponent.MenuLabel {
                    x = COL_PILOT_X, y = subY + 30, w = COL_STATUS_W, h = 28, size = 18, font = "regular",
                    text = function()
                        local escKey = ControlsHelp.keyOf(AppActions.Escape) or "Esc"
                        return string.format("Click Cancel or press %s to keep this pilot.", escKey)
                    end,
                    color = MenuStyle.color.dim,
                    visible = rowArmed,
                },
                -- Middle column: ship and credits
                UIComponent.MenuLabel {
                    x = COL_SHIP_X, y = topY, w = COL_SHIP_W, h = 34, size = 20, font = "regular",
                    text = function() return slotFields(i).ship end,
                    color = primaryColor,
                    visible = showMetaColumns,
                },
                UIComponent.MenuLabel {
                    x = COL_SHIP_X, y = subY, w = COL_SHIP_W, h = 30, size = 18, font = "regular",
                    text = function() return slotFields(i).credits end,
                    color = secondaryColor,
                    visible = showMetaColumns,
                },
                -- Right metadata column: play time and saved timestamp (right-aligned)
                UIComponent.MenuLabel {
                    x = COL_TIME_RIGHT, y = topY, w = COL_TIME_W, h = 34, size = 20, font = "regular", align = "right",
                    text = function() return slotFields(i).playTime end,
                    color = secondaryColor,
                    visible = showMetaColumns,
                },
                UIComponent.MenuLabel {
                    x = COL_TIME_RIGHT, y = subY, w = COL_TIME_W, h = 30, size = 18, font = "regular", align = "right",
                    text = function() return slotFields(i).savedAt end,
                    color = MenuStyle.color.dim,
                    visible = showMetaColumns,
                },
                -- Action buttons: Load / Cancel and Delete / Confirm
                UIComponent.MenuButton {
                    x = BTN_LOAD_X, y = btnY, w = BTN_W, h = BTN_H, size = 22,
                    title = function() local r = slotRow(i); return r and isArmed(r.slot) and "Cancel" or "Load" end,
                    enabled = function()
                        local r = slotRow(i)
                        if r and isArmed(r.slot) then return true end
                        return r ~= nil and r.meta ~= nil and r.compatible == true
                    end,
                    callback = function()
                        local r = slotRow(i)
                        if r and isArmed(r.slot) then
                            armed = nil
                            return
                        end
                        if r and r.compatible then
                            armed = nil
                            Meridian:loadGame(r.slot)
                        end
                    end,
                },
                UIComponent.MenuButton {
                    x = BTN_DELETE_X, y = btnY, w = BTN_W, h = BTN_H, size = 22,
                    title = function() local r = slotRow(i); return r and isArmed(r.slot) and "Confirm" or "Delete" end,
                    style = function() local r = slotRow(i); return r and isArmed(r.slot) and "danger" or nil end,
                    enabled = function() return hasSlotEntry(i) end,
                    callback = function() deleteRow(i) end,
                },
            },
        },
        hairline(y + ROW_H),
    }
end

---@type MenuChild[]
local panelContents = {
    UIComponent.MenuLabel {
        x = COL_PILOT_X, y = HEADER_Y, w = COL_PILOT_W, h = 28, size = 18, font = "medium",
        text = "PILOT", color = MenuStyle.color.dim,
    },
    UIComponent.MenuLabel {
        x = COL_SHIP_X, y = HEADER_Y, w = COL_SHIP_W, h = 28, size = 18, font = "medium",
        text = "SHIP & CREDITS", color = MenuStyle.color.dim,
    },
    UIComponent.MenuLabel {
        x = COL_TIME_RIGHT, y = HEADER_Y, w = COL_TIME_W, h = 28, size = 18, font = "medium", align = "right",
        text = "ACTIVITY", color = MenuStyle.color.dim,
    },
    hairline(HEADER_RULE_Y),
}
for i = 1, #SaveGame.SLOTS do
    for _, w in ipairs(rowWidgets(i)) do panelContents[#panelContents + 1] = w end
end
panelContents[#panelContents + 1] = UIComponent.MenuLabel {
    x = PAD_X, y = PANEL_H - 144, w = CONTENT_W, h = 36, size = 18, font = "regular", align = "center", wrap = true,
    text = function() return SaveGame.lastProblem or "" end,
    color = MenuStyle.color.error,
}
panelContents[#panelContents + 1] = UIComponent.MenuButton {
    x = (PANEL_W - FOOT_BTN_W) / 2, y = PANEL_H - 92, w = FOOT_BTN_W, h = FOOT_BTN_H,
    title = "Back", callback = switchToMainScreen,
}
panelContents[#panelContents + 1] = UIComponent.MenuKeyHint {
    x = PANEL_W - PAD_X - 212, y = PANEL_H - 92, w = 212, h = FOOT_BTN_H,
    align = "right", label = "back",
}

LoadgameView:addContent(UIComponent.MenuScreen {
    contents = {
        UIComponent.MenuSidebar {
            contents = {
                UIComponent.MenuLabel {
                    x = 0, y = MenuStyle.sidebar.headingY, w = MenuStyle.SIDEBAR_WIDTH, h = MenuStyle.sidebar.headingHeight,
                    size = MenuStyle.sidebar.headingSize, align = "center", text = "LOAD GAME", color = MenuStyle.color.text
                },
                UIComponent.MenuMainNav { selected = 3 },
                UIComponent.MenuVersion(),
            }
        },
        UIComponent.MenuPanel {
            x = PANEL_X, y = PANEL_Y, w = PANEL_W, h = PANEL_H,
            contents = panelContents,
        },
    }
})

return LoadgameView
