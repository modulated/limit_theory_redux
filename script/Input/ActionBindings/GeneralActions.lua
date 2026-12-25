local ActionBinding = require('Input.ActionBinding')
local Control = require('Input.Control')

--- General actions shared across game states (camera cycling, map, autopilot, debug)
local GeneralActions = {
    ---@type ActionBinding
    CycleCamera = ActionBinding({
        label = "Cycle camera", group = "Camera",
        keyboard = { Control.Single(Button.KeyboardC) },
        gamepad = { Control.Single(Button.GamepadSelect) },
    }),

    ---@type ActionBinding
    CycleMapMode = ActionBinding({
        label = "Open / switch map (system, galaxy)", group = "Map",
        keyboard = { Control.Single(Button.KeyboardM) },
    }),

    ---@type ActionBinding
    AutoPilotToggle = ActionBinding({
        label = "Autopilot / set course (map)", group = "Map",
        keyboard = { Control.Single(Button.KeyboardN) },
    }),

    ---@type ActionBinding
    OrbitTarget = ActionBinding({
        label = "Orbit target at optimal range (again to stop)", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardV) },
    }),

    --- Fire a weapon group at the selected target, or stop it (Meridian's
    --- WeaponGroups). With Ctrl held these keys are the debug tools'.
    ---@type ActionBinding
    ToggleWeaponGroup1 = ActionBinding({
        label = "Weapon group 1: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF1) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup2 = ActionBinding({
        label = "Weapon group 2: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF2) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup3 = ActionBinding({
        label = "Weapon group 3: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF3) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup4 = ActionBinding({
        label = "Weapon group 4: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF4) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup5 = ActionBinding({
        label = "Weapon group 5: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF5) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup6 = ActionBinding({
        label = "Weapon group 6: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF6) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup7 = ActionBinding({
        label = "Weapon group 7: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF7) },
    }),

    ---@type ActionBinding
    ToggleWeaponGroup8 = ActionBinding({
        label = "Weapon group 8: fire at the target / stop", group = "Combat",
        keyboard = { Control.Single(Button.KeyboardF8) },
    }),

    --- Hang where you are over the body whose gravity well you are in:
    --- its pull cancelled, moving with it (GravityWellSystem).
    ---@type ActionBinding
    HoldPosition = ActionBinding({
        label = "Hold position in a gravity well (hover / station-keep)", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardBackspace) },
    }),

    --- The jump drive, on the galaxy map: to the selected system, or cancel.
    ---@type ActionBinding
    Jump = ActionBinding({
        label = "Jump drive to the selected system (galaxy map)", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardJ) },
    }),

    --- What is in reach: dock or undock, jump through a gate, enter an
    --- unstable anomaly (Meridian:interaction; its prompt is on the thing).
    ---@type ActionBinding
    Interact = ActionBinding({
        label = "Interact: dock / undock, jump through a gate, enter an anomaly", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardF) },
    }),


    ---@type ActionBinding
    Hail = ActionBinding({
        label = "Hail the target (Shift: demand cargo)", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardH) },
    }),

    ---@type ActionBinding
    Cloak = ActionBinding({
        label = "Cloak on / off", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardX) },
    }),

    ---@type ActionBinding
    SensorScan = ActionBinding({
        label = "Scan the selected signal or locked target (again: stop)", group = "Sensors",
        keyboard = { Control.Single(Button.KeyboardG) },
    }),

    ---@type ActionBinding
    SensorPulse = ActionBinding({
        label = "Sensor pulse: narrows every signal; pulse again from elsewhere to triangulate", group = "Sensors",
        keyboard = { Control.Single(Button.KeyboardZ) },
    }),

    --- Lock the nearest hostile ship; again, the next nearest. (Shift: the
    --- next signal; Ctrl: the next rock in the mining laser's reach.)
    ---@type ActionBinding
    TargetNearest = ActionBinding({
        label = "Target nearest hostile (again: next); Shift: next signal; Ctrl: next rock in mining reach", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardTab) },
    }),

    --- The overview: what is in the system, nearest first. Always on screen
    --- in brief; expanded, the cursor is free for it and the mouse does not
    --- steer.
    ---@type ActionBinding
    Overview = ActionBinding({
        label = "Overview: expand / shrink", group = "Map",
        keyboard = { Control.Single(Button.KeyboardR) },
    }),

    --- The action bar's slots: whatever is in a slot (an active module, the
    --- mining laser) is used on its key (Meridian:useAction)
    ---@type ActionBinding
    Module1 = ActionBinding({
        label = "Action bar slot 1", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey1) },
    }),

    ---@type ActionBinding
    Module2 = ActionBinding({
        label = "Action bar slot 2", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey2) },
    }),

    ---@type ActionBinding
    Module3 = ActionBinding({
        label = "Action bar slot 3", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey3) },
    }),

    ---@type ActionBinding
    Module4 = ActionBinding({
        label = "Action bar slot 4", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey4) },
    }),

    ---@type ActionBinding
    Module5 = ActionBinding({
        label = "Action bar slot 5", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey5) },
    }),

    ---@type ActionBinding
    Module6 = ActionBinding({
        label = "Action bar slot 6", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey6) },
    }),

    ---@type ActionBinding
    Module7 = ActionBinding({
        label = "Action bar slot 7", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey7) },
    }),

    ---@type ActionBinding
    Module8 = ActionBinding({
        label = "Action bar slot 8", group = "Flight",
        keyboard = { Control.Single(Button.KeyboardKey8) },
    }),

    --- The drawer's tabs: each opens the drawer on its tab and closes it
    --- again; while it is open the cursor is free
    --- (UI/HmGui/Views/Gameplay/WindowsPanel.lua)
    ---@type ActionBinding
    Inventory = ActionBinding({
        label = "Inventory (credits, hold)", group = "General",
        keyboard = { Control.Single(Button.KeyboardI) },
    }),

    ---@type ActionBinding
    Ship = ActionBinding({
        label = "Ship (status, fit)", group = "General",
        keyboard = { Control.Single(Button.KeyboardU) },
    }),

    ---@type ActionBinding
    Standings = ActionBinding({
        label = "Standings (factions)", group = "General",
        keyboard = { Control.Single(Button.KeyboardY) },
    }),

    ---@type ActionBinding
    Career = ActionBinding({
        label = "Career (professions)", group = "General",
        keyboard = { Control.Single(Button.KeyboardK) },
    }),

    ---@type ActionBinding
    Fleet = ActionBinding({
        label = "Fleet (your ships)", group = "General",
        keyboard = { Control.Single(Button.KeyboardO) },
    }),

    ---@type ActionBinding
    Holdings = ActionBinding({
        label = "Holdings (outposts, forces)", group = "General",
        keyboard = { Control.Single(Button.KeyboardP) },
    }),

    ---@type ActionBinding
    Academy = ActionBinding({
        label = "Academy (new pilot's training)", group = "General",
        keyboard = { Control.Single(Button.KeyboardB) },
    }),

    ---@type ActionBinding
    MessageLog = ActionBinding({
        label = "Message log", group = "General",
        keyboard = { Control.Single(Button.KeyboardL) },
    }),

    ---@type ActionBinding
    ReloadShaders = ActionBinding({
        label = "Reload shaders", group = "Debug",
        keyboard = {
            Control.Combo(Button.KeyboardControlLeft, Button.KeyboardF5),
            Control.Combo(Button.KeyboardControlRight, Button.KeyboardF5),
        },
    }),

    --- Render info overlay (Application): Ctrl+Shift+F3, either Ctrl and either Shift
    ---@type ActionBinding
    RenderInfoOverlay = ActionBinding({
        label = "Render info", group = "Debug",
        keyboard = {
            Control.Combo(Button.KeyboardControlLeft, Button.KeyboardShiftLeft, Button.KeyboardF3),
            Control.Combo(Button.KeyboardControlLeft, Button.KeyboardShiftRight, Button.KeyboardF3),
            Control.Combo(Button.KeyboardControlRight, Button.KeyboardShiftLeft, Button.KeyboardF3),
            Control.Combo(Button.KeyboardControlRight, Button.KeyboardShiftRight, Button.KeyboardF3),
        },
    }),
}

return GeneralActions
