# Economy: where the goods go

The economy makes things and has almost nothing to use them on. Ore becomes
refined metal, metal becomes parts and hulls, and then the parts sit on a
shelf until the player buys one. `tools/economy-sim.lua` shows it plainly:
before stations shipped their surplus out (`trade.exportPerSecond`), every line
ran up to its stock ceiling and stopped, and everything a station made sat at
the glut price.

The export trickle is a stopgap. It keeps prices honest, but it is invisible:
goods leave the system and nothing in the game is any different for it. These
are sinks a player can **see and act on**, roughly in the order worth building
them.

---

## 1. Attrition: what the fighting destroys has to be rebuilt  ★ start here

Every ship destroyed in a system took a hull and its fittings with it. The
faction that lost it wants them back. Today the "Pirate raids" market event
(`Config.game.marketEvents`, kind `raids`) fakes this: it raises Equipment
prices at random. Make it real instead.

**The loop.**
1. A ship dies (the kill paths in `States/App/Meridian.lua`, where the bounty is
   paid, and `NpcSystem` for NPC-on-NPC fights).
2. Its owner's stations in that system get a **replacement order**: the hull
   item plus each fitted module/weapon, by item, counted in a per-system
   ledger (`SystemDemand`, new; shaped like `MarketEvents`).
3. While an order is open, the station's **target** for those items goes up
   (not only its price). It then bids for volume, its own lines make more of
   them, and the order book shows the demand. A price-only factor, like
   `MarketEvents:liveFactor`, makes things dearer without anyone needing them.
4. The station **consumes** the items as it rebuilds: a fixed rate drawn from
   stock, like the export trickle, but going to a visible purpose. When the
   order is filled, the ship respawns.
5. **Respawns wait for parts.** A security patrol lost in a fight comes back only
   once its station has rebuilt it. A system the player keeps supplied stays
   Secure; one starved of hulls slides toward Contested. Pirates work the same
   way at hideouts (`hideouts` config, `pirateMerchant` haulers), so cutting
   off a hideout's supply runs is a way to clear a system.

**Why it works.** It ties together the two halves of the game: combat makes
demand and industry fills it. Contested systems become arms markets (high
prices, high risk); quiet ones become supply depots. The player can read a war
off the order book. "Your forces destroyed X" now matters to the market as
well as to the bounty.

**Tuning hooks.**
- `attrition.rebuildPerSecond`: how fast orders are consumed.
- `attrition.targetBoost`: how far an order raises the target.
- `attrition.maxOpen`: cap so a massacre does not lock a system.
- `attrition.respawnNeedsParts` (bool): the gate in step 5.
- In the sim: `--combat N`, N losses an hour by role, drawn from the hostility
  level's NPC mix. It answers "does a Contested system's war pay for the
  player who supplies it?".

**Visible.** A "Rebuilding" line on the station screen (the hulls on order,
which parts are short), news posts ("Security lost two patrol craft near X:
hull plating wanted"), and contracts generated from the open orders (see 4).

## 2. Salvage: wrecks feed the recyclers

A destroyed ship should leave something to collect besides its cargo. A share
of its fittings, damaged, drops as salvage (`LootSystem:drop` already takes
contents): "Damaged Shield Capacitor", or just **Hull Scrap** and **Salvaged
Electronics** by mass (both items exist). The **Scrap Recycler** and **Electronics Recycler** recipes lose
money as written (`economy-sim --recipes`); with salvage as a near-free input
they get a job. Combat feeds reprocessing, and reprocessing feeds the refined
market. Bounty hunters get a second income that competes with miners for
refinery demand.

## 3. Wear and upkeep: things in use get used up

Small, constant draws that give made goods a steady buyer.

| Consumer | Eats | Notes |
|---|---|---|
| Hull repairs (player and NPC) | Armour Plating, Hull Repair Pulse | `economy.hullRepairCost` is credits only today. Draw the parts from the station's stock and price the repair off them: a station out of plating repairs dear or not at all. |
| Docked workers (`WorkforceComponent`) | Consumables (a food or water item is still to add) | Hands cost upkeep; the `famine` event becomes a real shortage. |
| Station power | Energy Cells, Radioactive Isotopes | A floor load per line, so a solar array's free output has a buyer at home. |
| NPC traffic (traders, patrols) | Energy Cells as fuel | Scales with the hostility level's NPC count. |
| Launchers / missiles | Ammunition item | A weapon that eats a made thing every shot. The most direct combat sink there is. |
| Module wear | the module itself, slowly | Fitted modules lose condition in combat and need a repair kit or replacement. |

## 4. Contracts generated from real demand

`ContractBoard` already has `procure` and `mining` kinds with made-up values.
Generate them from the ledgers instead: a station with an open attrition order
(1), a starved refinery (`economy-sim` reports these as idle for want of
inputs), or an item pinned at the shortage bound posts a procure contract for
exactly that. The board becomes a readout of the economy's real holes, and a
player who fills them moves the prices they can see.

## 5. Construction: big sinks the player can watch grow

- **Station expansion.** A station that has sold well for a while opens a
  construction project: a new line, more storage, defences. It needs large
  deliveries of steel, plating and parts, shown as a progress bar. When done,
  the system's economy actually changes (a new recipe; more crew).
- **Outposts and kits.** The Refinery and Manufacturing Outpost Kits and the
  Space Station Fabricator already exist as Drydock recipes. Let NPC factions
  buy and deploy them as well, so a growing system soaks up the drydocks'
  output.
- **Jump infrastructure.** Gates, beacons and datalink relays (`MarketIntel`
  range) built from parts. The player funds or supplies them and gets reach.

## 6. Waste is a problem, not a number

Waste is vented at the stock ceiling today. Instead: waste piles up, slows a
station (or raises its fees), and pays someone to haul it to a Waste Recycler
or a disposal site. Radioactive Waste needs a licence or an outlaw. A dirty job
for low-standing pilots, and a reason for the recycler lines.

## 7. Faction logistics and blockades

Once respawns wait for parts (1, step 5), supply lines become a lever:
- Escort a security supply convoy, and the system stays safe.
- Raid a pirate merchant's run to a hideout, and the pirates thin out.
- Smuggle arms to the side that is losing (`hideouts.smuggle` exists).

The Outlaw and Mercenary play styles (`doc/gameplay-ideas.md`) both get a
reason rooted in the economy.

---

## Suggested order

1. **Attrition ledger + target boost + consumption** (1, steps 1–4), and
   `--combat` in `economy-sim`. Retire the random `raids` event, or keep it
   only for systems the player is not in.
2. **Repairs draw parts** (3, first row). Small change, constant sink.
3. **Contracts from real demand** (4). Mostly wiring existing systems together.
4. **Respawns wait for parts** (1, step 5). The big gameplay change; needs
   the first three to be stable first.
5. Salvage → recyclers (2), then upkeep, construction and waste as content.

Each step should come with a run of `tools/economy-sim.lua --seeds 8` before
and after, so the incomes stay where `GameConfig.lua`'s trade note says they
are.
