-- Manual LuaLS type definitions for the global `Config` namespace
-- (`script/Config/**/*.lua`).
-- Kept in meta_manual/ so luajit-ffi-gen never overwrites them.

---@meta

---@class (exact) ConfigCreditEntry
---@field name string
---@field teams? string

---@class (exact) ConfigCreditStyleFont
---@field size number
---@field weight? number
---@field family string

---@class (exact) ConfigCreditStyle
---@field font ConfigCreditStyleFont
---@field brush Color

---@class ConfigCredits
---@field [string] ConfigCreditEntry[]
local _ConfigCredits = {}
---@return { [1]: string, [2]: ConfigCreditStyle }[]
function _ConfigCredits:formatted() end

---@class (exact) ConfigAudioGeneral
---@field effectsVolume integer
---@field mainMenu string
---@field mainMenuMusicEnabled boolean
---@field masterVolume integer
---@field musicVolume number
---@field soundEnabled boolean
---@field soundMax integer
---@field soundMin integer
---@field supportedFormats string[]
---@field voiceVolume number

---@class (exact) ConfigAudioSounds
---@field click SFXObject

---@class (exact) ConfigAudio
---@field general ConfigAudioGeneral
---@field sounds ConfigAudioSounds

---@class (exact) ConfigDebugPhysics
---@field drawBoundingBoxesLocal boolean
---@field drawBoundingBoxesworld boolean
---@field drawWireframes boolean

---@class (exact) ConfigDebug
---@field instantJobs boolean
---@field jobSpeed integer
---@field metricsEnabled boolean
---@field physics ConfigDebugPhysics
---@field printConfig boolean
---@field showMapActionLines boolean
---@field timeAccelFactor integer
---@field window boolean
---@field windowSection? string

---@class (exact) ConfigEcon
---@field eInventory integer
---@field eStartCredits integer
---@field inputBacklog integer
---@field jobIterations integer
---@field lowAttentionUpdateRate integer
---@field markdown number
---@field markup number
---@field pStartCredits integer
---@field pickupDistWeightMine integer
---@field pickupDistWeightTran integer

---@class (exact) ConfigGameAcademyGraduationHullsEntryItemsEntry
---@field count integer
---@field name string

---@class (exact) ConfigGameAcademyGraduationHullsEntryItemsEntry2
---@field count integer
---@field name string

---@class (exact) ConfigGameAcademyGraduationHullsEntryItemsEntry3
---@field count integer
---@field name string

---@class (exact) ConfigGameAcademyGraduationHullsEntry
---@field hull string
---@field items ConfigGameAcademyGraduationHullsEntryItemsEntry2[]|ConfigGameAcademyGraduationHullsEntryItemsEntry3[]|ConfigGameAcademyGraduationHullsEntryItemsEntry[]
---@field note string
---@field role string

---@class (exact) ConfigGameAcademyGraduation
---@field hulls ConfigGameAcademyGraduationHullsEntry[]

---@class (exact) ConfigGameAcademy
---@field chapters AcademyChapter[]
---@field graduation ConfigGameAcademyGraduation

---@class (exact) ConfigGameActionBar
---@field slots integer

---@class (exact) ConfigGameAnomalies
---@field damage number
---@field loudShare number
---@field maxRisk number
---@field period integer
---@field periodSpread integer
---@field quietLoudness number
---@field respawnCooldown integer
---@field riskBelow integer

---@class (exact) ConfigGameAttritionLosses
---@field blockadeRunner { [1]: string, [2]: integer }[]
---@field mercenary { [1]: string, [2]: integer }[]
---@field miner { [1]: string, [2]: integer }[]
---@field pirate { [1]: string, [2]: integer }[]
---@field pirateMerchant { [1]: string, [2]: integer }[]
---@field pirateMiner { [1]: string, [2]: integer }[]
---@field pirateScout { [1]: string, [2]: integer }[]
---@field security { [1]: string, [2]: integer }[]
---@field trader { [1]: string, [2]: integer }[]
---@field worker { [1]: string, [2]: integer }[]

---@class (exact) ConfigGameAttrition
---@field buildSeconds integer
---@field enabled boolean
---@field losses ConfigGameAttritionLosses
---@field maxOpen integer
---@field maxWait integer
---@field respawnNeedsParts boolean
---@field targetBoost integer

---@class (exact) ConfigGameAutoPilot
---@field enableTravelDrive boolean
---@field minStandOff number
---@field travelDriveDelay integer
---@field arrivalRange? number

---@class (exact) ConfigGameCargo
---@field holdCapacity integer

---@class (exact) ConfigGameChaseCamera
---@field defaultRadius number
---@field maxRadius number
---@field minRadius number
---@field zoomSpeed number

---@class (exact) ConfigGameCloak
---@field detection number
---@field maxCharge integer
---@field minCharge integer
---@field rechargeRate number

---@class (exact) ConfigGameDebugLuaTimers
---@field logEvery integer
---@field top integer
---@field log? boolean

---@class (exact) ConfigGameDebug
---@field luaTimers ConfigGameDebugLuaTimers
---@field revealShips boolean
---@field traceNpcLoss boolean
---@field memoryReport? boolean

---@class (exact) ConfigGameDemandConstructionProjectsEntry
---@field bill { [1]: string, [2]: integer }[]
---@field name string
---@field room number

---@class (exact) ConfigGameDemandConstruction
---@field every integer[]
---@field keep number
---@field maxOpen integer
---@field maxRoom number
---@field maxWait integer
---@field projects ConfigGameDemandConstructionProjectsEntry[]

---@class (exact) ConfigGameDemandExoticOpsByArchetype
---@field garrison number
---@field hideout number
---@field outpost number
---@field refinery number
---@field shipyard number
---@field tradeHub integer

---@class (exact) ConfigGameDemandExoticOps
---@field basket { [1]: string, [2]: integer }[]
---@field byArchetype ConfigGameDemandExoticOpsByArchetype
---@field keep number
---@field overflowBoost integer
---@field surplusBoost number

---@class (exact) ConfigGameDemandPopulationByArchetype
---@field garrison integer
---@field hideout integer
---@field outpost integer
---@field refinery integer
---@field shipyard integer
---@field tradeHub integer

---@class (exact) ConfigGameDemandPopulation
---@field basket { [1]: string, [2]: number }[]
---@field byArchetype ConfigGameDemandPopulationByArchetype
---@field grow number
---@field min number
---@field room number
---@field shrink number

---@class (exact) ConfigGameDemandUpkeep
---@field basket { [1]: string, [2]: number }[]
---@field wear number
---@field wearMaxPrice integer

---@class (exact) ConfigGameDemand
---@field construction ConfigGameDemandConstruction
---@field enabled boolean
---@field exoticOps ConfigGameDemandExoticOps
---@field population ConfigGameDemandPopulation
---@field rateHours integer
---@field stockHours integer
---@field tick integer
---@field upkeep ConfigGameDemandUpkeep

---@class (exact) ConfigGameDocking
---@field owner string
---@field rangeFactor integer
---@field clearRadii number

---@class (exact) ConfigGameEconomyBounties
---@field pirate integer
---@field pirateBattleship integer
---@field pirateCruiser integer
---@field pirateDestroyer integer
---@field pirateDreadnought integer
---@field pirateMerchant integer
---@field pirateMiner integer
---@field pirateRaider integer
---@field pirateScout integer

---@class (exact) ConfigGameEconomy
---@field bounties ConfigGameEconomyBounties
---@field bountyIssuer string
---@field combatStreak CombatStreakConfig
---@field defaultBounty integer
---@field hullPerPlating integer
---@field hullRepairCost integer
---@field noPlatingMarkup integer
---@field startingCredits integer

---@class (exact) ConfigGameEquity
---@field capitalMax integer
---@field dividendEvery integer
---@field investLabour number
---@field maxDividendsPerHour integer
---@field premium number
---@field sellCut number
---@field takenFrom integer
---@field takenWeight number
---@field valueMult number
---@field yieldPerHour number

---@class (exact) ConfigGameFactionGearDropsTiersEntry
---@field chance number
---@field rank integer
---@field upTo number

---@class (exact) ConfigGameFactionGearDrops
---@field tiers ConfigGameFactionGearDropsTiersEntry[]
---@field topShare number

---@class (exact) ConfigGameFactionGearLines
---@field pirate string[]
---@field security string[]

---@class (exact) ConfigGameFactionGearMeritContract
---@field courier integer
---@field escort integer
---@field hit integer
---@field mining integer
---@field procure integer
---@field raid integer
---@field salvage integer
---@field smuggle integer
---@field survey integer

---@class (exact) ConfigGameFactionGearMerit
---@field bounty integer
---@field contract ConfigGameFactionGearMeritContract

---@class (exact) ConfigGameFactionGearTitles
---@field pirate string[]
---@field security string[]

---@class (exact) ConfigGameFactionGear
---@field drops ConfigGameFactionGearDrops
---@field lines ConfigGameFactionGearLines
---@field merit ConfigGameFactionGearMerit
---@field priceFactor integer
---@field ranks integer[]
---@field titles ConfigGameFactionGearTitles

---@class (exact) ConfigGameFactionsPirateHostileTo
---@field player boolean
---@field security boolean
---@field trader boolean

---@class (exact) ConfigGameFactionsPirate
---@field color number[]
---@field hostileTo ConfigGameFactionsPirateHostileTo
---@field name string

