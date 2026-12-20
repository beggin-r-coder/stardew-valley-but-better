# Phase 5 • Southreach field report

The [starting branch](PHASE_5_AUDIT.md) contained Phase 4. This pass adds a playable expedition from the home clearing to a generated southern frontier. It covers the core exploration loop. The checks below cover the connected journey and selected stress conditions. Device performance remains unverified.

## Play

Choose New Journey, enter a seed and select a width. Walk south past the lantern near x=0. Follow the road from Greenwatch to Rimehold, trade during daylight, fish at the river or take a side road to look for caches. Paired pillars mark cavern entrances. Use the ladder to return. Open the journal with L and select Atlas to pin a destination or travel back to the clearing when safe.

[Mirrorwater Tarn](screenshots/phase5/lake.png) · [Home](screenshots/phase5/home.png) · [Rimehold](screenshots/phase5/post.png) · [Cavern](screenshots/phase5/cavern.png) · [Atlas](screenshots/phase5/atlas.png)

![Wayfarer directional sprite preview](screenshots/phase5/wayfarer.png)

## Implementation and extension guide

- [Architecture](OPEN_WORLD_ARCHITECTURE.md) and [generation](WORLD_GENERATION.md). Game keeps the authored hub and adds a continuous surface south of z=38. In scripts/frontier/geography.gd the seed and global coordinates determine the terrain. The square is 512, 1024 or 2048 metres wide. Old saves without frontier data start at 512 with seed 1729.
- [Streaming](CHUNK_STREAMING.md) and [simulation](REGION_SIMULATION.md). scripts/frontier/frontier.gd schedules 32 m cells, with up to two generation jobs and a target of nine cells on Low or 25 otherwise. Workers return data. Scene and physics integration run on the main thread. Web uses synchronous prefetch. Physical buildings now stream by anchor cell. Their records, farm data, storage and production share the original clock.
- [Terrain](TERRAIN_GENERATION.md), [water](WATER_AND_HYDROLOGY.md), [roads](ROAD_GENERATION.md), [vegetation](VEGETATION_GENERATION.md) and [seven biomes](BIOME_SYSTEM.md). See the frontier and cascade shaders, PropBatch and WeatherSystem for materials, instancing and regional conditions.
- [Posts](SETTLEMENT_GENERATION.md), [trade and contracts](REGIONAL_ECONOMY.md), [encounters and loot](POINTS_OF_INTEREST.md), [caves](UNDERGROUND_REGIONS.md) and [travel](WORLD_MAP.md). Wayhouse draws stalls. TrailMap shows discovered cells. MineArea builds six-room caverns from seeded passages. Civilization and the guild contract pool connect regional visits to the hub.
- [Persistence](WORLD_PERSISTENCE.md) and [save format](SAVE_FORMAT.md). SaveService validates the frontier block and region manifest. Discovery and travel stay in the slot. Depleted deposits, claims, encounter cooldowns and merchant changes live in hashed region files. Keep existing IDs stable when adding content.
- [Art](ASSET_MANIFEST.md). The player and NPC generators in tools/art and five character atlases changed together. The reference guided the Wayfarer's hair silhouette, eyes, red scarf, travel pack and lantern. The rig preserves directional animation. Villager roles have distinct palettes and headgear.

## Generator 2 changes

- New journeys have an ID, name, timestamp, challenge, survival setting and seed. Existing worlds keep their original generator. The shore, river, lakes, ridge and roads share a world coordinate system. Each climate gets a trading post.
- Seven BiomeDefinition resources supply regional content. Eleven landmark templates include a one-time courier cache. Five new enemy variants use the existing animated rigs. Six ambient wildlife species have small pixel sprites and local movement.
- The guild guide and broker follow separate schedules. Stock and demand persist per post and for the provisioner. Rain reaches a distant farm according to its local climate. New regional surveys use the original guild service.
- The Atlas supports zoom, panning, centering, pins, landmark details and regional survey markers. The minimap can be hidden. The F3 inspector adds cell reloads, biome searches, stress travel, state counters and PNG export in debug builds.
- The streamer stages terrain, water, population and decoration. Coarse terrain preserves border vertices. Building views stream separately from their contents, and constructed footprints mask generated foliage.
- Changes span scripts/frontier, core, civilization, construction, farming, enemies, survival, interaction, saving, UI and world scripts, data/biomes, data/landmarks, data/enemies, test fixtures, the frontier probe and these guides.

