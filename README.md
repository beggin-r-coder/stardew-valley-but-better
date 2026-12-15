# Verdant Wilds — DashPanda Games (Phase 2)

An HD-2D open-world crafting RPG vertical slice built in **Godot 4.7 (GDScript)**.
It has a real 3D world, hand-pixelled 8-direction sprite characters and props,
a low-angle 22° perspective camera with depth of field, dynamic lighting and a day/night cycle. **Android
(landscape, touch)** is the primary target; Windows/macOS (keyboard, mouse,
controller) are secondary.

**Phase 2** adds action combat (3-hit combos, heavy attacks, dodge with i-frames, hit-stop),
three enemy types with telegraphed attacks, levels 1–10, equipment, loot, seven
discoverable locations, campfire rest and checkpoints, and death and respawn. See
[PHASE_2_REPORT.md](docs/PHASE_2_REPORT.md).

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
| Pause | Esc | Start | Pause button |
| Debug tools / perf overlay | F3 (debug builds, or web with `?debug`) / F4 | – | – |

The debug panel (F3) can spawn enemies, toggle the AI debug view (states, paths, LOD), heal and grant XP.

## Tests

```bash
# Unit tests: inventory, crafting, save/load (v2 migration), damage, hit arcs, loot, progression, equipment, storage, world time, wind
godot --headless --path . res://tests/run_tests.tscn
```

```bash
# End-to-end smoke test (boots the real game, plays, saves, loads, takes screenshots)
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://tests/smoke/smoke_runner.tscn -- --out=/tmp/shots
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

## Asset origin

Every asset was created for this project. There is no third-party art, audio or fonts beyond Godot's built-in default font.

- **Sprites, props, textures, UI skin**: generated by the Python tools in `tools/art/`. These are an SDF-based "pixel rig" renderer with hand-set palettes.
- **Sounds and music**: synthesized by `tools/audio/audio_gen.py`.
- **Character**: modeled from DashPanda's own reference sheet: a chibi wayfarer with spiky brown hair, big eyes, red scarf, cream shirt, cross-body strap, belt pouch, baggy trousers, and a pack with bedroll, lantern and leaves.

See [ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md).