---@class (exact) ConfigGameFactionsPlayerHostileTo
---@field pirate boolean

---@class (exact) ConfigGameFactionsPlayer
---@field color number[]
---@field hostileTo ConfigGameFactionsPlayerHostileTo
---@field name string

---@class (exact) ConfigGameFactionsSecurityHostileTo
---@field pirate boolean

---@class (exact) ConfigGameFactionsSecurity
---@field color number[]
---@field hostileTo ConfigGameFactionsSecurityHostileTo
---@field name string

---@class (exact) ConfigGameFactionsTraderHostileTo
---@field pirate boolean

---@class (exact) ConfigGameFactionsTrader
---@field color number[]
---@field hostileTo ConfigGameFactionsTraderHostileTo
---@field name string

---@class (exact) ConfigGameFactionsVesperateHostileTo
---@field pirate boolean

---@class (exact) ConfigGameFactionsVesperate
---@field color number[]
---@field hostileTo ConfigGameFactionsVesperateHostileTo
---@field name string

---@class (exact) ConfigGameFactions
---@field pirate ConfigGameFactionsPirate
---@field player ConfigGameFactionsPlayer
---@field security ConfigGameFactionsSecurity
---@field trader ConfigGameFactionsTrader
---@field vesperate ConfigGameFactionsVesperate

---@class (exact) ConfigGameFactoryLicencePaybackRuns
---@field Factory integer
---@field Hullworks integer
---@field Powerplant integer

---@class (exact) ConfigGameFactoryLicencePaybackTiersEntry
---@field Factory number
---@field Hullworks number
---@field Powerplant integer
---@field minOutputValue integer

---@class (exact) ConfigGameFactoryLicence
---@field minMarginShare number
---@field minimum integer
---@field paybackRuns ConfigGameFactoryLicencePaybackRuns
---@field paybackTiers ConfigGameFactoryLicencePaybackTiersEntry[]

---@class (exact) ConfigGameFactorySalvage
---@field maxShare number
---@field minShare number

---@class (exact) ConfigGameFactory
---@field hangarCapacity number
---@field licence ConfigGameFactoryLicence
---@field offlineCatchUpMax integer
---@field playerBonusChance number
---@field playerSpeedBonus number
---@field rentBusy number
---@field rentMinFee integer
---@field rentQuiet number
---@field rentShare number
---@field rentStandingCut number
---@field rentableLines integer
---@field reprocessBaseYield number
---@field reprocessOutpostYield number
---@field reprocessTax number
---@field salvage ConfigGameFactorySalvage

---@class (exact) ConfigGameFame
---@field at integer[]
---@field huntedFrom integer

---@class (exact) ConfigGameFitting
---@field startingHull string
---@field startingModules string[]
---@field startingWeapons string[]

---@class (exact) ConfigGameForcesDrone
---@field item string
---@field label string
---@field role string

---@class (exact) ConfigGameForcesHarvester
---@field cycleSeconds integer
---@field description string
---@field hireCost integer
---@field label string
---@field maxJumps integer
---@field role string
---@field travelPerJump integer
---@field unitsPerCycle integer
---@field wagePerHour integer

---@class (exact) ConfigGameForcesLunar
---@field cycleSeconds integer
---@field description string
---@field hireCost integer
---@field hull string
---@field label string
---@field role string
---@field tool string
---@field unitsPerCycle integer
---@field wagePerHour integer

---@class (exact) ConfigGameForcesMercenary
---@field description string
---@field hireCost integer
---@field label string
---@field role string
---@field wagePerHour integer

---@class (exact) ConfigGameForcesMiner
---@field cycleSeconds integer
---@field description string
---@field hireCost integer
---@field label string
---@field role string
---@field unitsPerCycle integer
---@field wagePerHour integer

---@class (exact) ConfigGameForcesTrader
---@field cycleSeconds integer
---@field description string
---@field hireCost integer
---@field label string
---@field profitPerCycle integer
---@field role string
---@field supplyBudget integer
---@field wagePerHour integer

---@class (exact) ConfigGameForcesWorker
---@field description string
---@field hireCost integer
---@field label string
---@field role string
---@field wagePerHour integer

---@class (exact) ConfigGameForcesOwnShip
---@field byClass table<string, number>
---@field hireShare number
---@field maxOutput number
---@field minOutput number
---@field wageShare number

---@class (exact) ConfigGameForces
---@field ambush table<integer, number>
---@field drone ConfigGameForcesDrone
---@field guardRadius number
---@field harvester ConfigGameForcesHarvester
---@field lunar ConfigGameForcesLunar
---@field maxPerBase integer
---@field mend number
---@field mercenary ConfigGameForcesMercenary
---@field miner ConfigGameForcesMiner
---@field ownShip ConfigGameForcesOwnShip
---@field trader ConfigGameForcesTrader
---@field wageInterval integer
---@field worker ConfigGameForcesWorker

---@class (exact) ConfigGameFreeCamera
---@field fastMultiplier integer
---@field mouseSensitivity number
---@field moveSpeed integer

---@class (exact) ConfigGameFreight
---@field budget integer[]
---@field exportAbove integer
---@field exportChance number
---@field galaxyDepth number
---@field galaxyDepthByItem table<string, integer>
---@field galaxyHours integer
---@field homeOnly string[]
---@field importBelow number
---@field importTo number
---@field maxLineBudgetShare number
---@field maxLines integer
---@field minExportWorth integer
---@field neighboursOnly string[]

---@class (exact) ConfigGameGalaxyRulesetsEntry
---@field name string
---@field weight integer

---@class (exact) ConfigGameGalaxySystemCount
---@field max integer
---@field min integer

---@class (exact) ConfigGameGalaxy : GalaxyGenConfig
---@field maxLinkStretch number
---@field maxLinksPerSystem integer
---@field maxLinksSecondRoute integer
---@field minSeparation number
---@field nearestLinks integer
---@field placementTries integer
---@field rulesets ConfigGameGalaxyRulesetsEntry[]
---@field systemCount ConfigGameGalaxySystemCount

---@class (exact) ConfigGameGalaxyEconomy
---@field frameBudget number
---@field haulerCycle integer
---@field interval integer
---@field legSeconds integer
---@field maxCatchUp integer
---@field maxRunsPerStep integer
---@field maxRunsPerSystem integer
---@field provisionalStations integer

---@class (exact) ConfigGameGravityWellsCharge
---@field moon number
---@field planet number
---@field star number

---@class (exact) ConfigGameGravityWellsCue
---@field edgeGain number
---@field thrumDepth number
---@field thrumEvery number
---@field thrumGain number

---@class (exact) ConfigGameGravityWellsInterdiction
---@field minDepth number
---@field range number

---@class (exact) ConfigGameGravityWells
---@field charge ConfigGameGravityWellsCharge
---@field cue ConfigGameGravityWellsCue
---@field interdiction ConfigGameGravityWellsInterdiction
---@field masking number

---@class (exact) ConfigGameHideoutsContrabandDemand
---@field hostilityBias number
---@field max number
---@field min number

---@class (exact) ConfigGameHideoutsContrabandStock
---@field cap integer
---@field restockEvery integer

---@class (exact) ConfigGameHideoutsHit
---@field base integer
---@field escorts integer[]
---@field perEscort integer
---@field time integer

---@class (exact) ConfigGameHideoutsRaid
---@field base integer
---@field escorts integer[]
---@field perEscort integer
---@field time integer

---@class (exact) ConfigGameHideoutsSmuggleTime
---@field base integer
---@field perJump integer

---@class (exact) ConfigGameHideoutsSmuggle
---@field base integer
---@field collateral integer
---@field perJump integer
---@field rewardShare number
---@field time ConfigGameHideoutsSmuggleTime
---@field units integer[]

---@class (exact) ConfigGameHideouts
---@field analyseRange number
---@field bribeFactor integer
---@field chance number
---@field contrabandBuy integer
---@field contrabandDemand ConfigGameHideoutsContrabandDemand
---@field contrabandForSale string[]
---@field contrabandMinSpread number
---@field contrabandSell number
---@field contrabandStock ConfigGameHideoutsContrabandStock
---@field fenceRate number
---@field fittings string[]
---@field hit ConfigGameHideoutsHit
---@field merchantCooldown integer
---@field merchantPlunderCap integer
---@field merchantPlunderCooldown integer
---@field merchantPlunderScale integer
---@field minHostility integer
---@field navLogChance number
---@field navLogShare number
---@field raid ConfigGameHideoutsRaid
---@field revealRange number
---@field smuggle ConfigGameHideoutsSmuggle
---@field standing number
---@field tipPrice integer
---@field tipShare number
---@field vectorShare number
---@field weights table<ContractKind, number>

---@class (exact) ConfigGameInfamy
---@field blackFlag integer
---@field job integer
---@field names string[]
---@field per1kFenced integer
---@field perHeat integer
---@field perPoint integer
---@field terrorFrom integer

---@class (exact) ConfigGameInfluenceClaim
---@field base integer
---@field standingPerShare number
---@field tariffHours number

---@class (exact) ConfigGameInfluenceGains
---@field bountyPerTier number
---@field chart number
---@field contract number
---@field equityPer10 number
---@field hideout number
---@field intel number
---@field majority number
---@field outpost number
---@field plunder number
---@field relief number
---@field shortage number
---@field terror number
---@field terrorSecurity number
---@field tradePer10k number
---@field tradeWanted integer

