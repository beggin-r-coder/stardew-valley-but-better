# Phase 3 report: sandbox building, farming, fishing, survival and production

Branch `claude/cool-clarke-8nhbne`. Every number below was produced in this container:
- unit tests run headless;
- the visual runs used Xvfb + Mesa llvmpipe, a CPU rasteriser, at 1280×720.

**No Android or other physical device was available.** Mobile performance, touch ergonomics and on-device visuals are therefore **not verified**.

![Pond, mine entrance and a fresh catch](screenshots/phase3/p05_fishing.png)

## What was built
| Area | Implemented |
|---|---|
| Construction | Data-driven `BuildableDefinition`s (37 pieces in 5 categories). Pieces snap to a 2 m grid (foundations, upper pieces, edges, doors, stairs) or a 0.5 m free grid. A ghost preview shows a reason whenever placement is invalid. Validation covers support, slope, water, bounds, protected zones, level requirement, record clash and physics clash. Costs are paid atomically and recorded. The demolish policy is **prevent** (a piece holding others up can't be removed). Pieces can be moved and repaired, refunds are scaled by health, and contents are always returned. |
| Housing | Foundations, walls, window walls, doorways with swinging doors (saved open/closed), roofs and thatch, floors, stairs, platforms and fences. Indoor detection drives a dithered roof/wall cut-away. Beds and storage. |
| Furniture and stations | Bed, straw bed, table, chair, bench, bookshelf, lantern, rug, potted plant, torch post and scarecrow. Stations: workbench, anvil, furnace, sawmill, cooking pot, stove, cooking fire and campfire. |
| Storage | Small/large chest (12/24), resource crate (materials only), pantry (food only). Bulk transfer and filters; contents are saved. Phase 2 chests migrate with their contents. |
| Farming | Hoe, watering can (10 charges), 6 crops (2 regrowing), moisture-gated growth, rain watering, atomic harvest, and untended soil reverting. MultiMesh rendering; grass is hidden on tilled soil. |
| Fishing | A player state (aim → cast → wait → bite → reel with tension → result) that can be cancelled safely. 6 fish with habitat, time, weather and rod-tier rules. River, pond and underground-lake zones. |
| Cooking and production | 14 processing recipes (10 foods, 2 ingots, charcoal, planks) with queues (6), fuel slots, an output buffer, and an output-full stall with no loss. Station UI with fuel/queue/collect. 6 buffs with group/tier rules. |
| Survival | Optional hunger and fatigue (Off/Relaxed/Adventure/Survival), sleep in beds or by the campfire at night, one centralised time advance, and wake-up healing, checkpoint and save. |
| World simulation | `WorldSimulation`: one time source, interval-driven systems, `advance_hours` as the only time jump, a backwards-clock guard, and optional (off) capped offline progress. |
| Mine and smelting | The Old Mine (runtime-built level with 4 deposit types, rubble, torches, enemy spots and a lake) with fade transitions, lighting, enemies and saved depletion. A furnace smelts copper and iron; the anvil makes copper and iron tools. |
| Tools | Tiers 0–3, `required_tier` on deposits, durability on tools and weapons, broken tools skipped automatically, durability shown on slots, and an optional setting to turn durability off. |
| Regrowth and weather | Centralised `ResourceRegrowth` that won't regrow under buildings. 5-state Markov weather with rain particles, dimming, fog, farm watering and faster bites. |
| UI and touch | Docked build panel (52 px+ buttons, touch exclusion), production panel, food/rest bars, buff timers, fish meter, fade, weather on the clock, and a **touch Build (hammer) button**. |
| Saves | Version 3 with an idempotent v2→v3 migration and sanitising (see `SAVE_FORMAT.md`). |
| Debug | F3 panel section "Phase 3" with 16 actions (kits, free build, advance time, grow, water, weather, bite, queues, deposits, mine, feed), plus `site_probe`, `mine_probe` and Phase 3 groups in `draw_probe`. |

## Content
| Kind | Before | After |
|---|---|---|
| Items | 25 | 69 (ores, ingots, coal, charcoal, crystal, tools, 6 crops + seeds, 6 fish, 10 foods) |
| Recipes | 14 | 44 (14 processing) |
| Buildables | 0 | 37 |
| Crops / fish / zones / buffs | 0 | 6 / 6 / 3 / 6 |
| Resource node types | 8 | 11 (coal, copper, crystal deposits; iron now needs tier 1) |
| Generated art | – | 11 textures, crop atlas (30 frames), 3 deposit props, 77 icons, 1 touch glyph (all procedural; see `ASSET_MANIFEST.md`) |

## Architecture decisions
1. **Records are the truth, nodes are views.**
   - Structures, plots and production states are dictionaries that save as-is.
   - Nodes are rebuilt from records, so save/load and migration operate on plain data.
   - Unknown content survives in the data.
2. **One time source.** Everything that changes with game time is registered with `WorldSimulation`. Sleep and debug skips go through `advance_hours`, so "time passes" means the same thing everywhere and is testable without frames.
3. **Atomic economy.** Every cost (build, queue, harvest, cancel, demolish refund) runs against an inventory snapshot and commits only if it fully succeeds. Nothing is half-taken or duplicated.
4. **Prevent, don't collapse.** Removing a supporting piece is refused, so there is no cascade physics and nothing is lost.
5. **Geometry from data.** Buildables describe their parts (boxes, quads, props, lights, ramps) with pixel-texture names. New pieces need no scenes, and static parts are merged into one mesh per material.
6. **One player-state path.** Fishing, tool use and sitting are states of the existing state machine, so combat, dodge and damage interrupt them the same way as Phase 2 actions.

## Tests (actual results on the final commit)
| Suite | Result |
|---|---|
| Unit tests (`tests/run_tests.tscn`) | **814 passed, 0 failed** (Phase 1/2: 278; Phase 3: 536, of which 400 are seeded fishing-roll checks) |
| Smoke (`tests/smoke/smoke_runner.tscn`) | **22 / 22** (the placement step now goes through build mode) |
| Phase 2 demo (`tests/smoke/demo_runner.tscn`) | **47 / 47** |
| Phase 3 demo (`tests/smoke/phase3_demo.tscn`) | **69 / 69**, covering all 33 loop steps |
| Static check (`tools/build/check_scripts.sh`) | clean |

The Phase 3 unit tests cover:
- construction costs and atomic failure, placement validation, refunds (including damaged pieces), dependants, repair;
- structure persistence: capacity, contents, door state, id continuity, unknown pieces;
- storage transfers, capacity and filters;
- crop growth needing water, rain, stages, reverting soil, can charge, harvest (immature, full bag, regrow, double), farm persistence;
- fishing loot rules;
- production: fuel, queue, cancel, collect, output-full stall, persistence, refunds;
- durability and tiers, buffs (refresh, group, expiry, save, cap), survival;
- WorldSimulation time advance;
- v2→v3 migration, idempotency and sanitising.

**What the Phase 3 demo shortcuts (printed as `note` lines in its log):**
- materials are topped up instead of several minutes of gathering;
- the random bite wait is skipped with `force_bite()` (casting, hooking and reeling are real);
- mine enemies are removed for a deterministic run;
- smelting and crop growth after the first night use `advance_hours`, the same path as sleeping.

Everything else goes through the real input and interaction paths:
- build mode and confirm;
- the hotbar's Use for hoe, seeds, can, rod and food;
- Interact for the seed box, mine entrance and exit, bed, and harvest.

Bugs found and fixed by these runs:
- Large chests reloaded with 12 slots (container created before its record existed).
- A hotbar-less inventory saved `selected` as 0 and loaded it as -1.
- The Phase 2 chest-and-campfire placement had to move into build mode.
- `_apply_lights` read `global_position` before the node was in the tree.
- The mine was rendered black by height fog, and the camera-side rock hid the player.
- Grass covered tilled soil.
- The mine entrance overlapped the pond.
- Touch had no way to open build mode.

## Performance (llvmpipe; draw calls are meaningful, FPS is not)
| View | Draw calls |
|---|---|
| Spawn | 154–160 (Phase 2: 148–154) |
| Cottage | 223 (Phase 2: 187–217) |
| Built home: house, bed, chest, 5 stations, farm | **261** (359 before per-piece mesh merging) |
| The Old Mine | 64–84 |
| 16-enemy crowd, High / Medium | 242 / 193 |

See `MOBILE_OPTIMIZATION.md` for what keeps the systems cheap and what is still open.

## Known limitations
- **No device testing.** Touch building and fishing ergonomics, frame time and thermals are unverified.
- **Over the draw-call budget** at the cottage (an older issue) and at a fully built home.
- **No tool-repair UI.** Broken tools must be re-crafted, although the logic exists.
- **Stairs and upper floors.** Stairs are steep (about 34° ramp), and the demo does not cover upper floors.
- **No dedicated Phase 3 audio.** Rain and actions reuse existing sounds or are silent.
- **Rough placeholder art.** Some icons (roofs, foods) are rough, and buildings are textured boxes.
- **Visual review covered only the Phase 3 demo screenshots, on llvmpipe.** Weather and night lighting on real GPUs were not reviewed.
- **The mine is a single level.** Buildings are never damaged by anything yet. There are no NPCs or economy.

## Missing assets
- Audio: hoe, watering, cast, reel, splash/catch, sizzle, furnace, door, bed, rain loop, thunder, mine ambience.
- Art: better roof, thatch and food icons; a fish silhouette and catch animation; crop dry/wilt states; watering FX; station working FX (smoke, glow).

## Deferred tasks
Everything in `REFINEMENT_BACKLOG.md`. The P1 items are:
- device profiling;
- the tool-repair UI;
- touch drag-to-aim for building;
- per-house mesh merging.

## Extending
See `docs/guides/HOW_TO_ADD_CONTENT.md` (buildables, crops, fish and zones, recipes, stations, time-based systems, mine levels) and the per-system docs listed in the README.

## Phase 4 recommendations
1. **Device pass first.** Profile Medium on 2–3 Android phones. Tune the build and fishing touch controls. Add a shader prewarm.
2. **Rendering budget.** Merge built houses per cell, batch resource nodes, and add per-instance uniforms for enemies.
3. **People and economy.** NPC schedules (WorldSimulation and WorldTime are ready), shops, crop and fish values (`value` fields already exist) and quests.
4. **Depth.** More mine levels with ore by depth, fertiliser and seasons (`seasons` is already on CropDefinition), building upgrades, and optional raids that use `damage()`/repair.
5. **Audio pass.** Synthesise the missing Phase 3 sounds and a rain loop.
