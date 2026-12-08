# Factions: realms, clans and territory

Each galaxy has its own powers, named from the galaxy seed
(`script/Modules/NPC/FactionNames.lua`):

- **Realms** (2–3) are lawful, for example "The Thalvane Concord" or "Throne of Pyrcor".
  Each holds a constellation of systems around its capital, and its navy is
  the security of those systems. Their ships are labelled with the realm and
  its word for its navy, for example "Thalvane Cohort".
- **Pirate clans** (2–3) hold the fringes, for example "The Ashen Corsairs" or
  "Seldris's Corsairs". Their ships are labelled "Ashen Corsairs raider" or
  "Ashen Corsairs scout".
- **The merchants' guild** trades everywhere and holds no systems.

## Ships and standing

Every realm and every clan is a faction of its own, with its own ship team
(its polity id, `p1`, `p2`, ...). The guild (`trader`) and the player are
factions too. Each faction has a kind: `security` (a realm), `pirate` (a
clan), `trader` or `player` (`Factions.kind`).

- Roles in `res/data/npcs.toml` name a kind. A ship spawned in a system
  belongs to that kind's faction there (`Factions.here`): the realm that
  holds or patrols the system, or the clan that holds or raids it.
- Who fights whom goes by kind (`Config.game.factions`). Two clans are
  always hostile to each other; realms are not.
- Docks belong to a faction the same way: stations to the realm, hideouts
  to the clan.
- The player's standing is kept per faction. Shooting one realm's navy does
  not anger another realm. A faction with no standing yet starts from its
  kind's (`Config.game.reputation.initial`, or an older save's standing with
  the kind).
- Before there is a galaxy (the test scenarios), the kind names stand in as
  factions.

## Territory (`script/Modules/NPC/Polities.lua`, `Config.game.polities`)

### Who holds what at the start

The first system is the capital of the first realm. The other capitals are
spread out across the galaxy. The realms then grow outward from their
capitals until they hold `lawfulShare` of the systems. The clans take the
rest, starting from the far ends.

### Control and hostility

Each system has an owner and a control value (0..1). A system's hostility
level follows from them:

| Owner | Control | Level |
| --- | --- | --- |
| Realm | ≥ `secureFrom` | Secure |
| Realm | ≥ `guardedFrom` | Guarded |
| Realm | below `guardedFrom` | Contested |
| Clan | ≥ `lawlessFrom` | Lawless |
| Clan | below `lawlessFrom` | Contested |

A clan system always has a hideout. The galaxy map tints each system with
its owner's colour, and the territory legend lists the powers.

### The border war

The border war runs one round every `tick` seconds (12 minutes):

- Control drifts toward what the owner can keep. Realms keep less the
  farther a system is from their capital.
- Enemy systems next door push control down.
- Each clan may raid a realm system on its border, and each realm may
  purge a clan system on its border, usually the weakest one there, so a
  campaign follows through.
- A system whose control falls below `flipBelow` goes to the strongest
  neighbour on the other side, and its owner changes.
- A system that has just changed hands is left alone for `grace` rounds.
- Capitals never fall.
- If the clans drop below `minClanSystems`, a clan rises again in the
  weakest realm system.

Every change of hands is announced to the player.

### What the player does

In the system being played:

- Killing pirates moves control toward the realm.
- Killing the realm's navy moves it toward the clans.
- Revealing a hideout moves it toward the realm.

The system being played sits out the border war, because its NPCs were
spawned for its level. It is decided when the player leaves, so clearing
out a weakened clan system can hand it to the realm next door.

### Tuning

These numbers were tuned with a headless simulation over 40 random
galaxies of 10–16 systems, run for 12 hours of play. They hold steady at
about 69% realm and 31% clan, with about one system changing hands per
hour. About 30% of the systems that change hands are taken back within the
hour, because a border stays contested.

## Rank and faction gear (`script/Modules/NPC/FactionRanks.lua`, `Config.game.factionGear`)

Each realm and clan has a gear line of its own: four fittings in
`res/data/modules.toml`, marked with `line` and `rank`. Realms draw from
Bulwark (defence), Lance (range) and Vanguard (speed); clans from Reaver
(close brawling), Shade (ambush and hiding) and Corsair (hauling and
raiding). Lines are dealt out from the seed on a separate random stream,
so no two realms or two clans share one, and the rest of the galaxy is
unchanged.

- **Merit:** each contract done for a faction earns merit with it, by the
  contract's kind. Cashing bounty vouchers earns merit with the realm that
  pays them: `merit.bounty` for each tier.
- **Ranks:** merit reaches ranks 1 to 4 (`ranks`). Realms and clans use
  different titles (`titles`).
- **Award:** each new rank's fitting is handed over free at the faction's
  next dock, into the hangar there. If the hangar has no room, the fitting
  waits for a later visit.
- **Sale:** after that, the faction's docks sell the fitting (the ARMOURY
  tab) at `priceFactor` times its price, unless the faction is hostile to
  the player.
- **Markets:** no recipe makes faction gear, and markets and haulers don't
  carry it.

Each line has one gun, a base weapon reworked in
`Shared/Definitions/WeaponDefs.lua` (`FACTION_GUNS`).

## Saves

A save keeps each system's owner and control, the round count, and the
player's merit and the gear handed over with each faction. The
names and colours are generated again from the seed. An older save keeps
its team standings, which become the starting standing with every realm
or clan.
