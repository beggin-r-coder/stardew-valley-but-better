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

- chibi proportions: a big head with spiky, messy brown hair (chunky tufts, a tall cowlick, bangs swept to one side)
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
