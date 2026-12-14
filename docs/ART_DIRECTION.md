# Art Direction — "Verdant Wilds"

**Pillars**

- Warm, hand-crafted pixel art in a real 3D space.
- Soft light that changes through the day.
- A readable silhouette for the player character at all times.

## Camera and projection

- **Orthographic** camera with **pitch 40°** and **fixed yaw 0°**. There is no free orbit. Zoom has 3 levels: 0.75 / 1.0 / 1.3.
- The orthographic size is snapped so **one sprite texel = an integer number of screen pixels**, which avoids shimmering. The camera position is snapped to the world texel grid.
- **Sprites are rendered at a 24° elevation.**
  - In-game they are upright cards that face the camera's yaw.
  - The `sprite_stretch` global shader uniform (`1/cos(pitch)`) restores their on-screen proportions, so sprites stay square-pixeled at any pitch between 35° and 50°.

## Texel density

- **48 pixels per metre everywhere**: characters, props, terrain textures (128 px per 2.67 m tile), structure textures (96 px) and icons.
- The player is a chibi figure about 72 px tall in the 96×96 frame (about 1.5 m). The head and hair take up about 45% of that height.
- Never mix densities. A new prop must be authored at 48 px/m.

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

- **Every terrain material has a distinct structure:**
  - meadow grass: blade clumps, clover and flowers;
  - lush grass: taller and denser blades;
  - forest floor: leaf litter, twigs, moss cushions and mushrooms;
  - dirt path: packed earth, cracks and embedded stones;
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
- **Aerial haze.** A faint haze toward the top of the screen, tinted with the sky colour, plus a soft vignette. In a top-down orthographic view, "up the screen" means "farther away", so this restores a sense of distance.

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