## Verification

Use disposable data directories. The probe starts a new game, replaces saves, changes settings and deliberately corrupts a test region file to exercise backup recovery. Run from an imported checkout with Godot 4.7.2 on Linux.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless res://tests/run_tests.tscn
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/frontier_probe.tscn -- --stress
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/frontier_probe.tscn -- --walk
XDG_DATA_HOME="$(mktemp -d)" godot --fixed-fps 30 res://tests/smoke/frontier_probe.tscn -- --shots
```

The unit suite reported 1,066 passed and zero failed. Earlier shutdown warnings led to cleanup of orphaned CharacterStats fixtures and audio playback. The final run exited cleanly. Corruption tests intentionally trigger backup warnings.

The frontier probe reported zero errors. It exercised seeds 47, 1 and 9281 at widths 512, 1024 and 2048 for settlement distribution and selected cave and crossing checks. It compared generated cells in different orders and verified shared vertices. The seed 47 playthrough used Willowbrook registration, a regional contract, the south pass, planting, construction, trade, an offscreen production queue, a crystal deposit, underground reload, repeated cave exits, a cache claim, Atlas centering, restored pins, fast travel, physical chest reactivation, merchant stock and backup recovery. The test uses game services, scripted movement, teleports and supplied materials. It does not reproduce every manual interaction in the 37-step brief.

| Linux headless measurement | Result |
| --- | --- |
| Continuous movement with input and physics on Low | 200 cell crossings, 0 errors, 115.54 s elapsed |
| Forced travel with quality changes | 256 jumps in 9.67 s, 0 errors |
| Forced jump including two process frames | 32.25 ms median, 72.83 ms p95, 119.89 ms maximum |
| 383 completed cell integrations | 5.70 ms mean, 41.55 ms maximum summed work per cell |
| Individual integration stages | 1.19 ms mean, 32.08 ms maximum |
| Godot static allocation sampled every 32 jumps | 209.9 to 212.2 MiB, 209.3 MiB at completion |

The movement run used accelerated walking at 18 m/s and repeated reversals on the main road. It preceded the last change to rare biome placement and encounter timers. Jump times include cold generation and scheduling. These figures are not displayed frame times. Static allocation is neither process RSS nor GPU memory. Linux Mesa llvmpipe rendered the screenshots in a separate passing run.

## Limits and Phase 6 recommendations

1. Individual stages still exceed the soft integration target. Profile Android hardware and Web with production exports, monitor GPU time and test long sessions. Phone touch, suspension, browser fallback and 30/60 FPS goals remain unverified.
2. Regional variants share combat archetypes, settlement art and cave kits. The posts are smaller than Willowbrook. Expand occupations, animation sets and underground tiles before adding boss encounters. The sealed vault is scenery.
3. Local collision steering and logical trade routes do not provide general long-distance NPC pathfinding. Hydrology uses carved channels and lake basins. Cross-platform determinism and extreme farm sizes need further testing.
4. Save loading verifies every referenced file and defers decoding until a region is needed. Profile this cost on slow storage. Preserve the .json.regions directory alongside the slot and backup. See the [refinement backlog](REFINEMENT_BACKLOG.md).

## Windstep regression check

From an imported checkout on Linux use a disposable data directory. The probe starts a new game with seed 47.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/wind_probe.tscn
```

This checks movement from spawn, dodge recovery with and without steering, two road pickups, braking, expiry, wet terrain coverage in both river columns, fishing and ground effects. For visual inspection, replace `--headless` with `--rendering-method gl_compatibility --resolution 1280x720` and append `-- --shots`. That mode writes the clearing, road, river, lake, highlands and running HUD to `/tmp/wind_*.png`.

