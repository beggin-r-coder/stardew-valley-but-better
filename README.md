# Verdant Wilds — DashPanda Games (Phase 5)

## Morning in Adventurer’s Clearing

![Morning in the meadow with the gameplay HUD](docs/screenshots/phase5/meadow.png)

Stand still in daylight with ambient life enabled and watch for a golden butterfly. Head south through the wisps to play a five-note sequence, or take the west fork and follow the pink blossoms. [Listen to the footsteps, wisp chain and blossom chime](docs/audio/meadow.wav).

## Petal Trail

![Mallow and the adventurer in the clearing](docs/screenshots/phase5/grove_mallow.png)

Look for a pink flower floating beside the winged stone in Adventurer’s Clearing. Dodge through it or stand beside it for about a second and a half. Find the other two blossoms near Greenwatch and Rimehold in any order. The journal’s Atlas tracks your next clue.

Each blossom grants 25 XP and restores up to 25 stamina once. Collect all three to meet Mallow, a fox spirit who follows you and draws in road wisps from 1.8 metres away.

[Willowbrook lanes](docs/screenshots/phase5/grove_town.png) · [Greenwatch](docs/screenshots/phase5/grove_gate.png) · [Mirrorwater Tarn](docs/screenshots/phase5/grove_pond.png) · [Rimehold](docs/screenshots/phase5/grove_snow.png)

## Windstep

![The winged waystone at Adventurer’s Clearing](docs/screenshots/phase5/grove_home.png)

Head south from the clearing and follow the winged lights. Hold a movement direction through a dodge to come out running. Sprint through the next wisp before the mint bar runs out to build a chain. Each wisp restores stamina and makes sprinting cheaper. The speed bonus grows for up to five pickups. Releasing movement lets you stop immediately.

On keyboard, use **Space** to dodge and **Shift** to sprint. The same moves work with the existing controller and touch actions.

[Greenwatch road](docs/screenshots/phase5/wind_67.png) · [River shallows](docs/screenshots/phase5/wind_85.png) · [Mirrorwater Tarn](docs/screenshots/phase5/wind_127.png) · [Rimehold](docs/screenshots/phase5/wind_147.png) · [Windstep HUD](docs/screenshots/phase5/wind_run.png)

## Southreach • Phase 5

![Willowbrook shops in daylight](docs/screenshots/phase5/house_store.png)

[Thatched cottages](docs/screenshots/phase5/house_cottage.png) · [Nightfall](docs/screenshots/phase5/house_night.png) · [Greenwatch trading post](docs/screenshots/phase5/house_stall.png) · [Player-built house](docs/screenshots/phase5/house_home.png)

Name the world and choose a seed, size, difficulty and food mode below **New Journey** or continue an existing save. Walk south through the Whispering Woods near x=0. The lantern marks the pass. Follow the road through Greenwatch to Rimehold. Look for paired pillars with crystals beside the road to enter the caverns.

Press **M** for the field map, or **L → Atlas**. Zoom, drag to pan and tap to pin a destination. Register in Willowbrook to accept surveys from guild guides. Select an unlocked trading post to travel when safe. The performance overlay shows the seed, active cells, pending generation jobs and peak integration time.

See [implementation and test notes](docs/PHASE_5_REPORT.md) for known limits and verification instructions.


An HD-2D open-world crafting RPG vertical slice built in **Godot 4.7 (GDScript)**.
It has a real 3D world, hand-pixelled 8-direction sprite characters and props,
a low-angle 22° perspective camera with depth of field, dynamic lighting and a day/night cycle. **Android
(landscape, touch)** is the primary target; Windows/macOS (keyboard, mouse,
controller) are secondary.

**Phase 2** adds action combat (3-hit combos, heavy attacks, dodge with i-frames, hit-stop),
three enemy types with telegraphed attacks, levels 1–10, equipment, loot, seven
discoverable locations, campfire rest and checkpoints, and death and respawn. See
[PHASE_2_REPORT.md](docs/PHASE_2_REPORT.md).

**Phase 3** turns the world into a sandbox:
- grid building with a ghost preview, support rules and atomic costs;
- houses with doors, beds, a roof that fades away indoors, and chests;
- farming with 6 crops, plus fishing (6 fish in river, pond and mine-lake zones);
- cooking and smelting stations with fuel and queues, and food buffs;
- optional hunger and fatigue;
- sleep that advances the world in one simulation pass;
- weather, tool tiers and durability;
- the Old Mine.

