# Art Direction — "Verdant Wilds"

**Pillars**

- Warm, hand-crafted pixel art in a real 3D space.
- Soft light that changes through the day.
- A readable silhouette for the player character at all times.

## Camera and projection

- **Low-angle perspective** camera (HD-2D diorama view): **pitch 22°**, **vertical FOV 30°**, **fixed yaw 0°**. There is no free orbit. The ground recedes into the distance, so the land ahead, the river valley and the forested ridges beyond the map give the scene depth. Zoom has 3 levels: 0.75 / 1.0 / 1.3.
- **Pixel scale at the focus plane.** The view height *at the player* is snapped so **one sprite texel = an integer number of screen pixels** there; zoom dollies the camera (17–29 m from the player) rather than changing the lens. Things nearer or farther are naturally larger or smaller, which is the look of the reference. Screen-pixel snapping of the camera only applies to the old orthographic mode (`perspective = false`), because parallax makes it meaningless in perspective.
- **Framing.** The camera aims about 1 m ahead of the player along the view direction, so the player stands a little below the centre and more of the land ahead shows.
- **Foreground fade.** Trees and other props that can hide the player dissolve with an ordered dither when they come within 45–68% of the focus distance of the lens, so a foreground crown never fills the screen. The near depth-of-field blur turns the dither into a soft veil. The per-pixel cut-out around the player still works as before.
- **Backdrop.** A ring of land around the walkable map (out to about 40–55 m past its edges) continues the terrain: the river leaves through a valley and wooded ridges rise with distance. It uses the same terrain material on a 1 m grid plus about 1,400 trees in MultiMesh chunks. The builder bakes them as flat atlas cards. At start-up `BackdropTrees` (`scripts/world/backdrop_trees.gd`) reads each card's species, scale and foot from its atlas rect and transform, and adds a 3D grove tree in its place, so the backdrop matches the playable woods. Low quality keeps the cards: two triangles per tree instead of 180–310. The grove trees are drawn out to 140 m. The backdrop has no collision and casts no shadows. The land south of the map stays low, because the camera looks north from there.
- **Distance.** Depth fog (begins 22 m from the lens, reaches 62% at 100 m, tinted with the sky colour) adds aerial perspective; together with the far blur it softens the backdrop.
- **Smooth follow.** The camera follows the *interpolated* player (physics runs at 60 Hz with interpolation), so body and camera move in lock-step on 60, 90 and 120 Hz screens. The dead zone is soft: follow strength ramps in across it instead of switching on. Movement is eased too: velocity approaches its target exponentially, so starts, stops and turns flow.
- **Sprites are rendered at a 24° elevation.**
  - In-game they are upright cards that face the camera's yaw.
  - The `sprite_stretch` global shader uniform (`1/cos(pitch)`) restores their on-screen proportions, so sprites stay square-pixeled at the camera's pitch (exact at the screen centre; perspective adds a little foreshortening toward the top and bottom).

## Texel density

- **48 pixels per metre everywhere**: characters, props, terrain textures (128 px per 2.67 m tile), structure textures (96 px) and icons.
- The player is a chibi figure about 72 px tall in the 96×96 frame (about 1.5 m). The head and hair take up about 45% of that height.
- Never mix densities within a sprite. A new prop must be authored at 48 px/m.
- **Exception: trees ship at 16 px/m** (each texel is 3×3 screen-density pixels), matching the
  chunky pixels of the team's tree reference sheet. Big canopies at 48 px/m read as too smooth
  and "HD". They are still drawn at 48 px/m and then rebuilt on the coarse grid (see Trees).

## Palette and shading

- Each material uses a **5-tone ramp**: outline, shadow, mid, light, highlight. The ramps are listed in the `RAMPS` dictionaries in `tools/art/*.py`.
- Shadows are hue-shifted toward cool purple-brown. Highlights are warm.
- Banded (cel) lighting comes from the upper left. The light direction is fixed in the sprite, so props read consistently.
- **Outlines** are 1 px, dark and tinted by material, never pure black. Interior lines appear only where depth jumps.
- The 3D engine adds **soft wrap lighting** on top (`pixel_sprite.gdshader`, `light_wrap`), so sprites react to the sun colour, the campfire and night light without losing their painted forms.

## Character — the Wayfarer

Taken from the DashPanda reference:

- chibi proportions: a big head with spiky, messy brown hair. The hair is built from about 20 flattened, curved locks: the crown flicks up, the sides sweep back and the back layers fall down. Each lock gets a dark split line, a highlight streak and an outline against its neighbours, so the clumps read separately.
- big anime eyes: dark upper lid, brown iris, sclera on the outer edge, two-pixel shine
- a big red scarf whose tails trail over the shoulder
- cream shirt with puffy short sleeves, bare forearms and dark fingerless gloves
- cross-body strap with a brass buckle, a belt with a square buckle, and a belt pouch with a brass clasp
- baggy dark trousers, cream sock cuffs and chunky laced boots
- a pack slung to the character's right, with a bedroll on top, leaves sticking out and a lantern hanging at the hip

