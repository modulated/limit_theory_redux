---@type UIView
local TitleView = UICore.View {
    name = "Title"
}

---@type UIRouter
local UIRouter = require("UI.HmGui.UICore.UIRouter")
local MusicPlayer = require('Shared.Audio.MusicPlayer')
local Bindings = require('States.ApplicationBindings')

local logoOpacity = 0
local textOpacity = 0
local logoReachedMaxOpacity = false
local logoScale = 0
local logoStartScale = 0.5
local logoTargetScale = 1.0
local timeOpened = nil
local timeLogoReachedMaxOpacity = nil
local animationInMs = 2000
local animationTextInMs = 2000
local animationInverse = false
local skipTitle = GameState.skipTitleScreen

local function inOutCubic(t, b, c, d)
    t = t / d * 2
    if t < 1 then
        return c / 2 * t * t * t + b
    else
        t = t - 2
        return c / 2 * (t * t * t + 2) + b
    end
end

function TitleView:onInput()
    if Bindings.All:get() == 1 and timeOpened and timeOpened:getElapsed() > 1 then
        skipTitle = true
    end
end

function TitleView:onUpdate(_dt)
    if not timeOpened then
        return
    end

    local elapsedTimeSinceOpen = timeOpened:getElapsedMs()

    if logoOpacity < 1 and not logoReachedMaxOpacity then
        logoOpacity = math.max(0, math.min(inOutCubic(elapsedTimeSinceOpen, 0, 1, 2000), 1))
        textOpacity = logoOpacity
    else
        if not timeLogoReachedMaxOpacity then
            logoReachedMaxOpacity = true
            timeLogoReachedMaxOpacity = TimeStamp.Now()
        end

        if timeLogoReachedMaxOpacity:getElapsedMs() < animationTextInMs then
            if not animationInverse then
                textOpacity = math.max(0,
                    math.min(inOutCubic(timeLogoReachedMaxOpacity:getElapsedMs(), 1, 0 - 1, animationTextInMs), 1))
            else
                textOpacity = math.max(0,
                    math.min(inOutCubic(timeLogoReachedMaxOpacity:getElapsedMs(), 0, 1 - 0, animationTextInMs), 1))
            end
        elseif timeLogoReachedMaxOpacity:getElapsedMs() > animationTextInMs then
            timeLogoReachedMaxOpacity = TimeStamp.Now()
            animationInverse = not animationInverse
        end
    end

    if elapsedTimeSinceOpen < animationInMs then
        logoScale = inOutCubic(elapsedTimeSinceOpen, logoStartScale, logoTargetScale - logoStartScale, animationInMs)
    else
        logoScale = logoTargetScale
    end

    if skipTitle then
        UIRouter:getCurrentPage():setView("Main")
    end
end

function TitleView:onViewOpen(isPageOpen)
    if isPageOpen then
        GameState:SetState(Enums.GameStates.Splashscreen)

        if GameState.audio.soundEnabled then
            MusicPlayer:setVolume(GameState.audio.musicVolume)
        else
            MusicPlayer:setVolume(0)
        end
        if Meridian then
            require("Shared.Audio.MusicDirector"):stop(Meridian)
        end
        MusicPlayer:queueTrack(GameState.audio.menuTheme, true)
        timeOpened = TimeStamp.Now()
    end
end

function TitleView:onViewClose(isPageClose)
    if isPageClose then
        MusicPlayer:clearQueue()
    end
end

local function calculateScaledSize(containerWidth, containerHeight, imageWidth, imageHeight)
    local containerRatio = containerWidth / containerHeight
    local imageRatio = imageWidth / imageHeight

    if containerRatio > imageRatio then
        local scaleFactor = containerHeight / imageHeight
        return imageWidth * scaleFactor, imageHeight * scaleFactor
    else
        local scaleFactor = containerWidth / imageWidth
        return imageWidth * scaleFactor, imageHeight * scaleFactor
    end
end

local function getScaledImageSize(containerWidth, containerHeight, imageWidth, imageHeight)
    local availableWidth = containerWidth
    local availableHeight = containerHeight

    local newImageWidth, newImageHeight = calculateScaledSize(availableWidth, availableHeight, imageWidth, imageHeight)
    return newImageWidth, newImageHeight
end

-- The wordmark (res/images/meridian_wordmark.svg, rendered to 4096 px):
-- loaded with its mip chain, so the UI draws it smoothly at any size
local LOGO_ASPECT = 674 / 4096
-- and a soft dark shadow of it, drawn under it so it reads over a bright
-- planet in the background
local logoTexture, shadowTexture = nil, nil
local function logo()
    logoTexture = logoTexture or Cache.Texture("ui/meridian_wordmark", true)
    return logoTexture
end
local function logoShadow()
    shadowTexture = shadowTexture or Cache.Texture("ui/meridian_wordmark_shadow", true)
    return shadowTexture
end

local titleContainer = UIComponent.Container {
    align = { AlignHorizontal.Stretch, AlignVertical.Stretch },
    childrenAlign = { AlignHorizontal.Center, AlignVertical.Center },
    padding = { 0, 0 },
    margin = { 0, 0 },
    layoutType = GuiLayoutType.Vertical,
    contents = {
        UIComponent.RawInput { fn = function()
            -- About 62% of the window wide (no more than 1400 px), scaling in
            local width = math.floor(math.min(Window:width() * 0.62, 1400) * logoScale)
            local height = math.floor(width * LOGO_ASPECT)
            Gui:beginStackContainer()
            Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
            Gui:image(logoShadow())
            Gui:setFixedSize(width, height)
            Gui:setOpacity(0.8 * logoOpacity)
            Gui:image(logo())
            Gui:setFixedSize(width, height)
            Gui:setOpacity(logoOpacity)
            Gui:endContainer()
        end
        }
    }
}

local textContainer = UIComponent.Container {
    align = { AlignHorizontal.Stretch, AlignVertical.Stretch },
    childrenAlign = { AlignHorizontal.Center, AlignVertical.Bottom },
    padding = { 0, 100 },
    margin = { 0, 0 },
    layoutType = GuiLayoutType.Vertical,
    contents = {
        UIComponent.RawInput { fn = function()
            Gui:text("PRESS ANY KEY TO CONTINUE", Cache.Font("Unageo-Medium", 20), Color(1, 1, 1, textOpacity))
        end }
    }
}

local versionContainer = UIComponent.Container {
    align = { AlignHorizontal.Stretch, AlignVertical.Stretch },
    childrenAlign = { AlignHorizontal.Right, AlignVertical.Bottom },
    padding = { 28, 22 },
    margin = { 0, 0 },
    layoutType = GuiLayoutType.Vertical,
    contents = {
        UIComponent.RawInput { fn = function()
            Gui:text("v" .. tostring(Config.gameVersion), Cache.Font("FiraMono", 13), Color(0.70, 0.78, 0.86, 0.75))
        end }
    }
}

TitleView:addContent(titleContainer)
TitleView:addContent(textContainer)
TitleView:addContent(versionContainer)

return TitleView
