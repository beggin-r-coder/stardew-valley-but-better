# Mobile Optimization

**Target**: mid-range Android (Adreno 6xx / Mali-G7x class), landscape, 60 fps on Medium and 30 fps on Low.

> **Honesty note**: no physical Android device was available during Phase 1. All numbers below come from desktop Linux under Xvfb with **Mesa llvmpipe, a CPU software rasterizer**. Draw calls, object counts and primitive counts are hardware-independent and meaningful. The FPS numbers are not representative of any GPU.

## Measured scene cost

Measured by `tests/smoke/smoke_runner.tscn` at 1280×720 on the High preset unless noted. The low perspective camera (22° pitch) sees from a few metres in front of the player to the backdrop ridges 40–60 m away.

| View | Draw calls | Visible objects | Primitives | Nodes |
|---|---|---|---|---|
| Main menu (live world) | 102 | 249 | 110.8k | 1266 |
| Spawn clearing | 134 | 298 | 112.7k | 1269 |
| Abandoned camp, night | 149 | 301 | 111.2k | 1287 |
| Cottage | 178 | 313 | 111.5k | 1284 |
| Low preset (camp) | 74 | 208 | 96.3k | 1284 |
| Ultra preset (camp) | 102 | 236 | 102.2k | 1284 |

**Perspective camera.** Switching from the 40° orthographic view to the low perspective view
(more land in view, plus the backdrop ring) first raised the spawn view from 88 to 229 draw calls
and from 63k to 111k primitives. Three build-time batching steps brought the draws back down:

- the 371 vegetation sprites (trees, bushes, rocks, ferns) became 32 `ForestField` MultiMesh
  chunks (24 m, casters and small details separate): about 110 → 23 draws at spawn;
- the plain boxes of each structure are merged into one mesh per material (39 boxes → 8 meshes):
  the cottage view went from 221 to 168 draws;
- the backdrop (about 1,400 tree cards and the terrain ring) is 42 MultiMesh chunks plus one mesh,
  about 4 draws in a typical view. The ring adds most of the extra primitives (about 35k
  triangles; trivial for a GPU).

The cottage view (178) is still above the Phase 2 budget of 150 at High. Interactive resource
nodes (about 32 draws there) and the 16 m grass chunks (about 26) are the next candidates. Medium
(the phone default) skips grass shadows and uses a shorter shadow distance.

The grass shadows (High and Ultra) add about 8–11 draws: one shadow-pass draw per visible grass
chunk. The campfire's cubemap shadow (Ultra only) re-renders nearby geometry six times; with it on
at High, the night camp measured 197 draws, which is why it is limited to Ultra.

**Depth of field** is a full-screen pass: one texture read per pixel in the sharp band, and 8–24
reads per blurred pixel (by preset). On llvmpipe it cost about 25% of the frame at High. On a GPU
that is a small fill-rate cost, but it is the first thing to turn off on a weak phone.

These include the interactive grass (about 9,600 tufts region-wide, one draw per 16 m chunk).
Each grass pixel costs one texture fetch plus a little ALU for the bend; the quads are 16 texels
wider than the sprites to leave room for bending, and those pixels are discarded early.
Grass is **fill-rate work** on phones: `vegetation_density` (Low 0.45, Medium 0.75) is the main
lever if a device struggles. On llvmpipe the Low preset dropped from the 30 fps cap to about 21 fps
after the grass went in, but that is a CPU rasterizer and says nothing about real GPUs.

The environment effects (trees, wind, leaves, river, footsteps) added about 4–6 draw calls. The
wind streaks, leaf fall, river glints and ripples are four always-present emitters, and each
footstep spawns one or two short one-shot emitters that free themselves. Tree sway is a texture
offset in the existing sprite shader, so it costs no extra draws. The new trees are larger
sprites than the old ones, so they cover more pixels (fill rate) but add no geometry.

The terrain relief costs 4 extra texture fetches per terrain pixel for the height-map normal. Cloud shadows are a few ALU operations per lit pixel. Both are cheap on mobile GPUs, but they are fill-rate work: watch them on low-end devices. Turning off "Lighting effects" disables the clouds and the screen grade.

