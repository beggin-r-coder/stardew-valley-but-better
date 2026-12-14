# Architecture

## Principles

- **Data-driven content.** Items, recipes and resource nodes are `Resource`s (`.tres`) in `data/`. To add content you create a resource; you don't write code.
- **One input path.** Keyboard, controller and touch all end up as InputMap actions. `TouchControls` calls `Input.parse_input_event` with `InputEventAction`. The player reads only actions.
- **Gameplay and visuals stay separate.** `Player` (a `CharacterBody3D`) owns physics and state. The sprite (`VisualRoot/Body`) is driven by `AnimationController`, and gameplay never reads sprite state.
- **Atomic transactions.** Crafting runs on an inventory snapshot and commits only on success. Gathering grants rewards with `add_item_atomic`, and a node isn't depleted when the inventory is full.
- **Plain-JSON saves.** No Object/Resource deserialization, so a save file can't inject code.

## Scene tree (runtime)

```
Game (scripts/core/game.gd, PROCESS_MODE_ALWAYS)
├── World (PAUSABLE)
│   ├── WorldEnvironment, Sun (DirectionalLight3D)
│   ├── WorldTime            hour/day clock, phases
│   ├── DayNight             sun/ambient/fog keyframes, quality → lighting
│   ├── Region (verdant_wilds.tscn, WorldRegion)
│   │   ├── Terrain (ArrayMesh + HeightMapShape3D), River, RiverBanks, WorldBounds
│   │   ├── Bridge, Cottage (+CraftingStation), AbandonedCamp (+Campfire, journal), Ruins, EasternGate
│   │   ├── Resources (ResourceNode ×N, persistent ids)
│   │   ├── Vegetation (ForestField MultiMesh chunks + VegetationBodies colliders), Decor (MultiMesh chunks), Ambience (audio emitters)
│   │   ├── Backdrop (terrain ring + MultiMesh tree chunks beyond the walkable map; no collision)
│   │   ├── Markers (Spawn, MenuCam0..4)
│   │   └── Placed (runtime: campfires the player placed)
│   ├── Player (player.tscn)
│   ├── GameCamera (low-angle perspective rig: 22° pitch, 30° FOV, zoom = dolly)
│   ├── AmbientParticles ×2 (dust motes, fireflies)
│   ├── Wind (WindSystem: gust events, `wind_gust` shader global, wind streaks)
│   ├── LeafFall (leaves shed from nearby broadleaf crowns, drift with the wind)
│   └── RiverFX (sun glints and ripple rings on the river near the camera)
├── DepthOfField (CanvasLayer 0: post pass - tilt-shift blur, light shafts, colour grade)
├── ScreenGrade (CanvasLayer 1: aerial haze + vignette)
├── HUD (CanvasLayer 10)
├── TouchControls (CanvasLayer 5)
├── Menus (CanvasLayer 20): InventoryPanel, CraftingPanel, MainMenu, PauseMenu, SettingsPanel
├── PerfOverlay (CanvasLayer 50)
└── DebugPanel (CanvasLayer 40, debug builds only)
```

Autoloads:

- `Registry`: item and recipe lookup.
- `Settings`: preferences and quality presets, saved to `user://settings.cfg`.
- `Sound`: event-based SFX pools and music.

## Modules

