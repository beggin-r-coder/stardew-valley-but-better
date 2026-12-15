# Phase 4 report: living civilization, villagers, quests and the economy

Branch `claude/cool-clarke-8nhbne`. Every number below was produced in this container:
- unit tests run headless;
- the visual runs used Xvfb + Mesa llvmpipe, a CPU rasteriser, at 1280×720.

**No Android or other physical device was available.** Mobile performance, touch ergonomics and on-device visuals are therefore **not verified**.

The reference images were used as **style references only**: the HUD layout (gold and quest tracker at the right), the dialogue box with name tab and portrait, the Buy/Sell/Repair shop with "Your Money", the contract list with a Reward column, and the event banner. Names, characters, art and text are original.

![Willowbrook square](screenshots/phase4/p02_square.png)

## What was built
| Area | Implemented |
|---|---|
| **Willowbrook** | A runtime-built riverside village from `village_willowbrook.json`. It has 11 buildings, cobble and dirt lanes, a square (well, noticeboard, stalls, stage), a river with a dock and fishing zone, fields and a windmill. **4 enterable interiors** (General Store, Blacksmith, The Mossy Tankard, Adventurers' Guild), with no fake doors. It is reached by a road sign in the forest and the village gate. It is a safe zone with a guard. |
| **12 villagers** | Rowan (elder), Mira (store), Garrick (smith), Elara (herbalist), Finn (fisher), Bruna (farmer), Tobias (carpenter), Lyra (tavern), Kael (guild master), Rook (guard), Niko (travelling merchant), Sera (adventurer). Each has a palette, gifts, barks, a schedule and a dialogue graph. |
| **NPC AI** | A single registry (one node per NPC, ever). Two simulation levels: active (walking, animating, staggered thinking) and logical (pure schedule lookup). Schedules are data-driven, with conditions, priorities and rain alternatives. Navigation is a waypoint graph with door routing. Stuck handling: polite wait → ghost → re-path → hop. NPCs enter the player's area visibly through doors. The guard defends the village. |
| **Dialogue** | A data-driven graph per NPC: entry conditions, choices, actions, placeholders. A generated standard menu, with a reason on every disabled option. UI: portrait, name tab, typewriter at 4 speeds, skip, numbered choices, tap or keys. |
| **Relationships** | 5 tiers per NPC. A daily talk bonus. Gifts by taste, limited to 1 per day and 2 per week. Shop discounts. Dialogue branches. |
| **Reputation** | 5 tiers for Willowbrook, separate from relationships. Raised by quests, contracts and events. Gives discounts and unlocks stock and quests. |
| **Gold** | An integer, capped, persisted wallet with a per-reason ledger of sources and sinks. |
| **Merchants** | 7 merchants (one travelling) with 50 stock lines. Trades are atomic. Prices are dynamic but bounded (demand, scarcity, saturation, events, discounts). Anti-exploit caps. World-time restock. A shop UI with tabs, reasons and quantity controls. |
| **Services** | Repair (scaled by wear), meals, tea, a room (paid once per night, uses the normal sleep path), rumours, and 4 blueprints that unlock buildables in build mode. |
| **Quests** | 8 states and 15 quests. Objectives are event-driven through a `GameEvents` bus. Possessed, acquired and delivered items are distinct. Rewards are granted once, with pending items when the bag is full. Journal (track/abandon), HUD tracker, optional `!`/`?` markers. |
| **Guild** | Registration and ranks Bronze → Mythril. Deterministic contract boards (3–6 contracts, daily refresh, expiry) with 6 families, including 5 non-combat ones. Only the player's own kills count. Claims pay once. |
| **Events** | Market Day, Travelling Merchant, Harvest Gathering, Supply Shortage and Forest Threat, with banners, price effects, crowd gathering and joining. |
| **World** | Factions table (no friendly fire), safe zone, guard kills give no XP or loot. A rumour log that reveals map locations. A journal map (region and street) and a People tab with whereabouts. |
| **Saves** | Version 4, with an idempotent v3 → v4 migration and sanitised per-service blocks. The area is derived from the player's position. |
| **Debug** | F3 → "Phase 4: Willowbrook" has 23 actions: gold, relationship, reputation, register, rank, quest ready/reset, restock, new contracts, cycle event, +6 h, print schedules, nav stats, economy ledger, validate, 4 teleports, 20/40/12 villagers, markers. |

## Content
| Kind | Count |
|---|---|
| NPCs / dialogue graphs / dialogue nodes | 12 / 12 / 65 |
| Quests | 15 |
| Merchants / stock lines / services | 7 / 50 / 9 |
| Contract families | 6 (hunt, gather, fish, delivery, explore, craft) |
| Events / rumours | 5 / 10 |
| Village buildings / interiors / anchors | 11 / 4 / 62 |
| New generated art | 4 NPC body atlases (key-colour palettes), 5 village textures, 2 shaders (see `ASSET_MANIFEST.md`) |

## Architecture decisions
1. **Data first.** All civilization content is JSON (`data/phase4/`), loaded into immutable definitions by `CivData` and validated. The tests fail on any content error.
2. **One fact bus.** `GameEvents` (an autoload) gets one line from each existing system: kills, gathering, mining, harvests, fish, crafting, building, discovery, talking, trades, services and sleep. Quests and contracts subscribe there, never to short-lived nodes.
3. **Services are plain objects** (`Wallet`, `Relationships`, `Reputation`, `MerchantService`, `QuestService`, `GuildService`, `EventService`, `RumorLog`). They are unit-testable without a scene, and `Civilization` is the façade that wires them to the world, UI and save.
4. **One clock.** Restock, contract refresh and expiry, events, NPC schedules and quest timers all register with the Phase 3 `WorldSimulation`. Sleeping, renting a room and debug skips advance them identically.
5. **Records are the truth.** NPC state, stock and quests are dictionaries. The nodes (villagers, panels) are views rebuilt from them.
6. **Areas, not streaming.** The village and its interiors are separate areas, like the mine. Transitions fade, set the area (camera bounds, weather, active NPCs) and then teleport.

## Test results (this container)
| Suite | Result |
|---|---|
| Unit tests (`tests/run_tests.tscn`) | **1066 passed, 0 failed**: 814 from Phases 1–3 + 252 Phase 4 checks in 22 test functions |
| `check_scripts.sh` | clean |
| Phase 4 demo (`tests/smoke/phase4_demo.tscn`) | **80/80 checks** covering all 34 steps of the brief, plus the stress pass |
| Village probe (`tests/smoke/village_probe.tscn --ui`) | All views and panels rendered (screenshots below) |
| Regression | Phase 3 demo 69/69, Phase 2 demo 47/47, smoke 22/22 |

### The 34-step loop as run
1. Forest start: new game, 12 villagers registered, timber gathered.
2. Discover Willowbrook through the road sign interaction.
3. Talk to Elder Rowan via the talk interaction; the graph is played through; "A New Arrival" accepted; relationship 0 → 6.
4. Explore the market: talked to Tobias and Mira.
5. Sell timber: 20 wood to Tobias.
6. Earn gold: 30 → 43; buying the wood back would cost 72.
7. Buy seeds: 3 turnip seeds; stock 12 → 9; the shop panel opened from the menu.
8. Go home.
9. Plant and water: 2 plots tilled, planted and watered with the bought seeds.
10. Go to the river.
11. Fish: 2 caught in the village river.
12. Return to the village.
13. Sell fish: 1 sold to Finn.
14. Visit the blacksmith: talked to Garrick.
15. Repair: a worn tool repaired; a second repair was refused.
16. Register at the guild.
17. Accept a hunt contract: Forest Slimes ×6 from a 3-contract board.
18. Go to the forest.
19. Defeat enemies: 6 slimes with sword attacks, granting XP.
20. Return to the guild.
21. Claim rewards: +33 gold; a second claim was refused.
22. Gain guild progression: guild points 0 → 18.
23. Do a villager quest: Mira, Garrick and Kael met, so "A New Arrival" was READY and handed in to Rowan; a second hand-in was refused.
24. Gain relationship: Rowan 6 → 26.
25. Gain reputation: 4 → 29.
26. Visit the tavern.
27. Buy food and a room: stew bought (hunger 75 → 100); room paid once (a repeat request was free).
28. Sleep in the room: day 1 → day 2, 06:05.
29. Observe NPC schedules: 5 villagers changed activity by 13:00.
30. Observe restocking: seed stock 9 → 16 overnight.
31. Join an event: Market Day forced through the debug path, a purchase joined it (+5 reputation), and villagers gathered at the square.
32. Save (version 4).
33. Exit to the menu, clear the world, and continue.
34. Verify persistence: gold, reputation, relationship, guild, quest, room night, stock, rumours, location, inventory, and exactly 12 villagers.

Honesty notes:
- Timber was topped up after one real gather.
- The hoe, watering can and fishing rod were given rather than crafted. The Phase 3 demo covers crafting them.
- Gold was topped up for the registration fee where the scripted day ran short.
- Travel used the same transitions as the sign and gate, without walking the road.
- Market Day was forced (it is scheduled for day 4).

## Measured performance (llvmpipe only; not a device)
| View | Draw calls |
|---|---|
| Village street views | 140–159 |
| Interiors | 101–116 |
| Night with rain | 147 |

Villager stress on the street:

| Villagers | Draw calls | Physics frame | FPS (llvmpipe only) |
|---|---|---|---|
| 12 | 142–150 | 0.7–0.9 ms | 12 |
| 20 | 142 | 1.4 ms | 12 |
| 40 | 140 | 1.4 ms | 10 |

Details are in `MOBILE_OPTIMIZATION.md`. The FPS numbers measure a CPU rasteriser and **must not** be read as phone performance.

## Bugs found and fixed by the Phase 4 tests and demo
- **Cheap goods paid almost nothing.** Rounding per unit made 20 wood pay 1 gold. Unit prices are now summed and rounded once; 20 wood now pays 13. The per-unit anti-exploit cap is unchanged, and a new bulk test checks it.
- **A second quest hand-in returned "ok"** and re-emitted the completion fact. It is now refused with "Already handed in".
- **The village navigation graph was split into 3 parts.** Fixed with denser lane sampling, a larger merge radius and anchor links. A test now asserts one connected component.
- **Stress-spawned villagers could collide on ids**, and a crowd sharing one anchor stacked on a 0.85 m ring. Villagers sharing an anchor now fill concentric rings, and a test checks that 40 of them stand at least 0.5 m apart.
- **Shop and board panels** kept their first-layout position. They are now centred and stay centred when their content resizes.
- **The camera snapped** across old bounds during transitions; the river was walkable and invisible under the ground; the interior door hid the player.

## Screenshots (`docs/screenshots/phase4/`)
| | |
|---|---|
| ![sign](screenshots/phase4/p00_region_sign.png) Road sign to Willowbrook | ![dialogue](screenshots/phase4/q03_elder_dialogue.png) Elder Rowan |
| ![shop](screenshots/phase4/q04_shop.png) Mira's shop | ![board](screenshots/phase4/q07_contract_board.png) Contract board |
| ![journal](screenshots/phase4/u07_journal.png) Journal | ![map](screenshots/phase4/u08_map.png) Village map |
| ![tavern](screenshots/phase4/q10_tavern.png) Tavern services | ![market](screenshots/phase4/q12_market_day.png) Market Day |
| ![fishing](screenshots/phase4/q06_river_fishing.png) River fishing | ![night](screenshots/phase4/p04_night.png) Night in the rain |
| ![crowd](screenshots/phase4/q13_40_villagers.png) Stress pass: 40 villagers gathering for Market Day | |

## Limitations (honest)
- **Not tested on any phone.** Touch sizes follow the Phase 3 rules (44–54 px), but ergonomics are unverified.
- NPC visuals are 4 shared bodies with palette swaps and 8 animations. Portraits are sprite crops. There are no voices.
- Navigation follows authored lanes, with no local avoidance; NPCs pass through each other after a polite wait.
- Dialogue is short (about 6 nodes per NPC) and repeats after a few days.
- The economy is tuned on the scripted demo only. Long-session balance is unmeasured.
- There is one settlement. Multi-settlement support needs `CivData.village` to become per-settlement (see the backlog).

## Deferred to the backlog
See the "Phase 4 additions" section of `REFINEMENT_BACKLOG.md`: emotes and guard combat sprites, painted portraits, voice blips and village ambience, steering, painted signs, balance play-tests, more dialogue and heart events, an off-screen quest arrow, a painted map, a second settlement, a tavern room interior, and a device pass on touch UI.

## Docs added or updated
- **New**: `PHASE_4_AUDIT`, `SETTLEMENT_ARCHITECTURE`, `NPC_ARCHITECTURE`, `NPC_SCHEDULE_SYSTEM`, `DIALOGUE_SYSTEM`, `RELATIONSHIP_SYSTEM`, `ECONOMY_ARCHITECTURE`, `ECONOMY_BALANCE`, `MERCHANT_SYSTEM`, `QUEST_ARCHITECTURE`, `ADVENTURER_GUILD`, `WORLD_EVENTS`, `guides/PHASE_4_HOW_TO` (14 guides).
- **Updated**: `WORLD_SIMULATION`, `SAVE_FORMAT`, `ASSET_MANIFEST`, `MOBILE_OPTIMIZATION`, `REFINEMENT_BACKLOG`, `guides/HOW_TO_ADD_CONTENT`.