The budget we set for Phase 2 content is **≤ 150 draw calls, ≤ 300 visible objects, ≤ 120k primitives**.

## What keeps it cheap

- **Compatibility renderer (GLES3).** It has the broadest Android support and no Vulkan driver lottery.
- **Ground decoration:**
  - grass, flowers and pebbles share **one atlas texture**, packed at build time;
  - each 16 m chunk is a single `MultiMesh` draw;
  - the atlas UV rect is stored per instance (`INSTANCE_CUSTOM`);
  - chunks use visibility ranges and `vegetation_density`, which scales `visible_instance_count`.
- **Sprites everywhere**:
  - a prop is a single quad, so the primitive cost is negligible;
  - materials are cached per prop id (`PixelProps`) for batching;
  - the region's static vegetation and the backdrop forest are MultiMesh chunks on one shared
    atlas material; per-instance `COLOR` carries sway, wind, cut-out and tint
    (`pixel_sprite.gdshader`, `use_instance_params`);
  - shadows from sprite cards are on only for trees, structures and the player.
- **Shadows**: one directional light with orthogonal mode on Low–High, distance-limited to the visible depth (40 / 44 / 56 / 72 m by preset; the perspective camera sees farther than the old orthographic one). The atlas is 1024 / 2048 / 4096 / 8192 by preset (Ultra is capped at 4096 on phones and the web). Soft PCF filtering scales with the preset. Grass casts shadows only on High+. Only the campfire casts point-light shadows, and only on Ultra; lanterns never do.
- **Particles**: `CPUParticles3D` with small counts that scale with `particle_quality` (0 turns footstep effects off). The ambient emitters follow the camera or use emission points refreshed around it (leaf fall from nearby crowns, river glints), so a small budget covers the whole screen. One-shot effects go through `Effects.spawn`, which places the emitter before it starts emitting.
- **Collision**: a heightmap terrain plus simple primitives (cylinders and boxes).
- **Physics**: 60 Hz with interpolation. The camera and the grass/occlusion shader globals read the *interpolated* player transform, so motion stays smooth at any display refresh rate.
- **Interaction detection**: refreshes every 0.08 s instead of every frame.
- **Lighting**: static-lighting mode (Low) freezes day/night and skips per-frame lighting updates.
- **Frame cap**: 30 fps on Low to save battery and heat, 60 on Medium (mobile default), none on High and Ultra (vsync matches the display, e.g. 120 Hz).

## Phase 2: combat, enemies and living-world cost

> Same honesty note applies: **no Android device was available in Phase 2 either.** Every
> number below comes from Xvfb + Mesa llvmpipe (a CPU rasteriser) at 1280×720. Draw calls,
> object and node counts are meaningful; FPS is not. Mobile performance has **not** been
> verified.

Measured by `tests/smoke/smoke_runner.tscn` and `tests/smoke/demo_runner.tscn`. High is
the desktop default.

| View | Phase 1 draws | Phase 2 draws | Notes |
|---|---|---|---|
| Main menu | 102 | 114–118 | Butterflies, encounter zones and landmark props added. |
| Spawn clearing | 134 | 148–154 | The clearing is a safe zone, so no enemies are near. |
| Camp, night | 149 | 171–175 | Night-only zones are active. |
| Cottage | 178 | 187–217 | Varies with which enemies wandered into view. Still **over** the 150 budget (see below). |
| Low preset (camp) | 74 | 83–89 | |
| 15–16 enemies in view, fighting | – | 236–251 | Stress case: 6 debug-spawned enemies plus nearby zones, with HP bars, slashes and damage numbers. |
| Same crowd, **Medium** (phone default) | – | 196 | No sprite shadows for enemies, no grass shadows. |

A draw-call breakdown at the cottage (`tools/debug/draw_probe.tscn`, High):

| Group | Draws |
|---|---|
| Butterflies (3 MultiMeshes) | 5 |
| Enemies in view (zones nearby) | 9 |
| Phase 2 landmarks and zones (includes those enemies) | 15 |
| Leaf fall | 4 |
| River FX | 5 |
| Player | 6 |