| Folder | Responsibility |
|---|---|
| `scripts/player/` | `Player`, `MovementController` (camera-relative 8-dir, accel/decel), `PlayerStats` (health, stamina, exhaustion), `AnimationController` + `SpriteAnimationLibrary` (8-dir atlas, mirroring, hysteresis), FSM `states/` (Idle, Walk, Run, Gather, Interact, Disabled), `PlayerAudio`, `GrassTrail` (feeds the player position and the last 4 footprints to the grass shader through the `grass_trail_0..3` shader globals; kicks up blade bits and rustles in dense grass using the baked `grass_density.res`), `GroundFX` (footfall effects and footstep sound per surface: dust on dirt, splashes and ripples in the shallows, from the baked `ground_surface.res`) |
| `scripts/interaction/` | `Interactable` base (TIMED / INSTANT, prompt, block reasons, single completion), `InteractionDetector` (distance + facing score) |
| `scripts/inventory/` | `ItemDefinition`, `ItemStack`, `Inventory` (24 slots, 6-slot hotbar mapped to slot indices, swap/merge, snapshot/commit, to/load dict) |
| `scripts/crafting/` | `CraftingRecipe`, `RecipeIngredient`, `CraftingService` (static check/craft, result codes) |
| `scripts/saving/` | `SaveService` (versioned JSON, tmp → verify → .bak rotation → rename, backup fallback, migrate hook) |
| `scripts/world/` | Resource nodes, pixel props, campfire, stations, signs, day/night, time, decor, ambience, region root; `Effects` (particle helpers), `WindSystem`, `LeafFall`, `RiverFX`, `AmbientParticles` |
| `scripts/camera/` | `GameCamera`: fixed yaw, pitch 40°, integer pixel scale, follows the interpolated target, screen-pixel snap, soft dead zone, look-ahead, zoom levels, bounds |
| `scripts/ui/` | HUD, panels, menus, touch controls, perf overlay, debug panel. UI is built in code on top of `assets/ui/theme/main_theme.tres` |
| `scripts/core/` | `Game` flow (menu → playing ↔ paused), save orchestration, autosave, placement, `Registry`, `Settings` |

## Game flow and saving

1. The game opens on `MainMenu`, drawn over the live world while the camera pans between `MenuCam*` markers.
2. **New Journey** resets the region, inventory, stats and clock. **Continue** loads the save.
3. The game saves to `user://saves/slot_1.json`:
   - autosave every 90 s while playing and not gathering or crafting;
   - from the pause menu ("Save game", "Save & main menu");
   - on window close;
   - on Android background or focus loss.

Save contents:

- `player`: position, facing, stats
- `inventory`: slots and hotbar, stored as item ids and resolved on load and clamped to the stack size
- `world_time`
- `regions.<id>`: harvest and respawn state per `persistent_id`, plus placed objects

Settings are stored separately in `settings.cfg`.

## Extending

**Add an item**

1. Add an entry to `tools/build/build_data.gd` and re-run it:
   ```bash
   godot --headless --path . --script res://tools/build/build_data.gd
   ```
   You can also create an `ItemDefinition` `.tres` in `data/items/` in the editor.
2. Set the id, name, icon (32×32 PNG in `assets/ui/icons/`), stack size and category.
3. For tools, set `tool_type` / `tool_efficiency`. For consumables, set the `restores_*` fields. For placeables, set `placeable_scene`.

`Registry` picks up the new item automatically.

**Add a recipe.** Create a `CraftingRecipe` in `data/recipes/` with ingredients, output, quantity and duration. Set `required_station` to `&""` for hand-crafting or to a station id such as `&"workbench"`.

**Add a crafting station.** Put a `CraftingStation` (Area3D) with a `station_id` anywhere in a region. `Game` connects every node in the `stations` group.

**Add a resource node type.**

1. Create a `ResourceNodeData` in `data/world/resource_nodes/` with the yield, the bonus, `required_tool`, duration, `max_harvests`, `respawn_seconds`, and the full and depleted prop ids.
2. Instance `scenes/world/resources/resource_node.tscn` in a region, assign the data and give it a unique `persistent_id`.

**Add a region.**

1. Build a scene whose root uses `WorldRegion`, with `Markers/Spawn` and optional `MenuCam*` markers. `tools/build/build_region.gd` is the reference generator; you can also hand-build the region in the editor.
2. Point `game.tscn`'s `Region` at it.
3. The low perspective camera sees 40–60 m past the player, so a region needs scenery beyond its
   walkable edge. The reference builder adds a `Backdrop` ring (terrain continued outward, rising
   into wooded ridges, the river valley carried on) and keeps the land south of the map low.
4. For draw-call cost, the builder places vegetation as `PixelProp`s (simple to reason about for
   spacing and baked AO), then `_batch_vegetation()` turns them into `ForestField` MultiMesh
   chunks and `_merge_structures()` merges each structure's plain boxes per material. A region
   built by hand in the editor can keep individual `PixelProp`s; it just costs more draws.

Saves already key region state by `region_id`.