---@class (exact) ConfigGameInfluenceResist
---@field clan number
---@field fringe integer
---@field min number
---@field perJump number

---@class (exact) ConfigGameInfluenceTariff
---@field max integer
---@field perTaken integer

---@class (exact) ConfigGameInfluence
---@field claim ConfigGameInfluenceClaim
---@field claimRounds integer
---@field decay number
---@field embargoBelow number
---@field gains ConfigGameInfluenceGains
---@field guildFromTrade number
---@field guildRegen number
---@field guildTarget number
---@field ledgerKeep number
---@field resist ConfigGameInfluenceResist
---@field spill number
---@field takenKeep number
---@field tariff ConfigGameInfluenceTariff

---@class (exact) ConfigGameJumpDrive
---@field cooldown integer
---@field draught string
---@field embers { item: string, rest: number, tear: number, strain: number }[]
---@field restless number
---@field spoolTime integer
---@field tearLasts number

---@class (exact) ConfigGameProctors
---@field distance number
---@field every number[]
---@field grace number
---@field payShare number
---@field ships integer[]
---@field standing number

---@class (exact) ConfigGameStrayRaids
---@field distance number
---@field every number[]
---@field fleeAt number
---@field guards integer[]
---@field ships string[]
---@field spool number
---@field stay number

---@class (exact) ConfigGameRiftEntities
---@field chance number[]
---@field husks number
---@field gaunts number
---@field surprise { every: number[], reach: number, retry: number, from: integer }
---@field delay number
---@field reach number
---@field stay number
---@field idle number
---@field well { weaken: number, burn: number }
---@field motes { count: integer[], perLevel: number, range: number, drain: number, bite: number, scatter: number, flee: number }
---@field husk { clumsy: number, learns: number, perLevel: number }
---@field gaunt { from: integer, range: number, bite: number, fold: { every: number, reach: number } }

---@class (exact) ConfigGameOutcasts
---@field reach number
---@field idle number
---@field eaters { from: integer, every: number[], units: integer, count: integer[], perLevel: number, distance: number, stay: number }
---@field barrowmen { from: integer, dead: integer, within: number, after: number, hurt: number, chance: number, again: number, count: integer[], distance: number, reach: number, stay: number }
---@field veilbreakers { from: integer, every: number[], guards: integer[], distance: number[], guard: number, stay: number }
---@field oathless { from: integer, every: number[], distance: number, stay: number, fleeAt: number, spool: number, standing: number }

---@class (exact) ConfigGameDroneHarvest
---@field range number
---@field reach number
---@field spread integer
---@field rock { load: integer, time: number }
---@field gas { load: integer, time: number }
---@field radiation { load: integer, time: number }
---@field rift { load: integer, time: number }
---@field wreck { load: integer, time: number }

---@class (exact) ConfigGameDrones
---@field rebuild number
---@field control { S: integer, M: integer, L: integer, C: integer }
---@field grotesque { range: number }
---@field choir { count: integer, range: number, every: number, chance: number, missiles: number, radius: number }
---@field repairDrone { count: integer, range: number, reach: number, hull: number, shield: number }
---@field harvest ConfigGameDroneHarvest
---@field lantern { count: integer, reach: number, watch: number }
---@field pallbearer { count: integer, hold: number, handling: number, reach: number, runs: integer }
---@field familiar { range: number, rethink: number, whim: number, fromRift: number }
---@field carrion { count: integer, range: number, reach: number, feed: number, repair: number, fightFor: number, circle: number, bite: number, repairLiving: number }

---@class (exact) ConfigGameEncounters
---@field ironWatch { from: integer, chance: number, distance: number[], guns: integer, ring: number, ships: integer, round: number, near: number, patience: integer, chase: number }
---@field drownedFleet { from: integer, every: number[], retry: number, distance: number[], ships: integer, perLevel: number, reach: number, breaks: number, close: number, mend: number, mended: number, stay: number, idle: number }
---@field drifter { from: integer, every: number[], retry: number, distance: number[], stay: number, reach: number, drain: number, holds: integer, throw: number, line: number, drag: number, spares: number }
---@field unmaker { from: integer, every: number[], retry: number, distance: number[], stay: number, reach: number, builds: number, clears: number, shields: number, power: number, hull: number, bites: number }
---@field attendant { from: integer, every: number[], retry: number, rift: string, near: number, stands: number, reach: number, closes: integer, falters: number, strikes: number, strike: number }

---@class (exact) ConfigGameGarrisons
---@field borders integer
---@field culverins number
---@field distance number
---@field guns { heavy: string, siege: string, quick: string }
---@field charge number
---@field alarm number
---@field every number
---@field ships integer
---@field perHull number
---@field most integer
---@field standoff number
---@field calm number
---@field clear number
---@field home number
---@field rebuild { warship: number, escort: number, capital: number }
---@field capitals { from: number, each: number, most: integer, every: number }
---@field worldbreaker ConfigGameWorldbreaker

---@class (exact) ConfigGameWorldbreaker
---@field charge number
---@field seconds number
---@field reload number
---@field range number
---@field tilt number
---@field turns number
---@field gathers number
---@field begins number
---@field inLine number
---@field sweeps number
---@field width number
---@field damage number
---@field kindles number
---@field fuel { item: string, units: integer, keeps: integer }

---@class (exact) ConfigGameStationSieges
---@field hull table<string, number> by archetype
---@field shield number
---@field shields table<string, number> by archetype, where it isn't `shield`
---@field recharge number
---@field armor number
---@field floor number
---@field weapons { worldscar: number, kingsbane: number, anathema: number, riftmaw: number }
---@field anchored number
---@field warnEvery number
---@field mends { after: number, over: number }
---@field closed number
---@field standing { attack: number, destroy: number, friends: number, hideout: number, saved: number }
---@field salvage number
---@field wreck { kinds: integer, share: number, most: integer }
---@field besiegers { every: number[], warning: number, stay: number, ships: integer, perLevel: number, heavies: integer, distance: number, standoff: number, damage: number, pay: integer, fortress: { ships: integer, heavies: integer, capitals: integer, ward: number } }

---@class (exact) ConfigGameRiftHunters
---@field meets number
---@field caller { next: number[], retry: number, from: integer, distance: number[], every: number, patience: number, strike: number, hesitates: number, shieldLeft: number, exposed: number }
---@field follower { chance: number, behind: number, catchUp: number, patience: number, strongest: number }

---@class (exact) ConfigGameNavigators
---@field grades NavigatorGrade[]
---@field insuredWait number
---@field noticedBy { dock: number, scan: number, tear: number }
---@field noticedStanding number
---@field heresyStanding number
---@field strayChance number
---@field strays StrayGrade[]
---@field strayStay number
---@field passage number
---@field tollCut number

---@class (exact) ConfigGameJumpGatesPointsOfInterest
---@field max integer
---@field min integer

---@class (exact) ConfigGameJumpGates : JumpGateGenConfig
---@field activationRange number
---@field arrivalDistance number
---@field arrivalGrace integer
---@field beltDistance number
---@field departFade number
---@field entrySpeed number
---@field fadeTime integer
---@field graceSpeed number
---@field heightJitter number
---@field planetDistance number
---@field pointsOfInterest ConfigGameJumpGatesPointsOfInterest
---@field postWarpDelay integer
---@field radius number
---@field spoolTime number
---@field starDistance number

---@class (exact) ConfigGameLogisticsBrokerage
---@field galaxyDepthScale number
---@field globalCreditsPerHour integer
---@field perSystemCreditsPerHour integer
---@field transitSeconds integer
---@field transitSpread number

---@class (exact) ConfigGameLogisticsBuffer
---@field floor integer
---@field hours integer
---@field minRate number
---@field window integer

---@class (exact) ConfigGameLogisticsCourier
---@field maxJumps integer
---@field perJump number
---@field secondsPerJump integer

---@class (exact) ConfigGameLogisticsCrewChief
---@field hire integer
---@field wagePerHour integer

---@class (exact) ConfigGameLogisticsForeman
---@field hire integer
---@field lines integer
---@field wagePerHour integer

---@class (exact) ConfigGameLogisticsQuartermaster
---@field crewGrace integer
---@field denyFor integer
---@field grace integer
---@field hire integer
---@field maxThreshold integer
---@field threshold integer
---@field thresholdStep integer
---@field wagePerHour integer

---@class (exact) ConfigGameLogisticsRoles
---@field bonus number
---@field change integer

---@class (exact) ConfigGameLogisticsSecurity
---@field escortCover number
---@field escortLoss number
---@field hire integer
---@field wagePerHour integer

---@class (exact) ConfigGameLogisticsSkill
---@field courierDiscount number
---@field crewYield number
---@field escortCover number
---@field foremanSpeed number
---@field names string[]
---@field ranks integer[]

---@class (exact) ConfigGameLogisticsSurplus
---@field keepFactor integer
---@field keepMin integer
---@field minPriceShare number

---@class (exact) ConfigGameLogistics
---@field brokerage ConfigGameLogisticsBrokerage
---@field buffer ConfigGameLogisticsBuffer
---@field courier ConfigGameLogisticsCourier
---@field crewChief ConfigGameLogisticsCrewChief
---@field depth integer
---@field foreman ConfigGameLogisticsForeman
---@field maxRuns integer
---@field minProfitRatio integer
---@field planEvery integer
---@field quartermaster ConfigGameLogisticsQuartermaster
---@field roles ConfigGameLogisticsRoles
---@field security ConfigGameLogisticsSecurity
---@field skill ConfigGameLogisticsSkill
---@field surplus ConfigGameLogisticsSurplus

