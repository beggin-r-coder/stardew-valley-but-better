# Phase 1 Report — Verdant Wilds vertical slice

## Summary

Phase 1 is a playable HD-2D slice in Godot 4.7:

- one handcrafted region, *The Verdant Wilds* (about 84 × 76 m);
- an 8-direction chibi pixel-art wayfarer generated from the DashPanda reference sheet;
- gathering, a 24-slot inventory with a hotbar, data-driven crafting with stations and tool gating, placing a campfire;
- a day/night cycle, atmosphere, versioned saves, menus over the live world, touch controls, quality presets, and debug and performance tools.

## Features delivered

| Area | Status | Notes |
|---|---|---|
| 3D world + fixed-yaw camera (Phase 1: orthographic 40°; now a low 22° perspective view) | ✅ | Integer pixel scale, texel snapping, dead zone, look-ahead, 3 zoom levels, region bounds |
| Player: CharacterBody3D + Sprite3D, 8 dirs | ✅ | Idle / walk / run / gather / interact; direction hysteresis; mirroring fallback |
| Movement | ✅ | Camera-relative, analogue, acceleration and deceleration, sprint drains stamina, exhaustion lockout, regen |
| FSM | ✅ | Idle, Walk, Run, Gather, Interact, Disabled |
| Region | ✅ | Spawn clearing, forest, shallow river + bridge, rocky plateau and ramp, abandoned camp, ruins, mysterious sealed east gate, ridge lookout, cottage with crafting shelter |
| Atmosphere | ✅ | Per-pixel terrain relief from height maps, baked ambient occlusion, drifting cloud shadows, aerial haze and vignette; wind sway in the sprite shader, water flow, foam and sparkle, dust, leaves, night-only fireflies, height fog, animated campfire with light, sparks and crackle, ambient loops (river, forest) |
| Day/night | ✅ | Morning, afternoon, sunset and night keyframes; debug time presets; static-lighting option |
| Gathering | ✅ | Wood, stone, fiber, herbs, berries. Config per `ResourceNodeData`. Tool requirement or bonus. Respawn. Rewards are atomic, and nothing is lost on a full inventory. Moving cancels gathering |
| Inventory | ✅ | 24 slots, 6-slot hotbar, stacking, swap and merge, drag and drop, assign and use, consumables, placeables |
| Crafting | ✅ | Recipes: planks, rope, campfire kit, stone axe, stone pickaxe. Station filter (workbench). Atomic transaction. The axe unlocks large logs and young trees |
| UI | ✅ | HUD, inventory, crafting, main menu over the live world, pause, settings (graphics, audio, controls), dialogs, notifications, theme resource |
| Lighting / post | ✅ | Directional sun with shadows, wrap lighting on sprites, glow, fog, colour adjustment; Low, Medium, High and Ultra presets |
| Audio | ✅ | Buses Master, Music, Ambience, SFX, UI; event-based SFX with pitch variation; music; positional loops |
| Save / load | ✅ | Versioned JSON, tmp → verify → .bak rotation, corruption fallback to backup, validation and migration hook, autosave, save on background or close |
| Touch | ✅ | Dynamic joystick, 5 buttons, multi-touch, safe area, desktop override |
| Debug tools (debug builds only) | ✅ | Give resources and tools, clear inventory, teleport, time of day, pause time, quality cycle, perf overlay, static light, reset nodes, interaction ranges, save round-trip test |
| Performance overlay | ✅ | FPS, avg and worst ms, draw calls, objects, primitives, nodes, memory, VRAM, preset |
| Tests | ✅ | Unit tests plus an end-to-end smoke test (below) |

## Project structure

```
assets/       generated art, audio, shaders, UI theme
data/         items/ recipes/ world/resource_nodes/ (.tres)
scenes/       core/game.tscn, player/, camera/, world/{regions,resources,structures,vegetation}
scripts/      audio/ camera/ core/ crafting/ interaction/ inventory/ player/ saving/ ui/ world/
tests/        run_tests.tscn (unit), smoke/smoke_runner.tscn (end-to-end)
tools/        art/ audio/ (Python generators), build/ (Godot data/theme/region builders)
docs/         this report, architecture, art, pipeline, mobile, screenshots/
```

## Screenshots

All screenshots were captured by the smoke test from the running game.

| | |
|---|---|
| ![](screenshots/01_main_menu.png) Main menu over the live world | ![](screenshots/02_spawn_morning.png) Spawn clearing, morning |
| ![](screenshots/04_gathered.png) Gathering branches | ![](screenshots/05_crafting_panel.png) Workbench crafting |
| ![](screenshots/06_inventory_panel.png) Inventory | ![](screenshots/07_camp_sunset.png) Abandoned camp, sunset (dithered occlusion reveal) |
| ![](screenshots/08_camp_night.png) Camp at night | ![](screenshots/09_bridge_noon.png) River and bridge |
| ![](screenshots/10_ruins.png) Ruins | ![](screenshots/11_cottage.png) Cottage and crafting shelter |
| ![](screenshots/12_lookout.png) Forest edge near the lookout | ![](screenshots/14_touch_controls.png) Touch controls (forced on desktop) and a placed campfire |
| ![](screenshots/18_woods_gust.png) Pixel-art woods and forest floor during a wind gust | ![](screenshots/19_footstep_dust_and_splash.png) Footstep dust on the path, splash and ripples in the shallows |
| ![](screenshots/13b_settings.png) Settings | ![](screenshots/15_sign_dialog.png) Readable sign |
| ![](screenshots/20_wide_view.png) Low perspective camera, widest zoom | ![](screenshots/21_backdrop_east.png) East edge: backdrop hills and forest beyond the map |