Saves migrate to version 3. See [PHASE_3_REPORT.md](docs/PHASE_3_REPORT.md).

![Pond and fishing](docs/screenshots/phase3/p05_fishing.png)

![Crowd fight](docs/screenshots/phase2/d12_crowd.png)

![Spawn clearing](docs/screenshots/02_spawn_morning.png)

![Widest zoom: the land recedes to forested ridges beyond the map](docs/screenshots/20_wide_view.png)

## Running

1. Install Godot **4.7-stable** (standard build, not .NET).
2. Open `project.godot` (the first import takes about a minute) and press **F5**. The main scene is `scenes/core/game.tscn`.

Command line:

```bash
godot --path .
```

## Play in the browser (test build)

A Web (HTML5) build is published to GitHub Pages by
[`.github/workflows/pages.yml`](.github/workflows/pages.yml) on every push:
**https://beggin-r-coder.github.io/stardew-valley-but-better/**
(enable it once under *Settings → Pages → Source: GitHub Actions*).
Use it for quick playtests on desktop or phone; add `?debug` to the URL for the F3 debug panel.
See [WEB_BUILD.md](docs/WEB_BUILD.md).

![Web build](docs/screenshots/web_01_loader.png)

## Controls

| Action | Keyboard / mouse | Controller | Touch |
|---|---|---|---|
| Move (8-dir, analogue) | WASD / arrows | Left stick | Dynamic joystick (left half) |
| Sprint (uses stamina) | Shift | RT | Sprint button (hold) |
| Attack (tap: light combo, hold: heavy) | J / left click | X | Sword button (right thumb) |
| Dodge (i-frames, 20 stamina) | Space / K | B | Dodge button |
| Interact / gather / rest at campfire | E | A | Hand button |
| Use selected item (potion, place, equip) | Q / F | LT | Tool button |
| Bag and equipment | Tab / I | Y | Bag button |
| Crafting | C (at the workbench: recipes for that station) | – | Interact with the workbench |
| Hotbar | 1–6, mouse wheel = zoom | LB / RB | Tap hotbar slot |
| Build mode (B again or ✕ closes) | B | Back/Select | Hammer button |
| In build mode: place / rotate / cancel | Left click or J, Enter / R / Esc | X / RB / B | Panel buttons (Place, ⟳, ✕), or Sword / Use / Dodge |
| Pause | Esc | Start | Pause button |
| Debug tools / perf overlay | F3 (debug builds, or web with `?debug`) / F4 | – | – |

The debug panel (F3) can:
- spawn enemies, toggle the AI debug view (states, paths, LOD), heal and grant XP;
- (Phase 3) grant building, seed, fishing and ore kits;
- toggle free build and clear structures;
- advance time 6 h, grow or water crops, and cycle weather;
- force a fish bite, finish station queues, restore deposits, go to or leave the mine, and feed the player.

Farming, fishing, cooking and the stations are used through the hotbar (`Q`/Use) and Interact (`E`). Beds and the campfire (at night) offer Sleep.

## Tests

```bash
# Unit tests: inventory, crafting, saves (v2 + v3 migration), combat, loot, progression, plus Phase 3 construction,
# storage, farming, fishing, production/fuel, durability, buffs, survival and world simulation
godot --headless --path . res://tests/run_tests.tscn
```

```bash
# End-to-end smoke test (boots the real game, plays, saves, loads, takes screenshots)
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/smoke/smoke_runner.tscn -- --out=/tmp/shots
```

```bash
# Phase 3 demo: the 33-step loop: gather, craft, build a house (foundations, walls, door, roof, bed, chest),
# farm, fish, cook, eat, mine, smelt, upgrade a tool, sleep, harvest, save, exit, reload, verify
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/smoke/phase3_demo.tscn -- --out=/tmp/p3
```

```bash
# Phase 2 demo: gather -> craft -> chop -> mine -> sword -> slime -> boar (dodge) -> ruins -> rest -> die -> continue
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/smoke/demo_runner.tscn -- --out=/tmp/demo
```

```bash
# Interactive grass: screenshots of wind, walking through a meadow, and footprints springing back
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/visual/grass_capture.tscn -- --out=/tmp/grass
```

```bash
# Trees, ground and effects: dust on the path, splashes in the shallows, a wind gust shedding leaves
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/visual/nature_capture.tscn -- --out=/tmp/nature
```