---@class (exact) ConfigGameLoot
---@field collectRange number
---@field color number[]
---@field fullWarningInterval integer
---@field lifetime integer
---@field lightIntensity integer
---@field lightRadius number
---@field pullSpeed number
---@field scale number
---@field tractorRange number

---@class (exact) ConfigGameManifestsRolesBlockadeRunner
---@field groups string[]
---@field kinds integer[]
---@field value integer[]

---@class (exact) ConfigGameManifestsRolesPirateMerchant
---@field pirateParts boolean
---@field value integer[]

---@class (exact) ConfigGameManifestsRoles
---@field blockadeRunner ConfigGameManifestsRolesBlockadeRunner
---@field pirateMerchant ConfigGameManifestsRolesPirateMerchant

---@class (exact) ConfigGameManifests
---@field roles ConfigGameManifestsRoles
---@field survival number[]

---@class (exact) ConfigGameMarket
---@field brokerFee number
---@field bulkLiquidationFactor number
---@field bulkLiquidationMaxPrice integer
---@field depth integer
---@field exoticBidDecayPower number
---@field exoticBidFloorMult number
---@field orderLifetime integer
---@field orderShare number
---@field overflowCeilingMult integer
---@field refreshInterval integer
---@field remoteJumps integer
---@field reserveShare number
---@field salesTax number
---@field scrapFactor number
---@field scrapMaxPrice integer
---@field stationMargin number

---@class (exact) ConfigGameMiningRarity
---@field common integer
---@field exotic number
---@field rare number
---@field uncommon number

--- How often something happens in the sky: `chance` of one in `every` seconds.
---@class (exact) SkySlots
---@field every integer
---@field chance number

---@class (exact) ConfigGameSkyComet : SkySlots
---@field crosses number
---@field lasts integer

---@class (exact) ConfigGameSkyPulsar
---@field count integer[]
---@field turn number[]

---@class (exact) ConfigGameSky
---@field birth SkySlots
---@field comet ConfigGameSkyComet
---@field flash SkySlots
---@field meteor SkySlots
---@field news table<string, integer>
---@field pulsar ConfigGameSkyPulsar
---@field recordAngle integer
---@field supernova SkySlots
---@field worth table<string, integer>
---@field xp integer

---@class (exact) ConfigGameClaims
---@field alarmSeconds integer[]
---@field calmSeconds integer
---@field hiddenRate number
---@field minPrice integer
---@field offerRange number
---@field offerSeconds integer
---@field patrolEvery integer
---@field patrolFrom number
---@field patrolShips integer
---@field permitSeconds integer
---@field permitUnits integer
---@field seenRange number
---@field seenRate integer
---@field standingShare number
---@field warnAt number
---@field warnSeconds integer

---@class (exact) ConfigGameTurning
---@field every integer
---@field headStart number
---@field reach integer
---@field rockSpan number
---@field rocks number
---@field settleSeconds integer
---@field siteShare number
---@field standoff integer
---@field turnSeconds integer

---@class (exact) ConfigGameMining
---@field playerRange number
---@field playerScanInterval number
---@field rarity ConfigGameMiningRarity
---@field regrowPerSecond number
---@field rockRadiusScale number
---@field rocksPerBelt integer
---@field sellTime integer
---@field surplusAt number
---@field surveyMarkerRange number
---@field timePerUnit integer
---@field unitsPerScale number

---@class (exact) ConfigGameMoonsOps
---@field beamRange number
---@field fill integer
---@field minRealmSystems integer
---@field role string
---@field standoff number
---@field unitsPerHour integer

---@class (exact) ConfigGameMoons
---@field anchorSpeed number
---@field deploySeconds integer
---@field lanceRange number
---@field minerals string[]
---@field ops ConfigGameMoonsOps
---@field regrowPerSecond number
---@field releaseSeconds integer
---@field showWithin number
---@field units integer

---@class (exact) ConfigGameOrbitCamera
---@field distance number
---@field maxDistance number
---@field minDistance number
---@field smoothing number
---@field zoomRatio number
---@field zoomSpeed number

---@class (exact) ConfigGameOutpostsDefense
---@field maxHealth integer
---@field maxShield integer
---@field offset number
---@field rebuildCost integer
---@field scale number
---@field shieldRegen integer
---@field sizeClass string

---@class (exact) ConfigGameOutpostsDockingBonusMaxPerOutpostHour
---@field hideout integer
---@field manufacturing integer
---@field refinery integer
---@field trading integer

---@class (exact) ConfigGameOutpostsDockingBonus
---@field diminishingDecay number
---@field exportRebateRate number
---@field globalHourlyCap integer
---@field interval integer
---@field maxPerOutpostHour ConfigGameOutpostsDockingBonusMaxPerOutpostHour
---@field rollingWindowSec integer
---@field tradeRate number

---@class (exact) ConfigGameOutpostsKindsHideout
---@field classes string[]
---@field description string
---@field isHideout boolean
---@field kit string
---@field lines integer
---@field name string

---@class (exact) ConfigGameOutpostsKindsManufacturing
---@field classes string[]
---@field description string
---@field kit string
---@field lines integer
---@field name string

---@class (exact) ConfigGameOutpostsKindsRefinery
---@field classes string[]
---@field description string
---@field kit string
---@field lines integer
---@field name string

---@class (exact) ConfigGameOutpostsKindsTrading
---@field classes table<string, number>
---@field description string
---@field kit string
---@field lines integer
---@field name string

---@class (exact) ConfigGameOutpostsKinds
---@field hideout ConfigGameOutpostsKindsHideout
---@field manufacturing ConfigGameOutpostsKindsManufacturing
---@field refinery ConfigGameOutpostsKindsRefinery
---@field trading ConfigGameOutpostsKindsTrading

---@class (exact) ConfigGameOutpostsOffscreen
---@field minerUnitsPerHour integer
---@field traderVisitsPerHour integer

---@class (exact) ConfigGameOutpostsUpkeepPerHour
---@field hideout integer
---@field manufacturing integer
---@field refinery integer
---@field trading integer

---@class (exact) ConfigGameOutpostsWholesale
---@field galaxyDepthScale number
---@field globalCreditsPerHour integer
---@field maxLocalBidShare number
---@field perSystemCreditsPerHour integer
---@field priceFactor number
---@field settlementSeconds integer

---@class (exact) ConfigGameOutposts
---@field beltSlots integer
---@field defense ConfigGameOutpostsDefense
---@field deployRange number
---@field dockingBonus ConfigGameOutpostsDockingBonus
---@field kinds ConfigGameOutpostsKinds
---@field minSpacing number
---@field minerMinPrice number
---@field offscreen ConfigGameOutpostsOffscreen
---@field orbitSlots integer
---@field order string[]
---@field scale number
---@field traderBudget integer
---@field traderMaxMarkup number
---@field upkeepPerHour ConfigGameOutpostsUpkeepPerHour
---@field wholesale ConfigGameOutpostsWholesale

---@class (exact) ConfigGameOverview
---@field asteroidRange number
---@field maxAsteroids integer
---@field maxRows integer
---@field refreshInterval number
---@field surveyMaxBonus integer
---@field surveyRangeBonus number

---@class (exact) ConfigGamePiracyRoles
---@field blockadeRunner boolean
---@field miner boolean
---@field pirateMerchant boolean
---@field pirateMiner boolean
---@field trader boolean
---@field worker boolean

---@class (exact) ConfigGamePiracy
---@field armedWeight number
---@field complyAt integer
---@field fightBelow number
---@field gunWeight number
---@field hailRange number
---@field leave string[]
---@field roles ConfigGamePiracyRoles
---@field rolls integer
---@field share number

---@class (exact) ConfigGamePlanets
---@field lanceRange number
---@field minerals string[]
---@field regrowPerSecond number
---@field units integer

---@class (exact) ConfigGamePlayerGunship
---@field enabled boolean
---@field maxHealth integer
---@field maxShield integer
---@field scale number
---@field shieldRegen integer
---@field turnScale string

---@class (exact) ConfigGamePolitiesClans
---@field max integer
---@field min integer
---@field perSystems integer

---@class (exact) ConfigGamePolitiesControl
---@field borderPenalty number
---@field capital integer
---@field clan number[]
---@field jitter number

---@class (exact) ConfigGamePolitiesDiplomacy
---@field allianceSupportMult number
---@field coolPact number
---@field deescalateRealm number
---@field escalateClan number
---@field escalateOpposite number
---@field escalateRealm number
---@field exhaustionBorder number
---@field exhaustionBorderCap number
---@field exhaustionDecayPeace number
---@field exhaustionDecayWar number
---@field exhaustionStrikeAttacker number
---@field exhaustionStrikeDefender number
---@field exhaustionTransferLoser number
---@field exhaustionTransferWinner number
---@field guildDefenseScale number
---@field guildRegenScale number
---@field truceChance number
---@field truceRelief number
---@field truceRounds integer[]
---@field truceThreshold number

---@class (exact) ConfigGamePolitiesLevels
---@field guardedFrom number
---@field interdictedFrom number
---@field lawlessFrom number
---@field margin number
---@field secureFrom number

---@class (exact) ConfigGamePolitiesPurges
---@field chance number
---@field focus number
---@field hit number[]

