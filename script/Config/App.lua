Config.org                       = 'Meridian'
Config.app                       = 'Meridian'

Config.orgInfo                   = {
    repository = "",
    discord = "",
    wiki = "",
    blog = "",
    reddit = ""
}

Config.gameTitle                 = "Meridian"

Config.userInitFilename          = "user"
Config.userInitFiletype          = ".ini"

Config.timeToResetToSplashscreen = 60

Config.paths                     = {
    files         = Directory.GetPrefPath(Config.org, Config.app), -- base directory using environment-agnostic path
    soundAmbiance = "./res/sound/system/audio/music/",
    soundEffects  = "./res/sound/system/audio/fx/",
    soundVoice    = "./res/sound/system/audio/voice/",
    enums         = "./script/Enums/",
    types         = "./script/Types/"
}

-- Initialize SubConfigTables
Config.audio                     = {}
Config.debug                     = {}
Config.econ                      = {}
Config.gen                       = {}
Config.game                      = {}
Config.render                    = {}
Config.ui                        = {}
Config.weapons                   = {}

function Config.getCurrentTimestamp()
    return os.time(os.date("!*t") --[[@as osdateparam]])
end