Character sheet: [images/character_sheet.png](images/character_sheet.png)

## Test results

These are actual runs on this branch.

**Unit tests** (`godot --headless --path . res://tests/run_tests.tscn`): **66 assertions passed, 0 failed** across 22 test functions. They cover:

- inventory add and stack, overflow into new slots, full inventory, atomic add, removal across stacks (and insufficient removal as a no-op), move/swap/merge, hotbar auto-assign and follow, tools;
- crafting success, missing ingredients, no space (ingredients kept), station requirement, consuming ingredients to free a slot for the output;
- inventory serialization round trip, ignoring unknown and bad values;
- save round trip with backup rotation, corrupted save rejected or recovered, save validation;
- direction hysteresis;
- world-time wrap and phases.

The `SaveService` warnings printed during the run are expected: those tests deliberately corrupt files.

**End-to-end smoke test** (`tests/smoke/smoke_runner.tscn` under Xvfb): **21 checks passed, 0 failed**. The run:

1. boots into the menu and starts a new game;
2. walks with the move action and sprints;
3. gathers wood and stone; a large log is blocked without an axe;
4. crafts the axe at the workbench, which unlocks the log;
5. places the campfire kit;
6. saves, then loads, restoring inventory, position and the placed object, with gathered node state in the save;
7. pauses;
8. moves with the touch joystick and releases cleanly;
9. reads a sign with the touch interact button, then closes the dialog and gets control back.

**Static check** (`tools/build/check_scripts.sh`): all scripts parse with no errors.

## Measured performance

See [MOBILE_OPTIMIZATION.md](MOBILE_OPTIMIZATION.md):

- 63–111 draw calls, ≤ 244 visible objects, about 55k primitives, about 2.2k nodes.
- FPS was only measured on a CPU software rasterizer (llvmpipe: 19–30 fps), which says nothing about real GPUs.

## Known limitations (honest list)

- **Not tested on Android hardware**, and no APK was exported in this environment. Touch was tested only with synthetic touch events and with the desktop override. A physical controller was not tested; only the InputMap bindings are defined.
- **Audio was not listened to.** The container had no audio device (dummy driver). The sounds are synthesized and wired to the correct buses and events, but they need an ear-check and mixing pass.
- **First-view shader compilation hitches** on llvmpipe; one frame dropped to about 1 fps on the first gameplay frame. A shader prewarm step during the main menu is recommended.
- Cliff rock texturing can look streaky on the steepest plateau slopes (the projection is planar, not triplanar).
- The character is generated, not hand-drawn. It matches the reference's design, but small details (exact spike shapes, eye size) are approximations. Hand-drawn frames can replace them (see ASSET_PIPELINE.md).
- Equipped tools aren't drawn in the character's hands. The equipment layer hooks exist in `AnimationController`, but there is no tool art yet.
- One save slot. Settings persist separately in `settings.cfg`.
- Crafting timers run in the UI. The world keeps running while crafting, which is intentional but should be revisited.
- Drag and drop in the inventory was implemented but only exercised through the API in tests, not with real mouse drags.
- The generated region scene is large (1780 nodes). Hand edits in the editor are fine, but re-running the builder overwrites them.

## Replacing or adding assets

See [ASSET_PIPELINE.md](ASSET_PIPELINE.md) ("Replacing with hand-drawn art") and the "Extending" section of [ARCHITECTURE.md](ARCHITECTURE.md). In short:

- keep file names, frame sizes and anchors (96×96, feet at 48,90; 48 px/m), or update `props.json` / `player_animations.json`;
- items, recipes and nodes are plain `.tres` resources.

## Phase 2 recommendations

1. **Device validation first.** Export an APK and profile Medium/Low on 2–3 devices. Add a shader prewarm and pipeline cache warm-up. Tune touch sizes on real screens.
2. **Tool visuals and feedback.** Draw the axe and pickaxe in the gather frames using equipment layers, add hit-stop and screen shake, and give each node type its own particles.
3. **Content authoring.** Move the region from the procedural builder to editor-authored scenes, or a builder plus a "do not overwrite" layer. Add a second region behind the Eastern Gate.
4. **Building system.** Grow placement into a grid or free placement with a preview ghost and rotation, and persist it per region (the save hooks already exist).
5. **Audio pass.** Mix levels, add footstep surface types (grass, dirt, wood, stone via terrain splat lookup) and an adaptive music layer for day and night.
6. **Accessibility and UX.** Text scale, remapping, colour-blind-safe UI states, and multiple save slots with thumbnails.
7. **CI.** Run the unit and smoke tests headless on every push, with an artifact diff of the screenshots.