---@class (exact) ConfigGamePolitiesRaids
---@field chance number
---@field focus number
---@field hit number[]

---@class (exact) ConfigGamePolitiesRealmTarget
---@field min number
---@field perJump number

---@class (exact) ConfigGamePolitiesRealms
---@field max integer
---@field min integer
---@field perSystems integer

---@class (exact) ConfigGamePolities
---@field capitalFloor number
---@field clanTarget number
---@field clans ConfigGamePolitiesClans
---@field control ConfigGamePolitiesControl
---@field diplomacy ConfigGamePolitiesDiplomacy
---@field flipMargin number
---@field flipRounds integer
---@field flipTo number
---@field grace integer
---@field guildCut number
---@field hideoutShift number
---@field killShift number
---@field lawfulShare number
---@field levels ConfigGamePolitiesLevels
---@field minClanSystems integer
---@field noise number
---@field patrol number
---@field purges ConfigGamePolitiesPurges
---@field raid number
---@field raids ConfigGamePolitiesRaids
---@field realmTarget ConfigGamePolitiesRealmTarget
---@field realms ConfigGamePolitiesRealms
---@field regen number
---@field securityKillShift number
---@field support number
---@field tick integer

---@class (exact) ConfigGamePriceHistory
---@field interval integer
---@field samples integer

---@class (exact) ConfigGameProductionArchetype
---@field budgetMult number
---@field crew integer
---@field factories? integer
---@field flexBays integer
---@field hullworks? integer
---@field linesMax integer
---@field linesMin integer
---@field refineries? integer
---@field rentableLines integer

---@class (exact) ConfigGameProduction
---@field archetypes table<string, ConfigGameProductionArchetype>
---@field flexRetoolCooldown integer
---@field hullworksChance number
---@field linesMax integer
---@field linesMin integer
---@field localRefineryChance number
---@field maxLineInputValue integer
---@field minProfitRatio number
---@field noStationLines string[]
---@field refineryChance number
---@field shiftSeconds integer
---@field solarChance number
---@field stationCrew integer
---@field stockCeiling number
---@field timeScale integer
---@field urgentStockRatio number
---@field workersPerLine integer

---@class (exact) ConfigGameProgressionCopies
---@field fee integer
---@field speed number

---@class (exact) ConfigGameProgressionCopyDrops
---@field chance number
---@field minOutputValue integer
---@field runs integer[]

---@class (exact) ConfigGameProgressionMasteryTiersEntry
---@field bonusChance number
---@field fee number
---@field maxRuns integer
---@field minRuns integer
---@field runs integer
---@field speed number
---@field tier string

---@class (exact) ConfigGameProgressionMastery
---@field exponent number
---@field refSeconds integer
---@field tiers ConfigGameProgressionMasteryTiersEntry[]

---@class (exact) ConfigGameProgressionStarterSchematics
---@field classes string[]
---@field include string[]
---@field maxOutputValue integer

---@class (exact) ConfigGameProgression
---@field copies ConfigGameProgressionCopies
---@field copyDrops ConfigGameProgressionCopyDrops
---@field mastery ConfigGameProgressionMastery
---@field starterSchematics ConfigGameProgressionStarterSchematics

---@class (exact) ConfigGameRelief
---@field blockadeRise number
---@field blockadeRounds integer
---@field convoyJumpTime integer
---@field convoyLoss number[]
---@field convoyMult number
---@field convoyPerJump integer
---@field convoyRefund number
---@field convoyTime integer
---@field convoyWeight number
---@field deadline integer[]
---@field fillTo number
---@field gratefulContracts number
---@field gratitude integer
---@field kills integer[]
---@field maxAppeals integer
---@field mercPerKill number
---@field payMult number
---@field rebuildOrders integer
---@field scan integer
---@field shortageBelow number
---@field standing number
---@field units integer[]

---@class (exact) ConfigGameRenown
---@field deputyDiscount number
---@field deputyFrom integer
---@field job integer
---@field names string[]
---@field payoutPerRank number
---@field perKill integer
---@field perPoint integer
---@field perTier integer

---@class (exact) ConfigGameGatefire
---@field burnPerHour number
---@field emberTraffic number
---@field contract { premium: number[], units: integer }
---@field convoyLoss number[]
---@field fillPerHour number
---@field raids { every: number[], drainTo: number, darkChance: number, darkFor: number[], relight: { units: integer, pay: number } }
---@field war table<string, number>
---@field guttering number
---@field gutteringToll number
---@field perPassage table<string, number>
---@field queue number
---@field tank number
---@field toll table<string, number>
---@field tick number

---@class (exact) ConfigGameRemnant
---@field keepShare number
---@field leaveAt number
---@field minLoad integer
---@field minUnits integer
---@field regrowPerHour number
---@field timePerUnit number

---@class (exact) ConfigGameReputationDrift
---@field calm integer
---@field perMinute number

---@class (exact) ConfigGameReputationInitial
---@field pirate number
---@field security number
---@field trader number
---@field vesperate number

---@class (exact) ConfigGameReputationReparations
---@field margin number
---@field perPoint integer

---@class (exact) ConfigGameReputation
---@field damagePenalty number
---@field drift ConfigGameReputationDrift
---@field enemyKillBonus number
---@field hostilityWarningHits integer
---@field initial ConfigGameReputationInitial
---@field killPenalty number
---@field reparations ConfigGameReputationReparations

---@class (exact) ConfigGameSensorsApproach
---@field arrival number
---@field reaim number

---@class (exact) ConfigGameSensorsLeads
---@field base integer
---@field drift integer
---@field initialAge integer
---@field interval integer
---@field loudAbove number
---@field max integer
---@field patrolRange number
---@field stationRange number

---@class (exact) ConfigGameSensorsPulseQuiet
---@field loudness number
---@field time integer

---@class (exact) ConfigGameSensorsPulse
---@field attackRange number
---@field best number
---@field cooldown integer
---@field fixWindow integer
---@field goodAngle integer
---@field heardRange number
---@field quiet ConfigGameSensorsPulseQuiet
---@field single number

---@class (exact) ConfigGameSensorsScanAnalyseTime
---@field anomaly integer
---@field salvage integer
---@field ship integer
---@field station integer
---@field zone integer

---@class (exact) ConfigGameSensorsScanIdentifyTime
---@field anomaly integer
---@field salvage integer
---@field ship integer
---@field station integer
---@field zone integer

---@class (exact) ConfigGameSensorsScan
---@field analyseReach number
---@field analyseTime ConfigGameSensorsScanAnalyseTime
---@field identifyTime ConfigGameSensorsScanIdentifyTime
---@field locateRate number
---@field locatedFloor integer
---@field locatedShare number
---@field maxStrength integer
---@field minStrength number
---@field noticeAfter number
---@field passiveShare number
---@field reach integer

---@class (exact) ConfigGameSensorsTrails
---@field detectRange number
---@field drop integer
---@field life integer
---@field noticeRange number
---@field renotify integer

---@class (exact) ConfigGameSensors
---@field approach ConfigGameSensorsApproach
---@field detectRange number
---@field evaluateEvery number
---@field leads ConfigGameSensorsLeads
---@field lockRange number
---@field markers integer
---@field maxNoise integer
---@field noiseShare number
---@field pulse ConfigGameSensorsPulse
---@field range number
---@field refresh integer
---@field scan ConfigGameSensorsScan
---@field strength { [1]: number, [2]: string }[]
---@field trails ConfigGameSensorsTrails

---@class (exact) ConfigGameShipFlight
---@field angularDrag number
---@field bumpPushOff number
---@field bumpSpin number
---@field chaseSteering string
---@field invertPitch boolean
---@field invertYaw boolean
---@field linearDrag number
---@field maxSpeedGame number
---@field maxTurnAccel number
---@field maxTurnRate number
---@field restitution number
---@field rollRateShare number
---@field steeringDecay number
---@field stickCurve number
---@field stickDeadZone number
---@field stickRadius number
---@field thrustForward number
---@field thrustRight number
---@field thrustUp number
---@field turnRateGain number

---@class (exact) ConfigGameShipHulls
---@field drag integer[]
---@field mass integer[]
---@field radius number[]
---@field scale number[]

---@class (exact) ConfigGameSmuggling
---@field contrabandGroup string
---@field hotTime integer
---@field playerCooldown integer
---@field scanCooldown integer
---@field scanRange number
---@field scanTime integer

---@class (exact) ConfigGameStarHazard
---@field hullBurn number
---@field inner integer
---@field outer integer
---@field shieldDrain number

---@class (exact) ConfigGameTargeting
---@field base integer
---@field cap integer
---@field min integer
---@field perMount integer

---@class (exact) ConfigGameTradeHostility
---@field finishedMult table<integer, number>
---@field hideoutBuyMult number
---@field hideoutRawMult number
---@field importScale table<integer, number>
---@field rawMult table<integer, number>

---@class (exact) ConfigGameTrade
---@field buyCeiling integer
---@field buyCeilingByGroup table<string, integer>
---@field defaultPrice integer
---@field hostility ConfigGameTradeHostility
---@field maxScarcity number
---@field minScarcity number
---@field minTargetUnits integer
---@field moonMineralTargetValue integer
---@field priceSoftness integer
---@field spread number
---@field startStockMax number
---@field startStockMin number
---@field targetValue integer
---@field targetValueByGroup table<string, integer>

---@class (exact) ConfigGameTravelDriveDropOut
---@field margin number
---@field reaction number