```bash
# Camera views: every zoom level, the four map edges (backdrop must fill the distance), evening
# Optional tuning: -- --out=/tmp/views --pitch=22 --fov=30 --lead=1.0
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/visual/view_capture.tscn -- --out=/tmp/views
```

```bash
# Motion smoothness: per-frame on-screen wobble of the walking / running player (px)
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/visual/motion_probe.tscn
```

```bash
# Static check of every script
bash tools/build/check_scripts.sh
```

## Documentation

| Doc | Contents |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | Systems, scene tree, data flow, how to add items, recipes, resources and regions |
| [ART_DIRECTION.md](docs/ART_DIRECTION.md) | Visual rules: camera, texel density, palette, lighting |
| [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md) | How every asset was made, how to regenerate it or replace it with hand-drawn art |
| [MOBILE_OPTIMIZATION.md](docs/MOBILE_OPTIMIZATION.md) | Budgets, quality presets, Android export notes |
| [WEB_BUILD.md](docs/WEB_BUILD.md) | Browser test build: GitHub Pages workflow, HTML shell, local export, limitations |
| [PHASE_1_REPORT.md](docs/PHASE_1_REPORT.md) | What was built, test results, measurements, limitations, Phase 2 plan |
| [PHASE_2_AUDIT.md](docs/PHASE_2_AUDIT.md) | Project state before Phase 2: findings and fixes |
| [COMBAT_ARCHITECTURE.md](docs/COMBAT_ARCHITECTURE.md) | Attacks, weapons, hitboxes, damage, buffering, game feel |
| [ENEMY_AI.md](docs/ENEMY_AI.md) | Enemy state machine, archetypes, navigation, AI LOD, spawn zones |
| [RPG_PROGRESSION.md](docs/RPG_PROGRESSION.md) | Stats, levels, anti-farming, equipment, recipes, loot, death penalty |
| [ASSET_MANIFEST.md](docs/ASSET_MANIFEST.md) | Every asset's origin (all procedural), missing audio |
| [PHASE_2_REPORT.md](docs/PHASE_2_REPORT.md) | What was built, tests, performance, limitations, Phase 3 recommendations |
| [PHASE_3_AUDIT.md](docs/PHASE_3_AUDIT.md) | Project state before Phase 3 |
| [CONSTRUCTION_ARCHITECTURE.md](docs/CONSTRUCTION_ARCHITECTURE.md) | Buildables, records, placement and support rules, costs, demolish policy, housing |
| [FARMING_SYSTEM.md](docs/FARMING_SYSTEM.md) | Plots, water, growth, harvest, crops |
| [FISHING_SYSTEM.md](docs/FISHING_SYSTEM.md) | The fishing state, loot rules, zones |
| [PRODUCTION_SYSTEM.md](docs/PRODUCTION_SYSTEM.md) | Stations, queues, fuel, cooking, smelting, food buffs |
| [WORLD_SIMULATION.md](docs/WORLD_SIMULATION.md) | The single time source, advancing time, sleep |
| [SURVIVAL_SYSTEM.md](docs/SURVIVAL_SYSTEM.md) | Hunger, fatigue, sleep, weather, tool tiers, the mine |
| [SAVE_FORMAT.md](docs/SAVE_FORMAT.md) | Save v3 layout and the v2 → v3 migration |
| [guides/HOW_TO_ADD_CONTENT.md](docs/guides/HOW_TO_ADD_CONTENT.md) | Adding buildables, crops, fish, recipes, stations, time-based systems |
| [REFINEMENT_BACKLOG.md](docs/REFINEMENT_BACKLOG.md) | Known limitations and the prioritised refinement list |
| [PHASE_3_REPORT.md](docs/PHASE_3_REPORT.md) | What was built, tests, performance, limitations, Phase 4 recommendations |

## Asset origin

Every asset was created for this project. There is no third-party art, audio or fonts beyond Godot's built-in default font.

- **Sprites, props, textures, UI skin**: generated by the Python tools in `tools/art/`. These are an SDF-based "pixel rig" renderer with hand-set palettes.
- **Sounds and music**: synthesized by `tools/audio/audio_gen.py`.
- **Character**: modeled from DashPanda's own reference sheet: a chibi wayfarer with spiky brown hair, big eyes, red scarf, cream shirt, cross-body strap, belt pouch, baggy trousers, and a pack with bedroll, lantern and leaves.

See [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md).