What was done to keep Phase 2 cheap:
* **Enemy AI LOD.** Thinking (sight ray, path query) runs at 0.12 s near the player, 0.4 s at 16–32 m and 1 s beyond. Idle enemies beyond 45 m sleep. Timers start at random offsets so enemies do not all think in the same frame.
* **Population cap.** At most 14 enemies can be alive across the 8 zones. Zones never spawn within 9 m of the player.
* **Navigation.** The navmesh is baked offline (2,344 polygons) and loaded from a resource, so nothing is baked on the device.
* **Pooled effects.** Damage numbers (`Label3D`), slashes, sparks and rings are pooled in `CombatFeel`, so a fight allocates no nodes per hit.
* **HP bars.** Hidden until the enemy is hurt. They use one shared shader material with per-instance uniforms.
* **Enemy shadows.**
  * The blob-shadow material is shared by all enemies.
  * Sprite shadows (one extra shadow-pass draw per enemy) are cast only on High and Ultra.
* **Butterflies.** One MultiMesh per colourway (at most 3 draws for up to 10 butterflies). The count scales with **Settings → Ambient life** × particle quality, and there are none at night.
* **Landmark lights** (shrine, grove):
  * They follow the campfire rule: off on Low without lighting effects.
  * They fade out beyond 22–28 m. With the compatibility renderer, every lit object costs an extra pass, so lights that are out of range must not be enabled.
* **Hit-stop.** Implemented as a 40–80 ms `Engine.time_scale` dip with a real-time timer, so it adds no per-frame cost.

Known over-budget areas and next steps (not done in Phase 2):
* **Cottage view: about 190–215 draws, against the 150 budget.** Phase 1 already noted interactive resource nodes (about 32 draws) and grass chunks (about 26) there. Candidates:
  * batch resource nodes into per-type MultiMeshes and promote the one being interacted with;
  * merge cottage props.
* **Large fights.** With 15 or more enemies in view, the draw count rises to about 240. Enemy sprites cannot be batched yet, because each needs its own hit-flash and palette uniforms. Per-instance shader uniforms would allow MultiMesh enemies.
* **Shader prewarm.** First use of the telegraph, HP-bar and slash shaders may hitch on mobile GPUs. A prewarm pass in the main menu is recommended.
* **AI cost.** It has not been profiled on a phone CPU. On llvmpipe the CPU is dominated by software rasterising, so script timings there mean little.

## Phase 3: building, farming, production and the mine

> **No Android device was available in Phase 3 either.** All numbers come from Xvfb + Mesa
> llvmpipe (a CPU rasteriser) at 1280×720, High preset unless noted. Draw calls, object and
> node counts are meaningful; FPS (2–14 here) is not. Mobile performance has **not** been verified.

Measured by:
- `tests/smoke/smoke_runner.tscn`;
- `tests/smoke/phase3_demo.tscn`;
- `tests/smoke/demo_runner.tscn`;
- `tools/debug/draw_probe.tscn` (now with Phase 3 groups);
- `tools/debug/mine_probe.tscn`.

| View | Phase 2 | Phase 3 | Notes |
|---|---|---|---|
| Main menu | 114–118 | 120 | |
| Spawn clearing | 148–154 | 154–160 | The pond and mine entrance are near spawn: 6 draws after merging (22 before) |
| Camp, night | 171–175 | 186 | |
| Cottage | 187–217 | 223 | Still over the 150 budget (Phase 1/2 issue: resource nodes, grass chunks) |
| Low preset | 83–89 | 102 | |
| Crowd of 16 enemies (High / Medium) | 236–251 / 196 | 242 / 193 | Unchanged |
| **Home: 2-cell house + bed + chest + 5 stations + farm** | – | **261** | Was **359** before per-piece mesh merging |
| The Old Mine | – | 64–84 | All rock is one MultiMesh; the floor is one box per row run |