Animation:

- 8 directions; idle 4 frames, walk 8, run 8, gather 6 and interact 4.
- The hair spikes bounce around the skull, and the scarf tails trail behind (secondary motion).
- The feet are planted by IK, so there is no foot sliding.

See `docs/images/character_sheet.png`.

## Ground and depth

- **Material borders are clumpy, not noisy.** The terrain shader picks the material per
  3×3-texel block (the trees' big-pixel size) from the painted weights plus smooth clump noise
  and a one-block jitter, so grass and dirt meet in organic blobs with stepped edges. Where turf
  overhangs bare ground, the dirt just below (screen-down) sits in a one-block shadow and the
  turf edge catches a light lip, as in the ground reference sheets.
- **River.** It is drawn at 16 px/m like the trees. The region builder bakes the true water
  depth into the mesh, so the shader can band it (sandy shore → teal shallows → deep blue,
  dithered borders). Pebbles show through the shallows; foam laps exactly at the shoreline with
  a broken second line; thin flow streaks drift downstream; glints sparkle in open water.
- **Every terrain material has a distinct structure** (meadow, lush and dirt follow the team's
  ground reference sheets):
  - meadow grass: a soft, low-contrast mottled base with evenly scattered "w" tufts (lit tips,
    a dark root and a 1 px shadow), single blade flecks, clover, flower specks and the odd bare
    dirt patch with a shadowed upper rim;
  - lush grass: denser and bigger tufts on a deeper green;
  - forest floor: ragged turf islands over dark soil (lit upper lip, shadow below), stones,
    pebbles, a little leaf litter and twigs;
  - dirt path: red-brown earth with darker hollows (lit rim above each), light grit, pebbles,
    embedded stones and the occasional two-leaf seedling;
  - riverbank: ripples, damp patches and pebbles;
  - cliff rock: blocky ledges, cracks and moss on top edges.
- **Real relief.**
  - Each terrain texture stores a height map in its alpha channel. The terrain shader turns it into per-texel normals, so the sun, moon and campfires light pebbles, leaves and ledges, and the shadow sides move with the time of day.
  - The lighting is a two-band toon response, so it stays pixel-art.
- **Grounding.**
  - Ambient occlusion is baked into the terrain from every tree, rock, resource node and building, plus a cavity term for hollows, cliff feet and river banks.
  - Gentle mounds and dips (flattened on paths and around buildings) let the sun model the ground.
- **Variation.** Large, quantised macro colour patches (warmer highs, cooler hollows) break up the tiling.
- **Life in the light.** Cloud shadows drift across terrain, sprites and buildings by day. They are texel-snapped, so their edges stay pixel edges.
- **Aerial haze.** Real depth fog (see Camera and projection) plus a faint screen haze toward the top, tinted with the sky colour, and a soft vignette.
- **Depth of field (HD-2D tilt-shift).** A sharp band follows the player's screen row (eased, so focus never jumps). Above it the world blurs strongly (far), below it more gently (near). It is a bokeh-like spiral gather in `depth_of_field.gdshader`, drawn under the haze and HUD, and it covers particles too. Settings → Graphics: on/off and strength. Samples per pixel: 8 / 10 / 16 / 24 for Low / Medium / High / Ultra (off on Low by default).
- **Colour grade** (same post pass, on with "Lighting effects"): cool lifted shadows, warm
  highlights, a gentle S-curve, and slightly calmer saturation where green dominates, so the
  palette reads as one image instead of loud lime.
- **Light shafts.** Chunky, posterised diagonal sunbeams (4×4-pixel blocks, 3 levels) pour in
  from the sun's side when it is low: mornings and late afternoons. They are strongest when the
  player is near woods (forest amount sampled from `ground_surface.res`) and faint in open
  meadow.
- **Shadows.** The sun stays fairly low all day (24°–50°), so shadows are long and read as depth. Day shadows are nearly opaque (0.96); ambient light keeps them cool rather than black. Soft PCF filtering scales with the shadow preset. On High and Ultra, grass tufts cast little shadows. On Ultra, the campfire casts real cubemap shadows at night.

## Grass and flowers

Ground cover follows hand-drawn pixel-art tufts (reference sheets supplied by the team):

- **Shape.** Chunky blades, 3–4 px wide at the root, tapering to a 1 px tip, fanned out from
  one root; outer blades lean far out and curl.
- **Shading.** A 5-step green ramp. Back blades are darker, front blades lighter, and each blade
  has a lit edge on the side facing the sun and a brighter tip.
- **Outline.** A 1 px dark-green outline wraps every tuft. Overlapping blades are separated by a
  softer dark line.
- **Variety.** 16 sprites: sprouts, short, fan, tall, wide, lush and wispy tufts, two clover
  clumps, a tuft with pebbles, white/yellow/red/pink flowers, and two wide meadow patches with
  stones, flowers and a dirt lip. Each instance also gets a small tint and size variation and may
  be mirrored.
- **Placement.** Grass gathers in meadows (noise-driven clumps of tall grass, flowers and
  patches) with sparser short grass between. It keeps off paths, water, building floors and the
  bases of trees and rocks.
- **Motion stays pixel art.** Wind and the player never warp the quad. The shader shifts whole
  texel columns, more towards the tips, so blades lean in clean pixel steps:
  - wind: gust fronts roll across the field, plus a small per-tuft flutter;
  - player: blades part to either side of the feet and flatten under them;
  - footprints: the last four footprints release with a damped spring, so trampled grass
    whips back past upright and settles within about a second.
- Walking through dense grass also kicks up a few blade bits and a soft rustle.

## Trees

Trees follow the team's tree reference sheet and are drawn texel by texel (`tools/art/tree_gen.py`):

- **Species.** Round oak, big oak, tall oval oak, two-tier tree, willow, tall and small pine,
  wide oak, branchy tree, cypress, autumn oak, plus the choppable young tree and its stump.
- **Canopies are stacks of leaf clumps in flat cel tones**, as in the reference: each clump
  is a mid-green body with a big, bright yellow-green patch toward the upper left (stepped
  edge), a darker lower band and a deep-shadow underside rim, plus a few leaf-sized highlight
  dabs. Where a front clump overlaps a clump behind it, the clump behind shows its shadow
  (1 deep + 2 shade texels) right above the front clump's lit top. That stacking is what
  makes the reference trees read. The outline is the darkest green, never black.
- **Palette.** Muted olive greens sampled from the reference (lights lean yellow, shadows lean
  blue-green); warm orange-brown bark lit on the left with dark bark lines.
- **Chunky pixels.** Every tree is drawn at 48 px/m and then rebuilt at 16 px/m
  (`CHUNK = 3`): each 3×3 block takes its most common colour and material, and the outline
  and shadows are redrawn on the coarse grid, so edges stay crisp at one big texel.
- **On-screen colour.** The reference colours are final screen colours, but the scene's sun,
  ambient and grading brighten sprites about 1.4×. Trees therefore carry `"albedo": 0.66` in
  `props.json`, which the sprite shader applies as a tint.
- **Conifers** are stacked tiers with big saw-tooth lower edges, lit on the left; the
  **willow** has a short dome with wide hanging fingers (rounded tips, lit left edge,
  a deep-shadow gap on the right) that splay outward, a darker back layer and a lighter front.
- **Trunks** are thick, fork into two boughs that show under the canopy, flare into wide
  roots, and have a tuft of grass at the base.
- **Placement.** A broadleaf mix in the open woods; mostly pines and cypress to the north-west
  and on the plateau; willows along the river banks; autumn oaks used sparingly.
- **Wind.** Like the grass, trees never bend the quad. The sprite shader shifts whole texel
  columns, weighted by height (the trunk base stays planted), with a slight per-band shimmer in
  the crown. The sway uses the same rolling gust front as the grass, so a gust visibly crosses
  meadow and woods together.

## Environment effects

All particles are tiny pixel sprites (`assets/particles/`) and scale with the particle quality setting.

- **Footsteps** (`GroundFX`, synced to the walk/run contact frames):
  - dirt path and banks: a dust puff drifting back from the stride, bigger with grit when running;
  - forest floor: a darker puff and the odd leaf;
  - short grass: a faint puff when running (dense grass scatters blade bits instead).
  The footstep sound follows the ground: grass, dirt or splash.
- **Water.** Both river banks have an ankle-deep shelf the player can wade into. Each step
  splashes droplets and foam and leaves a ripple ring on the surface; standing still makes slow
  rings and moving leaves a wake. Sun glints and the occasional ripple ring also appear on the
  river near the camera, and the glints fade out at night.
- **Wind and leaves.** Every 14–32 s a gust sweeps through: grass and tree crowns lean
  further, thin wind streaks blow across the screen, and nearby broadleaf trees shed a flurry of
  leaves. Leaves also fall gently between gusts. They tumble (flip in pixel steps) and drift with
  the gust front. They are coloured per species (orange from the autumn oak, pale from the
  willow, green and yellow-green from the oaks) and have a dark rim so they read against foliage.

## World colour script

| Time | Sun | Ambient | Mood |
|---|---|---|---|
| Morning (6.5–9) | peach, low, from left | lilac | fresh, light haze |
| Afternoon (9–17) | warm white, high | cool sky | clear, saturated greens |
| Sunset (17–20) | orange → red, from right | rose | long shadows, glow |
| Night (20.5–5) | cool blue moon | deep indigo | lanterns, campfire, fireflies |

## Readability rules

- Interactables have a higher-value top surface and appear in the prompt pill. Depleted variants are visibly smaller or stripped.
- When an occluder covers the player, it gets a **dithered see-through cut-out** around her. Trees, structures and roofs use this. Nothing fades as a whole.
- UI uses dark walnut panels, gold accents and cream text. Panels have 8 px rounded corners and minimal chrome. The theme is in `assets/ui/theme/main_theme.tres`.