---@class (exact) ConfigGameTravelDriveMaxSpeedByZone
---@field moon number
---@field openSpace number
---@field planet number
---@field star number

---@class (exact) ConfigGameTravelDrive
---@field asteroidClearance number
---@field asteroidArrival number
---@field asteroidKeepRadius number
---@field chargeRequired integer
---@field dropOut ConfigGameTravelDriveDropOut
---@field fieldStandoff number
---@field fieldRockClearance number
---@field maxSpeedByZone ConfigGameTravelDriveMaxSpeedByZone
---@field rampDownSpeed number
---@field rampUpSpeed number
---@field speedMultiplier integer

---@class (exact) ConfigGameHunts
---@field findTime number
---@field sweepEvery number
---@field firstSweep number
---@field giveUp number
---@field size table<string, number>
---@field activity { cloaked: number, still: number, firing: number, scanning: number, warp: number }
---@field stillSpeed number
---@field stillTime number
---@field stillLoss number
---@field hiddenLoss number
---@field arrive number
---@field scouts { far: number, near: number, sees: number[], again: number, patience: integer, standDown: number, fleetLoud: number, health: number, shield: number }

---@class (exact) ConfigGameWantedCrimes
---@field contraband integer
---@field demand integer
---@field hit integer
---@field kill integer
---@field killSecurity integer
---@field poaching integer
---@field stolen integer

---@class (exact) ConfigGameWantedLawful
---@field security boolean
---@field trader boolean

---@class (exact) ConfigGameWanted
---@field awayDecay number
---@field crimes ConfigGameWantedCrimes
---@field decay number
---@field finePerHeat integer
---@field hunterInterval integer[]
---@field huntersAt integer
---@field lawful ConfigGameWantedLawful
---@field maxHeat integer
---@field pirateStanding number
---@field refuseAt integer
---@field stars integer[]

---@class (exact) MarketTidesConfig
---@field kinds integer
---@field plentiful number
---@field short number
---@field kindSwing number
---@field itemSwing number
---@field period number
---@field trendAhead number
---@field trendAt number
---@field saleCut number
---@field saleHalfLife number

---@class (exact) ConfigGame
---@field academy ConfigGameAcademy
---@field actionBar ConfigGameActionBar
---@field anomalies ConfigGameAnomalies
---@field asteroidFields AsteroidFieldSpec
---@field attrition ConfigGameAttrition
---@field autoPilot ConfigGameAutoPilot
---@field autoTarget boolean
---@field bounties BountyBoardConfig
---@field cargo ConfigGameCargo
---@field chaseCamera ConfigGameChaseCamera
---@field cloak ConfigGameCloak
---@field contracts ContractBoardConfig
---@field debug ConfigGameDebug
---@field demand ConfigGameDemand
---@field dispoFriendlyThreshold number
---@field dispoHostileThreshold number
---@field dispoMax integer
---@field dispoMin integer
---@field dispoName string[]
---@field dispoNeutral integer
---@field docking ConfigGameDocking
---@field economy ConfigGameEconomy
---@field enemies integer
---@field equity ConfigGameEquity
---@field factionGear ConfigGameFactionGear
---@field factions ConfigGameFactions
---@field factory ConfigGameFactory
---@field fame ConfigGameFame
---@field fitting ConfigGameFitting
---@field forces ConfigGameForces
---@field freeCamera ConfigGameFreeCamera
---@field freight ConfigGameFreight
---@field galaxy ConfigGameGalaxy
---@field galaxyEconomy ConfigGameGalaxyEconomy
---@field gravityWells ConfigGameGravityWells
---@field hideouts ConfigGameHideouts
---@field hostility NpcHostilityConfig
---@field infamy ConfigGameInfamy
---@field influence ConfigGameInfluence
---@field jumpDrive ConfigGameJumpDrive
---@field jumpGates ConfigGameJumpGates
---@field logistics ConfigGameLogistics
---@field loot ConfigGameLoot
---@field manifests ConfigGameManifests
---@field market ConfigGameMarket
---@field marketEvents MarketEventsConfig
---@field marketTides MarketTidesConfig
---@field claims ConfigGameClaims
---@field sky ConfigGameSky
---@field mining ConfigGameMining
---@field moonTexRes integer
---@field navigators ConfigGameNavigators
---@field proctors ConfigGameProctors
---@field strayRaids ConfigGameStrayRaids
---@field riftEntities ConfigGameRiftEntities
---@field lostDrones { reach: number, turns: number, nearRift: number, rift: number, wakes: number, strike: number, pickUp: number }
---@field riftHunters ConfigGameRiftHunters
---@field outcasts ConfigGameOutcasts
---@field drones ConfigGameDrones
---@field encounters ConfigGameEncounters
---@field stationSceneSize integer
---@field stationSieges ConfigGameStationSieges
---@field garrisons ConfigGameGarrisons
---@field moons ConfigGameMoons
---@field npc NpcConfig
---@field orbitCamera ConfigGameOrbitCamera
---@field outposts ConfigGameOutposts
---@field overview ConfigGameOverview
---@field piracy ConfigGamePiracy
---@field pirateLord PirateLordConfig
---@field planetAirSteps integer
---@field planetMotion boolean
---@field planetTexRes integer
---@field planets ConfigGamePlanets
---@field playerArmy PlayerArmyConfig
---@field playerGunship ConfigGamePlayerGunship
---@field polities ConfigGamePolities
---@field priceHistory ConfigGamePriceHistory
---@field production ConfigGameProduction
---@field progression ConfigGameProgression
---@field relief ConfigGameRelief
---@field renown ConfigGameRenown
---@field gatefire ConfigGameGatefire
---@field remnant ConfigGameRemnant
---@field reputation ConfigGameReputation
---@field sensors ConfigGameSensors
---@field shipFlight ConfigGameShipFlight
---@field shipHulls ConfigGameShipHulls
---@field smuggling ConfigGameSmuggling
---@field sovereignGear SovereignGearConfig
---@field starHazard ConfigGameStarHazard
---@field targeting ConfigGameTargeting
---@field trade ConfigGameTrade
---@field travelDrive ConfigGameTravelDrive
---@field hunts ConfigGameHunts
---@field turning ConfigGameTurning
---@field wanted ConfigGameWanted
---@field weaponGroup integer

---@class (exact) ConfigGenCompArmorStats
---@field healthCurr integer
---@field healthMax integer
---@field name string

---@class (exact) ConfigGenCompBayBeamStats
---@field autoTarget boolean
---@field charge integer
---@field colorB integer
---@field colorG number
---@field colorR number
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompBayCannonStats
---@field autoTarget boolean
---@field charge integer
---@field colorB integer
---@field colorG number
---@field colorR number
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompBayProjStats
---@field damage integer
---@field damageType integer
---@field guidanceType integer
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field range number
---@field speed integer
---@field type integer
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompBayPulseStats
---@field autoTarget boolean
---@field charge integer
---@field colorBodyB number
---@field colorBodyG number
---@field colorBodyR number
---@field colorLightB number
---@field colorLightG number
---@field colorLightR integer
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field speed integer
---@field spread number
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompBayRailStats
---@field autoTarget boolean
---@field colorB integer
---@field colorG integer
---@field colorR integer
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field weaponRPM integer
---@field weaponRPMDeviation integer

---@class (exact) ConfigGenCompCapacitorStats
---@field chargeCurr integer
---@field chargeMax integer
---@field chargeRate integer
---@field healthCurr integer
---@field healthMax integer
---@field name string

---@class (exact) ConfigGenCompCloakStats
---@field draw number
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field rating integer

---@class (exact) ConfigGenCompCommunicatorStats
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field rating integer

---@class (exact) ConfigGenCompComputerStats
---@field healthCurr integer
---@field healthMax integer
---@field lockCount integer
---@field lockStrength integer
---@field mappingSpeed integer
---@field name string
---@field rating integer

---@class (exact) ConfigGenCompHullStats
---@field healthCurr integer
---@field healthMax integer
---@field name string

---@class (exact) ConfigGenCompInventoryStats
---@field capacity integer
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field stateroom boolean

---@class (exact) ConfigGenCompSensorStats
---@field healthCurr integer
---@field healthMax integer
---@field lockBreaking integer
---@field mappingRange number
---@field name string
---@field rating integer
---@field scanDetail integer
---@field scanSpeed integer

---@class (exact) ConfigGenCompShieldStats
---@field colorB integer
---@field colorG number
---@field colorR number
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field resistances integer[]
---@field reviveRate integer
---@field strengthCurr integer
---@field strengthMax integer

---@class (exact) ConfigGenCompThrusterStats
---@field healthCurr integer
---@field healthMax integer
---@field maneuverMax integer
---@field name string
---@field speedMax integer

---@class (exact) ConfigGenCompTurretBeamStats
---@field autoTarget boolean
---@field charge integer
---@field colorB integer
---@field colorG number
---@field colorR number
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompTurretProjStats
---@field damage integer
---@field damageType integer
---@field guidanceType integer
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field range number
---@field speed integer
---@field type integer
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompTurretPulseStats
---@field autoTarget boolean
---@field charge integer
---@field colorBodyB integer
---@field colorBodyG number
---@field colorBodyR number
---@field colorLightB integer
---@field colorLightG number
---@field colorLightR number
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field name string
---@field range number
---@field size integer
---@field speed integer
---@field spread number
---@field weaponRPM integer
---@field weaponRPMDeviation number