Wisps recharge after 14 seconds in a loaded cell. Their cooldown and the active chain are temporary. Leaving a cell until it streams out resets its wisps. The chain lasts 3.35 seconds per pickup. Moving through an ordinary roll gives 1.12 seconds of acceleration without adding invulnerability. An attack, hit or teleport clears the boost.

## Petal Trail verification

Run from the project root after Godot import. Use a temporary save directory because the probe starts a new game and writes a save.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/grove_probe.tscn
```

The probe checks tree dimensions and mesh reuse, visits all three sites, collects with idle and dodge, retries a claimed reward and reloads the fox unlock. The existing frontier discovery dictionary stores keys petal_0 through petal_2. Older saves start with no petals.

With a display, omit `--headless` and append `-- --shots` to capture the world with the HUD hidden in /tmp/grove_*.png. The capture route stages the completed reward for the last image. Add `--town` after `--shots` to skip the first four views.

## Morning clearing

The camera now uses a continuous 12 m field height at default zoom and a 25.5° pitch. Crown surfaces use eight triangles per spray, down from 32. The High preset uses a 2048-square directional shadow atlas and a 44 m shadow range. Ultra retains the long-range shadows. The grove smoke test also checks a daylight butterfly approach, night reset and meadow sound loading.

For a short opening-scene comparison with a display, run the following after importing. The probe measures 12 rendered frames at 11 am, then takes a second shot at 08:51 with the transient arrival messages hidden. The latter is the README image.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --audio-driver Dummy --rendering-method gl_compatibility --fixed-fps 30 --resolution 1280x720 res://tests/smoke/grove_probe.tscn -- --shots --bench
```

On Mesa llvmpipe at 1280 × 720 the previous commit submitted 172,984 primitives in 252 draws. The revised scene submitted 149,894 in 275 draws. Timings varied between runs. These counts describe the opening view and do not predict frame rates on a GPU or phone.

## Clearing seam and game feel

**Seam.** New journeys use generator 3, which raises the gate rows to the clearing and its backdrop hills. This closes the gap west and east of the pass where the sky showed through. The first 34 m of the frontier also take on the clearing's woodland floor and light through a dithered band, and clearing trees carry over and thin out across the first 46 m. Older journeys keep their terrain but get the new shading and trees. See [Terrain](TERRAIN_GENERATION.md).

Pass: [before](screenshots/phase5/seam_pass_before.png) · [after](screenshots/phase5/seam_pass_after.png). West hills: [before](screenshots/phase5/seam_hills_before.png) · [after](screenshots/phase5/seam_hills_after.png). Captured with llvmpipe. To capture the seam with a display:

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 res://tests/smoke/seam_probe.tscn -- --out=/tmp
```

**Feel.** These changes are cosmetic only and leave gameplay values untouched.

- `MovementFeel` drives a damped squash-and-stretch spring on the player's VisualRoot:
  - a stretch, dust and a swish when a run starts
  - a lean, dust and a lower swish on quick reversals
  - a squash, dust and a thud scaled by fall speed on landings
  - a slow breath when standing still
- Pickups, harvests and crop collection climb a pentatonic scale of soft bells (`Sound.play_chain`). The scale resets after 1.6 s without a pickup.
- Each strike on a tree or rock lands slightly higher in pitch. The final strike adds a deep knock, a 45 ms hitstop and a light camera nudge.
- Harvests within nine seconds of each other build a *Rhythm* streak with a popup. Every fifth harvest adds a ring and a bell. The streak does not change yields or XP.
- tools/audio/feel.py synthesises the new sounds: chime, land, swish and fell.

This was tuned on Linux with llvmpipe and has not been played on a phone. Judge the spring strength and sound levels by hand. The constants are at the top of scripts/player/movement_feel.gd, and the volume of each sound is in Sound.EVENTS.

## Regional threats, caves and the sealed vault

**Regional traits.** The five regional enemy variants keep their archetype AI and add one behaviour each. Traits are a new field on EnemyDefinition (`traits`, `size`, `boss`, `summons`).

| Enemy | Region | Trait |
|---|---|---|
| Rime warden | Frostpeak | `chill`: hits apply *Chilled* (−35 % speed, 3.5 s) |
| Bog lantern | Mistfen | `split`: bursts into two small offspring; `glow` |
| Dune tusk | Sunscar | `double_charge`: a second charge follows the first quickly |
| Tide pearl | Silvercoast | `shell`: takes 30 % damage unless stunned or recovering |
| Star wisp | Astral grove | `blink`: teleports away after a blast; `glow` |

**Cave variety.** Journeys on generator 3 or later dress each cavern by biome: iron and the odd crystal in Frostpeak, rubble in Sunscar, flooded pools in Mistfen, tide pools in Silvercoast and crystal light in the Astral Grove. A feature is kept only if every floor tile stays reachable. Rock and floor take a per-biome tint. Older journeys keep their caves.

**The sealed vault.** Offering 3 spirit essence at a seal opens a stair to a 25 × 19 pillared hall. The Vault Warden is a large boar-type boss (520 HP) that double-charges and calls in spirits and slimes at two and one thirds health. A boss bar tracks it. Stun it by baiting its charge into a pillar. The first win grants a spirit charm, iron, crystal and 150 XP; the warden stays defeated and the hall can be revisited. Saving inside the vault reloads inside it.

Door: [sealed](screenshots/phase5/vault_door_sealed.png). Hall: [fight](screenshots/phase5/vault_arena.png). Captured with llvmpipe; the hall is lit by one light and four torches because mobile renderers limit lights per mesh. Difficulty and lighting have not been tried on a phone.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/vault_probe.tscn
```

