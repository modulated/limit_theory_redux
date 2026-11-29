---@type UIView
local MainView = UICore.View {
    name = "Main",
    noDarken = true -- the sidebar carries its own background
}

---@type UIRouter
local UIRouter = require("UI.HmGui.UICore.UIRouter")

local function distance(x1, y1, x2, y2)
    return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
end

local lastMousePos = Vec2f(0, 0)
local lastMoved = TimeStamp.Now()
local minDistance = 50 -- pixel
local timeTillBackground = 20

function MainView:onInput()
    local mousePos = Input:mouse():position()

    if distance(mousePos.x, mousePos.y, lastMousePos.x, lastMousePos.y) > minDistance then
        lastMoved = TimeStamp.Now()
        lastMousePos = mousePos
    end

    if lastMoved:getElapsed() >= timeTillBackground then
        UIRouter:getCurrentPage():setView("Background")
    end
end

function MainView:onUpdate(dt) end

function MainView:onViewOpen(isPageOpen)
    lastMoved = TimeStamp.Now()
end

function MainView:onViewClose(isPageClose) end

-- The idle screensaver view, on demand (it also opens after `timeTillBackground`
-- seconds without mouse movement).
local function switchToBackgroundView()
    UIRouter:getCurrentPage():setView("Background")
end

MainView:addContent(UIComponent.MenuScreen {
    contents = {
        UIComponent.MenuSidebar {
            contents = {
                UIComponent.MenuRaw {
                    x = 32, y = 84, w = 268, h = 68,
                    fn = function()
                        Gui:beginVerticalContainer()
                        Gui:setSpacing(6)
                        Gui:text("MERIDIAN", Cache.Font("RajdhaniBold", 48), Color(0.94, 0.97, 1.0, 1.0))
                        Gui:beginStackContainer()
                        Gui:setFixedSize(160, 2)
                        Gui:setBackgroundColor(Color(0.32, 0.78, 1.0, 0.75))
                        Gui:endContainer()
                        Gui:endContainer()
                    end
                },
                UIComponent.MenuMainNav {},
                UIComponent.MenuNav {
                    y = 980, size = 26, itemHeight = 60,
                    items = { { title = "Background", callback = switchToBackgroundView } }
                },
                UIComponent.MenuVersion(),
            }
        },
    }
})

return MainView
