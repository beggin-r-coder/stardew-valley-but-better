# Phase 5 • Southreach field report

The [starting branch](PHASE_5_AUDIT.md) contained Phase 4. This pass adds a playable expedition from the home clearing to a generated southern frontier. It covers the core exploration loop. The larger simulation, content and device targets in the brief remain partially implemented.

## Play

Choose New Journey, enter a seed and select a width. Walk south past the lantern near x=0. Follow the road from Greenwatch to Rimehold, trade during daylight, fish at the river or take a side road to look for caches. Paired pillars mark cavern entrances. Use the ladder to return. Open the journal with L and select Atlas to pin a destination or travel back to the clearing when safe.

[Home](screenshots/phase5/home.png) · [Rimehold](screenshots/phase5/post.png) · [Cavern](screenshots/phase5/cavern.png) · [Atlas](screenshots/phase5/atlas.png)

![Wayfarer directional sprite preview](screenshots/phase5/wayfarer.png)

## Implementation and extension guide

- [Architecture](OPEN_WORLD_ARCHITECTURE.md) and [generation](WORLD_GENERATION.md). Game keeps the authored hub and adds a continuous surface south of z=38. In scripts/frontier/geography.gd the seed and global coordinates determine the terrain. The square is 512, 1024 or 2048 metres wide. Old saves without frontier data start at 512 with seed 1729.
- [Streaming](CHUNK_STREAMING.md) and [simulation](REGION_SIMULATION.md). scripts/frontier/frontier.gd schedules 32 m cells, with up to two generation jobs and a target of nine cells on Low or 25 otherwise. Workers return data. Scene and physics integration run on the main thread. Web uses synchronous prefetch. Farms, storage, buildings and production stay resident and share the original clock.
- [Terrain](TERRAIN_GENERATION.md), [water](WATER_AND_HYDROLOGY.md), [roads](ROAD_GENERATION.md), [vegetation](VEGETATION_GENERATION.md) and [seven biomes](BIOME_SYSTEM.md). See the frontier and cascade shaders, PropBatch and WeatherSystem for materials, instancing and regional conditions.
- [Posts](SETTLEMENT_GENERATION.md), [trade and contracts](REGIONAL_ECONOMY.md), [encounters and loot](POINTS_OF_INTEREST.md), [caves](UNDERGROUND_REGIONS.md) and [travel](WORLD_MAP.md). Wayhouse draws stalls. TrailMap shows discovered cells. MineArea builds seeded passages. Civilization and the guild contract pool connect regional visits to the hub.
- [Persistence](WORLD_PERSISTENCE.md) and [save format](SAVE_FORMAT.md). SaveService validates an optional frontier block with discoveries, travel, depleted deposits and other changes. Keep existing IDs stable when adding content.
- [Art](ASSET_MANIFEST.md). The player and NPC generators in tools/art and five character atlases changed together. The reference guided the Wayfarer's hair silhouette, eyes, red scarf, travel pack and lantern. The rig preserves directional animation. Villager roles have distinct palettes and headgear.

## Verification

Use disposable data directories. The probe starts a new game and writes saves. Run from an imported checkout with Godot 4.7.2 on Linux.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless res://tests/run_tests.tscn
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/frontier_probe.tscn
```

The suite reported 1,066 passed and zero failed. At shutdown the unit harness reported 19 leaked ObjectDB instances and three resources in use. The final frontier probe reported zero errors and exited cleanly. Coverage included seed repeatability, cell borders, walking across the pass, post trading, cave save and return, offscreen crops and production, storage, cache and waypoint persistence, travel and repeated jumps. The screenshots came from a separate Linux software-rendered run with the probe's `-- --shots` option.

| Headless stress run | Forced jumps | Integrations | Mean | Peak | Godot static memory at sample |
| --- | --- | --- | --- | --- | --- |
| Earlier | 64 in 2.87 s | 208 | 4.68 ms | 16.87 ms | 204.7 MiB |
| Final | 64 in 2.41 s | 204 | 3.70 ms | 9.15 ms | 204.5 MiB |

Integration can exceed the soft budget. The runs have different job counts and do not establish a performance improvement. Static allocation excludes parts of process and graphics memory. No mobile, Web, GPU frame-rate or full manual acceptance run was performed.

## Remaining work and Phase 6

1. Profile real Android devices and large farms. Split expensive integrations across frames, measure peak resident memory and add distant terrain detail levels. See [mobile notes](MOBILE_OPTIMIZATION.md).
2. Stress long-lived worlds against the 4 MiB JSON limit. Add versioned cell storage, construction eviction and recovery tests before expanding the map. Farm watering still follows the shared forecast.
3. Add settlement interiors, independent economies and persistent regional populations. Existing posts share merchant stock, the caravan follows a timetable and enemies steer locally. Cross-region navigation remains open.
4. Commission distinct cave tiles, creature sets and settlement variants. Caverns still share the Old Mine base layout and regional encounters reuse enemy assets. Add Atlas zoom and complete the manual journey on touch controls. See [backlog](REFINEMENT_BACKLOG.md).