Add `-- --shots=DIR` and drop `--headless` to capture screenshots.

## Long-term goals

**Collection log** (Journal → Collection). The log fills itself from play:

| Category | Entries | Counted when |
|---|---|---|
| Creatures | 9 | the player defeats one (kills by guards or the world don't count) |
| Fish | 6 | one is caught or held |
| Places | 31 | a start-area site, Willowbrook, the Old Mine, each Southreach region, each landmark type, a travel post, a cavern shaft, the tarn or the vault hall is found |
| Items | every other item | it is in the bag |

Each category pays out at 25, 50, 75 and 100 %: gold and XP first, then potions, meals or materials, and a spirit charm, iron or crystal at 100 %. Each milestone is paid once and survives a reload. Unfound entries show as `???`, with a silhouette for items and fish. Older saves are filled in on load from their first-kill and discovery records, frontier relic cells and the bag. Fish caught before this update can't be recovered unless one is in the bag.

**Guild goals.** The daily board gains regional hunts and explore targets as the guild rank rises. A weekly commission with three parts and a larger reward is posted each week. See [Adventurers' Guild](ADVENTURER_GUILD.md).

**Tool upgrades.** Copper and iron hoes and watering cans are forged at the anvil. Copper covers a row of three tiles and iron a 3 × 3 patch. The cans hold 25 and 50 waterings. See [Farming](FARMING_SYSTEM.md).

Journal: [collection](screenshots/phase5/goals_collection.png). Board: [weekly commission](screenshots/phase5/goals_board.png). Captured with llvmpipe.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/goals_probe.tscn
```

The probe checks the catalog, milestone payment and its once-only rule, backfill, the weekly commission's determinism, progress, claim and rollover, the regional targets, tilling and watering patterns, and a save and reload. Add `-- --shots=DIR` and drop `--headless` to capture the journal and board. Reward sizes are first guesses and have not been balanced through play.

## Living world

**Seasons.** Four 7-day seasons, from `world_time.day` (`scripts/world/seasons.gd`). The HUD clock reads "Spring 3 · 09:40" (and adds the year after the first). A banner announces each new season.

| | Crops | Weather | Look |
|---|---|---|---|
| Spring | most crops sown | more rain | as painted |
| Summer | tomatoes, wheat, potatoes | clearer, little fog | deeper green |
| Autumn | wheat, root crops | fog | canopies gold, orange and rust; grass olive |
| Winter | turnip, carrot, herb; other crops grow at half speed | rain falls as snow (except in the desert) | snow on grass and the lit side of leaves; more leaves fall in autumn, few in winter |

The look comes from two shader globals, `season_grade` and `season_snow`, in `assets/shaders/season.gdshaderinc`. Terrain, frontier ground, grass blades, grove trees and every foliage sprite read them. Only green pixels change, so paths, sand, rock, water, bark and characters keep their colours. A new season eases in over 6 seconds; loading a save jumps straight to it. Baked forest MultiMeshes are flagged `seasonal` at start-up and every PixelProps material carries the flag. The extra cost is a branch and a few ALU operations per foliage pixel. No new textures, draw calls or nodes are added. It has not been measured on a phone.

**Travellers.** Each day three strangers (pilgrim, peddler, herbalist, prospector, minstrel, ranger) set out from trading posts the player has found and walk the road to a neighbouring post (`scripts/frontier/travellers.gd`):

- **Schedule.** They wait by the origin post, leave between 06:00 and 10:00, take 4½ hours per leg, rest at the destination and are gone after 21:00. Like the supply caravan, their position is a function of the day and hour, so nothing runs while they are out of sight.
- **Talking.** The first talk gives a greeting and a rumour. Rumours point at something real near their road: the nearest unvisited landmark, an undiscovered post, or the turning season.
- **Requests.** Four in five carry a request, such as "Could you spare 2 Copper Ingot? I'll pay 60 gold." Talking again with the goods in the bag hands them over for the gold and 2 Willowbrook reputation.
- **Saving.** The day's roster and who was met or helped are saved with the frontier.
- **Looks.** Travellers reuse Willowbrook body sprites with re-dyed clothes.

The existing supply caravan is unchanged.

Screenshots: [frontier seasons](screenshots/phase5/seasons_frontier.png), [clearing seasons](screenshots/phase5/seasons_clearing.png), [a traveller on the road](screenshots/phase5/traveller_road.png). Captured with llvmpipe.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --fixed-fps 30 res://tests/smoke/world_probe.tscn
```

The probe checks:

- the calendar and labels;
- crop refusal and summer planting;
- halved winter growth and the frost note;
- snow naming and the shift of autumn weather odds;
- the HUD clock;
- grades for each season and foliage flagging;
- traveller roster determinism, roads, schedule and spawning;
- the first talk, a request, the paid hand-over, rumours, compass words and a save round trip.

Add `-- --shots=DIR` and drop `--headless` to capture each season and a traveller. Season length, growth penalty, rewards and how often travellers turn up are first guesses. They have not been tuned through play.

## Streaming and loading performance

A new probe, `tests/smoke/stream_probe.tscn`, sprints through Southreach and times each frame by part. It found that most of the cost of moving through new areas was not terrain loading:

- **Enemies.** Enemies near the road cost about 3 ms of a 5 ms frame. They now update at half rate beyond 16 m, skip sliding while at rest, share one crowd snapshot per tick and probe for obstacles less often. See [Enemy AI](ENEMY_AI.md).
- **Tree meshes.** The first build of a procedural tree caused a 20 ms spike. Trees now bake on a worker thread before their cell commits them.
- **Stages.** Structures (posts, landmarks, encounters) build in their own stage. The scheduler only starts another stage in the same frame if its usual cost fits the budget.

While sprinting, the median frame fell from about 5 ms to about 3.4 ms, and the worst streaming stage from 20 ms to 5–7 ms. Streaming stayed ahead of the player even at 18.7 m/s on Low. Figures and the probe options are in [Chunk streaming](CHUNK_STREAMING.md).

All timings are headless CPU measurements in a 4-core x86 container. No GPU, phone or web build was measured.

## Cleanups

- **Backdrop trees.** The 1,400 flat tree cards around the clearing are replaced at start-up by the same 3D grove trees as the playable woods. Low quality keeps the cards. `tests/smoke/backdrop_probe.tscn` checks this; it needs a display.
- **Large worlds.** `tests/smoke/longrun_probe.tscn` sprints the roads of 1024 m and 2048 m worlds. Three laps of the 2048 m world covered 22.4 km with no blockages, no orphan nodes, steady memory after the first lap and a working far-corner save. See [Chunk streaming](CHUNK_STREAMING.md).