What keeps Phase 3 cheap:
* **One simulation loop.** Crops, stations, regrowth, survival and weather are plain data updated by `WorldSimulation` every 0.05–0.25 game hours (2–10 real seconds), not per frame. A night of sleep is one pass per system. There are no Timer nodes per crop or per node.
* **Farm rendering.** One MultiMesh for soil and one for crops (atlas, billboard), rebuilt only when a stage or wetness changes. A 1 px-per-metre mask texture hides grass on tilled cells (one texture fetch in the grass vertex shader).
* **Built pieces.**
  * Static parts that share a material are merged into one mesh per piece (`BuildMaterials._merge_static`): a wall with a window frame is 1–2 draws instead of 5.
  * Collision stays as separate box shapes on one StaticBody per piece.
  * The ghost preview reuses a single shared material.
* **Surface features.** The pond rim and the mine entrance are merged meshes; the river fishing zones are invisible Area3Ds.
* **Lights.**
  * Lantern, torch and stove lights follow the night/underground rule and the "Lighting effects" setting.
  * The player lantern is only on underground.
  * Each lit object costs an extra pass in the compatibility renderer, so lights stay off when not needed.
* **Rain.** One CPUParticles3D following the camera, with its amount scaled by the particle quality.
* **UI.** The production panel refreshes at most every 0.5 s and the build panel list at most every 0.3 s.

Open items (see `docs/REFINEMENT_BACKLOG.md`):
* **Home view at about 261 draws.** Next steps: merge all pieces of a house per material per cell after placement, and use a MultiMesh for repeated furniture.
* **Cost of the simulation pass with 150 plots and many stations.** Not measured: neither the time of a long skip nor its cost on a phone CPU has been profiled.
* **Mine darkness.** The mine is lit by torches and the lantern, and is tuned on llvmpipe only. It needs checking on real displays (brightness and gamma).

## Quality presets (`scripts/core/settings.gd`)

| | Low | Medium (mobile default) | High | Ultra |
|---|---|---|---|---|
| Render scale | 0.75 | 0.9 | 1.0 | 1.0 |
| Shadows | off | low (2048, soft very low) | high (4096, soft low, grass) | ultra (8192*, 2 splits, soft medium, campfire) |
| Vegetation density | 45% | 75% | 100% | 100% |
| Particles | 35% | 70% | 100% | 100% |
| Glow / fog | off | on | on | on |
| Day/night | static | dynamic | dynamic | dynamic |
| FPS cap | 30 | 60 | display (vsync) | display (vsync) |
| Depth of field | off | on (10 taps) | on (16) | on (24) |

\* 4096 on phones and the web build.

Every value can also be changed individually in **Settings → Graphics**.

## Android export checklist

1. In Godot, install the Android build template: **Project → Install Android Build Template**.
2. Create an Android export preset with these settings:
   - **Architectures**: arm64-v8a
   - **Texture formats**: ETC2/ASTC
   - **Screen orientation**: sensor landscape (already set in the project)
   - **Immersive mode**: on
3. The saves directory is `user://`, which is app-private storage. No storage permissions are needed.
4. Backgrounding saves immediately (`NOTIFICATION_APPLICATION_PAUSED`) and pauses the game.
5. The safe area is respected by TouchControls (`DisplayServer.get_display_safe_area`).

## To verify on device (still open after Phase 3)

- [ ] Frame time on Medium on 2–3 reference devices (GPU profiler: Snapdragon Profiler or Arm Performance Studio).
- [ ] Thermal throttling over a 20 min session.
- [ ] Touch ergonomics at 6" and 7" sizes, and safe-area cutouts.
- [ ] Shader compile hitches on first view. A shader prewarm pass during the main menu is recommended.
- [ ] Combat: frame time with 6+ enemies on Medium; hit-stop feel at 30 fps (Low cap).
- [ ] Touch combat ergonomics: attack/dodge button size and placement, hold-for-heavy timing.
- [ ] Building on touch: ghost aiming in front of the player, Place/Rotate buttons, accidental taps on the panel.
- [ ] Fishing on touch: holding to reel, tension feel at 30 fps.
- [ ] Home view (about 260 draws) and the mine on Medium/Low.
- [ ] Simulation pass cost after sleeping with a full farm (150 plots) and several stations.