---@class (exact) ConfigGenCompTurretRailStats
---@field autoTarget boolean
---@field colorB integer
---@field colorG integer
---@field colorR integer
---@field cooldown integer
---@field damage integer
---@field damageType integer
---@field healthCurr integer
---@field healthMax integer
---@field heat integer
---@field name string
---@field range number
---@field size integer
---@field weaponRPM integer
---@field weaponRPMDeviation integer

---@class (exact) ConfigGen
---@field compArmorStats ConfigGenCompArmorStats
---@field compBayBeamStats ConfigGenCompBayBeamStats
---@field compBayCannonStats ConfigGenCompBayCannonStats
---@field compBayProjStats ConfigGenCompBayProjStats
---@field compBayPulseStats ConfigGenCompBayPulseStats
---@field compBayRailStats ConfigGenCompBayRailStats
---@field compCapacitorStats ConfigGenCompCapacitorStats
---@field compCloakStats ConfigGenCompCloakStats
---@field compCommunicatorStats ConfigGenCompCommunicatorStats
---@field compComputerStats ConfigGenCompComputerStats
---@field compHullStats ConfigGenCompHullStats
---@field compInventoryStats ConfigGenCompInventoryStats
---@field compSensorStats ConfigGenCompSensorStats
---@field compShieldStats ConfigGenCompShieldStats
---@field compThrusterStats ConfigGenCompThrusterStats
---@field compTurretBeamStats ConfigGenCompTurretBeamStats
---@field compTurretProjStats ConfigGenCompTurretProjStats
---@field compTurretPulseStats ConfigGenCompTurretPulseStats
---@field compTurretRailStats ConfigGenCompTurretRailStats
---@field debug boolean
---@field massAsteroidExp number[]
---@field massAsteroidTrue number
---@field massPlanetTrue number
---@field massStarTrue number
---@field minimumDistancePlacementMaxTries integer
---@field nAIPlayers integer
---@field nAsteroids integer
---@field nBeltSize fun(rng: RNG): number
---@field nEconNPCs integer
---@field nEscortNPCs integer
---@field nFieldSize fun(rng: RNG): number
---@field nFields integer
---@field nFieldsMax integer
---@field nPirateNPCs integer
---@field nPlanets integer
---@field nPlanetsMax integer
---@field nStars fun(rng: RNG): number
---@field nStations integer
---@field nebulaMaxBrightness number
---@field nebulaMeanBrightness number
---@field nebulaRes integer
---@field objectEmissions integer[][]
---@field objectEmissionsDropoff integer[]
---@field origin Position
---@field planetComponents integer[][]
---@field planetInventorySize integer
---@field radiusAsteroidTrue integer
---@field radiusPlanetTrue integer
---@field radiusStarTrue integer
---@field randomizeAIPlayers boolean
---@field randomizeEconNPCs boolean
---@field randomizeEscortNPCs boolean
---@field randomizePirateNPCs boolean
---@field scaleAsteroid integer
---@field scaleFieldAsteroid integer
---@field scalePlanet number
---@field scalePlanetBack integer
---@field scalePlanetMod number
---@field scalePlanetModBack integer
---@field scalePlanetModReal integer
---@field scalePlanetReal integer
---@field scaleStar integer
---@field scaleStation integer
---@field scaleSystem number
---@field scaleSystemBack integer
---@field scaleSystemReal integer
---@field shipComponents integer[][]
---@field shipHullManuM number[]
---@field shipHullMass integer[]
---@field shipHullRadius integer[]
---@field shipHullScale integer[]
---@field shipHullTranM number[]
---@field shipInventorySize integer
---@field shipRes integer
---@field sizePlanet integer
---@field stationComponents integer[][]
---@field stationHullMass integer[]
---@field stationInventorySize integer
---@field stationMinimumDistance number
---@field uniqueShips boolean
---@field zFarBack integer
---@field zFarReal integer
---@field zNearBack number
---@field zNearReal number
---@field uvMapping? boolean
---@field uvMapRes? integer

---@class (exact) ConfigJitTune
---@field callUnroll integer
---@field hotExit integer
---@field hotLoop integer
---@field instUnroll integer
---@field loopUnroll integer
---@field maxConst integer
---@field maxMCode integer
---@field maxRecord integer
---@field maxSide integer
---@field maxSnap integer
---@field maxTrace integer
---@field recUnroll integer
---@field sizeMCode integer
---@field trySide integer

---@class (exact) ConfigJit
---@field dumpasm boolean
---@field loom boolean
---@field profile boolean
---@field profileInit boolean
---@field profileVM boolean
---@field tune ConfigJitTune
---@field verbose boolean

---@class (exact) ConfigRenderBelt
---@field lodBlend integer
---@field workers integer

---@class (exact) ConfigRenderCamera
---@field fov number
---@field zFar integer
---@field zNear number

---@class (exact) ConfigRenderDebug
---@field showBuffers boolean
---@field timedPasses boolean

---@class (exact) ConfigRenderFade
---@field enabled boolean
---@field seconds number

---@class (exact) ConfigRenderFarDots
---@field abovePx number
---@field belowPx number
---@field brightness number
---@field cullPx number
---@field enabled boolean
---@field footprint number
---@field minPx integer

---@class (exact) ConfigRenderGeneral
---@field deferredLighting boolean
---@field downSampleRate integer
---@field frustumCulling boolean
---@field fullscreen boolean
---@field fullscreenExclusive boolean
---@field presentMode integer
---@field renderScale integer
---@field superSampleRate number
---@field textureQuality integer
---@field vsync boolean

---@class (exact) ConfigRenderLooksAliases
---@field deep string
---@field lt string
---@field meridian string
---@field realistic string
---@field redux string

---@class (exact) ConfigRenderLooks
---@field aliases ConfigRenderLooksAliases
---@field default string
---@field names table<string, string>
---@field order string[]
---@field presets table<string, LookPreset>

---@class (exact) ConfigRenderPostFxAberration
---@field enable boolean
---@field strength number

---@class (exact) ConfigRenderPostFxBloom
---@field enable boolean
---@field glow integer
---@field glowTint number[]
---@field haze number
---@field knee number
---@field radius integer
---@field spread number
---@field threshold number

---@class (exact) ConfigRenderPostFxColorgrade
---@field brightness number
---@field contrast integer
---@field enable boolean
---@field gain integer[]
---@field gamma integer[]
---@field lift number[]
---@field mode string
---@field preExposure integer
---@field saturation number
---@field temperature number
---@field tint integer
---@field vibrance number

---@class (exact) ConfigRenderPostFxDither
---@field enable boolean
---@field strength integer

---@class (exact) ConfigRenderPostFxFilm
---@field enable boolean
---@field grain integer

---@class (exact) ConfigRenderPostFxFxaa
---@field edgeThreshold number
---@field edgeThresholdMin number
---@field enable boolean
---@field strength number

---@class (exact) ConfigRenderPostFxRadialblur
---@field center number[]
---@field enable boolean
---@field scanlines integer
---@field strength integer

---@class (exact) ConfigRenderPostFxSharpen
---@field enable boolean
---@field strength number

---@class (exact) ConfigRenderPostFxTonemapAutoExpose
---@field enable boolean
---@field maxTarget number
---@field minTarget number
---@field speedDown number
---@field speedUp number

---@class (exact) ConfigRenderPostFxTonemapLimitTheory
---@field black number
---@field k number
---@field keepHue integer
---@field power number
---@field scale number
---@field toe integer

---@class (exact) ConfigRenderPostFxTonemapLut
---@field file string
---@field strength integer

---@class (exact) ConfigRenderPostFxTonemapSplitTone
---@field across number[][]
---@field diagonal number[][]
---@field enable boolean
---@field points number[][]
---@field strength number
---@field up number[][]

---@class (exact) ConfigRenderPostFxTonemap
---@field autoExpose ConfigRenderPostFxTonemapAutoExpose
---@field enable boolean
---@field exposure number
---@field limitTheory ConfigRenderPostFxTonemapLimitTheory
---@field lut ConfigRenderPostFxTonemapLut
---@field mode string
---@field splitTone ConfigRenderPostFxTonemapSplitTone

---@class (exact) ConfigRenderPostFxVignette
---@field beforeCurve boolean
---@field enable boolean
---@field hardness integer
---@field strength number

---@class (exact) ConfigRenderPostFx
---@field aberration ConfigRenderPostFxAberration
---@field bloom ConfigRenderPostFxBloom
---@field colorgrade ConfigRenderPostFxColorgrade
---@field dither ConfigRenderPostFxDither
---@field film ConfigRenderPostFxFilm
---@field fxaa ConfigRenderPostFxFxaa
---@field radialblur ConfigRenderPostFxRadialblur
---@field sharpen ConfigRenderPostFxSharpen
---@field tonemap ConfigRenderPostFxTonemap
---@field vignette ConfigRenderPostFxVignette

---@class (exact) ConfigRenderRenderState
---@field cullFace boolean

---@class (exact) ConfigRenderShipLightsEngine
---@field intensity number
---@field radius integer

---@class (exact) ConfigRenderShipLightsHeadlamp
---@field cone number
---@field enabled boolean
---@field intensity number
---@field radius integer

---@class (exact) ConfigRenderShipLightsLamp
---@field intensity number
---@field radius number

---@class (exact) ConfigRenderShipLights
---@field engine ConfigRenderShipLightsEngine
---@field headlamp ConfigRenderShipLightsHeadlamp
---@field lamp ConfigRenderShipLightsLamp

