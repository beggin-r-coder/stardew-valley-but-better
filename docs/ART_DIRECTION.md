# Art Direction — "Verdant Wilds"

**Pillars**

- Warm, hand-crafted pixel art in a real 3D space.
- Soft light that changes through the day.
- A readable silhouette for the heroine at all times.

## Camera and projection

- **Orthographic** camera with **pitch 40°** and **fixed yaw 0°**. There is no free orbit. Zoom has 3 levels: 0.75 / 1.0 / 1.3.
- The orthographic size is snapped so **one sprite texel = an integer number of screen pixels**, which avoids shimmering. The camera position is snapped to the world texel grid.
- **Sprites are rendered at a 24° elevation.**
  - In-game they are upright cards that face the camera's yaw.
  - The `sprite_stretch` global shader uniform (`1/cos(pitch)`) restores their on-screen proportions, so sprites stay square-pixeled at any pitch between 35° and 50°.

## Texel density

- **48 pixels per metre everywhere**: characters, props, terrain textures (128 px per 2.67 m tile), structure textures (96 px) and icons.
- The player is about 1.6 m tall, which is about 78 px of the 96×96 frame.
- Never mix densities. A new prop must be authored at 48 px/m.

## Palette and shading

- Each material uses a **5-tone ramp**: outline, shadow, mid, light, highlight. The ramps are listed in the `RAMPS` dictionaries in `tools/art/*.py`.
- Shadows are hue-shifted toward cool purple-brown. Highlights are warm.
- Banded (cel) lighting comes from the upper left. The light direction is fixed in the sprite, so props read consistently.
- **Outlines** are 1 px, dark and tinted by material, never pure black. Interior lines appear only where depth jumps.
- The 3D engine adds **soft wrap lighting** on top (`pixel_sprite.gdshader`, `light_wrap`), so sprites react to the sun colour, the campfire and night light without losing their painted forms.

## Character — the Wayfarer

Taken from the DashPanda reference:

- messy brown ponytail with a red ribbon
- red scarf
- cream shirt with rolled sleeves and fingerless gloves
- brown puffy trousers and cuffed boots
- backpack with bedroll, lantern and leaves
- belt pouch

Animation:

- 8 directions; idle 4 frames, walk 8, run 8, gather 6 and interact 4.
- The ponytail and scarf follow secondary motion.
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