---@class (exact) ConfigRenderSpeedFeelAberration
---@field boosting number
---@field travel number

---@class (exact) ConfigRenderSpeedFeelBoostEase
---@field omega number

---@class (exact) ConfigRenderSpeedFeelDustLayersEntry
---@field cell number
---@field color number[]
---@field count integer
---@field fadeIn? number[]
---@field maxSpeed integer
---@field widthPx number

---@class (exact) ConfigRenderSpeedFeelDustTravel
---@field brightness number
---@field bubbleRadius number
---@field curl number
---@field streakCells number
---@field width number

---@class (exact) ConfigRenderSpeedFeelDustClouds
---@field cell number
---@field color number[]
---@field count integer
---@field maxSpeed number
---@field opacity number
---@field size number[]

---@class (exact) ConfigRenderSpeedFeelDust
---@field clouds ConfigRenderSpeedFeelDustClouds
---@field fullAt number
---@field layers ConfigRenderSpeedFeelDustLayersEntry[]
---@field restOpacity number
---@field streakTime number
---@field travel ConfigRenderSpeedFeelDustTravel

---@class (exact) ConfigRenderSpeedFeelFirstPerson
---@field radialBlur number
---@field ring number
---@field travelDrive number

---@class (exact) ConfigRenderSpeedFeelFov
---@field boost number
---@field boostKick number
---@field flight number
---@field kickDecay number
---@field spring number
---@field travel number
---@field travelKick number

---@class (exact) ConfigRenderSpeedFeelImpulsesAbilityKick
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesAbilityLight
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesAbilityPulse
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesDebrisImpact
---@field baseTrauma number
---@field cap number
---@field damageRef number
---@field damageTrauma number
---@field maxSingle number
---@field minGap number

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosionBySizeClassCapital
---@field maxDist number
---@field refDist number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosionBySizeClassLarge
---@field maxDist number
---@field refDist number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosionBySizeClassMedium
---@field maxDist number
---@field refDist number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosionBySizeClassSmall
---@field maxDist number
---@field refDist number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosionBySizeClass
---@field capital ConfigRenderSpeedFeelImpulsesExplosionBySizeClassCapital
---@field large ConfigRenderSpeedFeelImpulsesExplosionBySizeClassLarge
---@field medium ConfigRenderSpeedFeelImpulsesExplosionBySizeClassMedium
---@field small ConfigRenderSpeedFeelImpulsesExplosionBySizeClassSmall

---@class (exact) ConfigRenderSpeedFeelImpulsesExplosion
---@field bySizeClass ConfigRenderSpeedFeelImpulsesExplosionBySizeClass
---@field cap number
---@field defaultSizeClass string
---@field falloffExponent number
---@field minGap number

---@class (exact) ConfigRenderSpeedFeelImpulsesHazardPulse
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesHullHit
---@field baseTrauma number
---@field cap number
---@field damageRef number
---@field damageTrauma number
---@field maxSingle number
---@field minGap number

---@class (exact) ConfigRenderSpeedFeelImpulsesJumpArrive
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesJumpDepart
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesShieldBreak
---@field cap number
---@field minGap number
---@field trauma number

---@class (exact) ConfigRenderSpeedFeelImpulsesShieldHit
---@field baseTrauma number
---@field cap number
---@field damageRef number
---@field damageTrauma number
---@field maxSingle number
---@field minGap number

---@class (exact) ConfigRenderSpeedFeelImpulses
---@field abilityKick ConfigRenderSpeedFeelImpulsesAbilityKick
---@field abilityLight ConfigRenderSpeedFeelImpulsesAbilityLight
---@field abilityPulse ConfigRenderSpeedFeelImpulsesAbilityPulse
---@field debrisImpact ConfigRenderSpeedFeelImpulsesDebrisImpact
---@field explosion ConfigRenderSpeedFeelImpulsesExplosion
---@field hazardPulse ConfigRenderSpeedFeelImpulsesHazardPulse
---@field hullHit ConfigRenderSpeedFeelImpulsesHullHit
---@field jumpArrive ConfigRenderSpeedFeelImpulsesJumpArrive
---@field jumpDepart ConfigRenderSpeedFeelImpulsesJumpDepart
---@field shieldBreak ConfigRenderSpeedFeelImpulsesShieldBreak
---@field shieldHit ConfigRenderSpeedFeelImpulsesShieldHit

---@class (exact) ConfigRenderSpeedFeelRadialBlur
---@field boost number
---@field travel number

---@class (exact) ConfigRenderSpeedFeelSettings
---@field aberration boolean
---@field dust boolean
---@field fov boolean
---@field intensity number
---@field radialBlur boolean
---@field shake boolean
---@field shakeIntensity number
---@field travelDrive boolean
---@field vignette boolean

---@class (exact) ConfigRenderSpeedFeelShake
---@field boostKick number
---@field boostRumble number
---@field chargeRumble number
---@field dropKick number
---@field travelKick number
---@field travelRumble number

---@class (exact) ConfigRenderSpeedFeelTravelDrive
---@field ahead number
---@field gain number
---@field minRadius number
---@field size number

---@class (exact) ConfigRenderSpeedFeelTravelExit
---@field blink number
---@field blinkTime number
---@field duration number
---@field expandTo number
---@field style string

---@class (exact) ConfigRenderSpeedFeelVignette
---@field boost number
---@field travel number
---@field well number

---@class (exact) ConfigRenderSpeedFeel
---@field aberration ConfigRenderSpeedFeelAberration
---@field boostEase ConfigRenderSpeedFeelBoostEase
---@field dust ConfigRenderSpeedFeelDust
---@field facing number[]
---@field firstPerson ConfigRenderSpeedFeelFirstPerson
---@field fov ConfigRenderSpeedFeelFov
---@field impulses ConfigRenderSpeedFeelImpulses
---@field radialBlur ConfigRenderSpeedFeelRadialBlur
---@field settings ConfigRenderSpeedFeelSettings
---@field shake ConfigRenderSpeedFeelShake
---@field travelDrive ConfigRenderSpeedFeelTravelDrive
---@field travelExit ConfigRenderSpeedFeelTravelExit
---@field vignette ConfigRenderSpeedFeelVignette

---@class (exact) ConfigRenderWindow
---@field defaultResX integer
---@field defaultResY integer

---@class (exact) ConfigRender
---@field belt ConfigRenderBelt
---@field camera ConfigRenderCamera
---@field debug ConfigRenderDebug
---@field fade ConfigRenderFade
---@field farDots ConfigRenderFarDots
---@field general ConfigRenderGeneral
---@field looks ConfigRenderLooks
---@field postFx ConfigRenderPostFx
---@field renderState ConfigRenderRenderState
---@field shipLights ConfigRenderShipLights
---@field speedFeel ConfigRenderSpeedFeel
---@field window ConfigRenderWindow

---@class (exact) ConfigUIGeneralTrackerBracketingRenderDistances
---@field Asteroid integer
---@field Colony integer
---@field Jumpgate integer
---@field Planet number
---@field Ship integer
---@field Station number

---@class (exact) ConfigUIGeneral
---@field controlBarHeight integer
---@field cursorStyle integer
---@field cursorX integer
---@field cursorY integer
---@field defaultControl string
---@field drawHud boolean
---@field holdToConfirm number
---@field hudFade boolean
---@field hudPopupTime integer
---@field hudScale integer
---@field hudStyle integer
---@field maxTrackingRange number
---@field overviewFilterOrder string
---@field overviewFilters string
---@field overviewSort string
---@field overviewSortDescending boolean
---@field rangeDistances integer[]
---@field sensorsDisplayed boolean
---@field showIndicatorNames boolean
---@field showTrackers boolean
---@field trackerBracketingRenderDistances ConfigUIGeneralTrackerBracketingRenderDistances
---@field trackerObjectOcclusion number

---@class (exact) ConfigUI
---@field general ConfigUIGeneral

---@class (exact) ConfigWeaponsDeathExplosionPreset
---@field lightIntensity number
---@field lightRadius number
---@field size number

--- The ways to go (Config.weapons.deathBlast, DeathBlasts).
---@alias BlastKind "pop"|"breach"|"annihilation"|"warp"|"hub"|"critical"

---@class (exact) ConfigDeathBlastHits
---@field count integer
---@field from number
---@field to number
---@field size number
---@field burns boolean

---@class (exact) ConfigDeathBlastFlames
---@field tail number
---@field tint number[]

---@class (exact) ConfigDeathBlastBoom
---@field [1] number
---@field [2] string

---@class (exact) ConfigDeathBlast
---@field scale number
---@field main number
---@field lasts number
---@field opens number
---@field throws number
---@field style WreckStyle
---@field hits? ConfigDeathBlastHits
---@field throw number
---@field ease number
---@field spin number
---@field flames ConfigDeathBlastFlames
---@field booms ConfigDeathBlastBoom[]
---@field length number

---@class (exact) ConfigDeathBlastOf
---@field role table<string, BlastKind>
---@field hull table<string, BlastKind>
---@field station table<string, BlastKind>

---@class (exact) ConfigWeapons
---@field deathExplosion table<string, ConfigWeaponsDeathExplosionPreset>
---@field deathBlast table<BlastKind, ConfigDeathBlast>
---@field deathBlastOf ConfigDeathBlastOf
---@field targetPriorityByRole table<string, table<string, number>>
