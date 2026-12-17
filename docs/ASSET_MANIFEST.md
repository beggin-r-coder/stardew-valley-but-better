# Asset manifest

**No user-supplied assets exist in this project.** No art, audio, fonts (beyond
Godot's built-in default font) or third-party asset packs were provided as files or
used. Every image and sound in `assets/` is produced by the Python generators in
`tools/art` and `tools/audio`. These are committed scripts that seed their random
generators, so they are reproducible and need no external downloads.

During Phase 1 the team shared reference pictures (the chibi character, trees and
ground) as *style guidance*. They were used only as a visual brief for the
generators; no pixels from them are in the repository. The images in `docs/images/`
are contact sheets rendered from the generated assets. Nothing in the project is
copied or traced from an existing game.

Regenerate with Python 3 and Pillow, then run a Godot import:

```bash
python3 tools/art/character_gen.py
```

```bash
python3 tools/art/enemy_gen.py
```

```bash
python3 tools/art/env_gen.py
```

```bash
python3 tools/art/fx_gen.py
```

```bash
python3 tools/audio/audio_gen.py --phase2
```

```bash
python3 tools/art/phase3_gen.py
```

```bash
godot --headless --path . --import
```

## Characters
| Asset | Generator | Contents |
|---|---|---|
| `characters/player/player_atlas.png` + `player_animations.json` | `character_gen.py` | Chibi adventurer (red scarf, backpack, lantern, spiky auburn hair). 5 drawn directions (E, SE, S, N, NE; the west side is mirrored at runtime) and 19 animations shelf-packed into a 26-column atlas: idle, walk, run, attack1–3, heavy, punch, dodge, hurt, death, gather, chop, mine, interact, pickup, sit, rest and use. Weapon pixels are palette keys swapped by the shader per weapon. |
| `characters/enemies/slime_*` | `enemy_gen.py` | Forest Slime, 48×44: idle, move, windup, attack, hurt, death. |
| `characters/enemies/boar_*` | `enemy_gen.py` | Wild Boar, 72×60: idle, walk, windup, charge, recover, hurt, death. |
| `characters/enemies/spirit_*` | `enemy_gen.py` | Corrupted Forest Spirit (hooded wraith with leaf crown), 64×84: idle, move, cast, attack, hurt, death. |

## Environment
| Asset | Generator | Contents |
|---|---|---|
| `environments/props/*.png` + `props.json` | `env_gen.py`, `tree_gen.py`, `grass_gen.py` | Trees, bushes, rocks, logs, camp, cottage props and signs from Phase 1. Phase 2 adds storage chest, reward cache (open and closed), forest shrine, corrupted tree, iron deposit and depleted iron deposit. |
| `textures/terrain/*`, `textures/structures/*` | `texture_gen.py` | Ground, path, river bed, stone and plank textures. |
| `particles/*` | `texture_gen.py` | Dust, leaf, glow and splash sprites. |

## Phase 3 (`tools/art/phase3_gen.py`)
`phase3_gen.py` extends the shared colour ramps of `common_gen.py` (copper, coal, crystal, crop and fish colours, cloth and brick). It then reuses the Phase 1 texture and prop generators, so the new art matches the existing palette.

| Asset | Contents |
|---|---|
| `textures/structures/{soil, cave_rock, cave_floor, cave_water, floorboards, thatch, linen, rug, iron_plate, red_bricks, leaves}.png` | Tiling 64×64 pixel textures for farmland, the mine, building pieces and furniture. The Phase 1 planks, stone bricks and timber are reused. |
| `environments/crops/crops.png` | Crop atlas: 6 rows (wheat, carrot, potato, tomato, turnip, medicinal herb) × 5 growth stages, in 32×48 cells. |
| `environments/props/{coal,copper,crystal}_deposit.png` (+ `props.json`) | Mine deposits, in the style of the Phase 2 iron deposit. |
| `ui/icons/*.png` (+77) | Icons for every Phase 3 item (ores, ingots, coal, crystal, tools, seeds, crops, fish, foods) and every buildable (`b_<id>.png`). |
| `ui/skin/glyph_build.png` | Hammer glyph for the touch Build button (`texture_gen.glyph("hammer")`, written by `phase3_gen.py --only glyphs`). |
| Shaders `build_piece`, `build_ghost`, `farm_soil` | Hand-written: building pieces with the indoor cut-away, the placement ghost (valid/invalid), and wet/dry soil. |

Placeholder-quality Phase 3 art (in the refinement backlog):
- The roof and thatch icons and several food icons are readable but rough.
- Buildings are made of textured boxes; there are no bespoke models.
- There is no dedicated art for the fishing bobber or line beyond simple meshes.

Phase 3 adds **no new audio**. Hoeing, watering, reeling, cooking, the furnace, doors and rain reuse existing sounds (craft, chop, splash, pickup) or are silent. See the audio gaps below.

## Effects and UI
| Asset | Generator | Contents |
|---|---|---|
| `fx/slash.png`, `slash_wide.png`, `spark.png`, `ring.png` | `fx_gen.py` | 4-frame pixel sword trails, impact spark and ring. |
| `ui/icons/*.png` | `env_gen.py` | 25 item icons. Phase 2 adds the 3 swords, wooden and stone axe, slime gel, raw meat, boar hide, spirit essence, corrupted heartwood, iron ore, healing potion, storage chest, hide cap, hide vest and spirit charm. |
| `ui/skin/*.png` | `texture_gen.py` | Panel and button skin plus touch glyphs. Phase 2 adds the sword (attack) and dodge glyphs. |
| Butterflies | `scripts/world/butterflies.gd` | 8×6 px wing textures drawn in code at runtime. |

## Phase 4 (`tools/art/npc_gen.py`, `tools/art/village_gen.py`)
| Asset | Generator | Contents |
|---|---|---|
| `characters/npcs/{elder,guard,villager,worker}_atlas.png` + `_animations.json` | `npc_gen.py` (uses the `character_gen.py` renderer) | 4 body atlases, 1536×1440 each, drawn with palette **key colours** (5 materials × 5 tones). 5 drawn directions (W side mirrored). Animations: idle, walk, interact, chop, gather, sit, rest, use. The 12 villagers share these 4 atlases; each NPC's 25-colour palette (`npcs.json`) is applied by `pixel_sprite.gdshader` (`use_npc_palette`). |
| NPC portraits | none (runtime) | An `AtlasTexture` crop of the NPC's own idle-south frame (head and shoulders) with `npc_portrait.gdshader` applying the same palette. There are no separate portrait images. |
| `textures/structures/cobble.png` | `village_gen.py` | Rounded cobblestones with mortar gaps (street, square). |
| `textures/structures/awning_green.png`, `awning_red.png` | `village_gen.py` | Striped shop awnings. |
| `textures/structures/notice.png` | `village_gen.py` | Pinned notes on cork (noticeboard). |
| `textures/structures/banner_guild.png` | `village_gen.py` | Guild banner with a sword crest. |
| Village buildings, interiors, props | none | Built at runtime from the layout JSON, reusing the Phase 3 wall, roof, plank, stone and timber textures and Phase 1/3 props. |

### Phase 4 placeholders and gaps
- **NPC animation set.** It is limited (no running, no emotes, no combat set for Rook: his strike reuses `chop`).
- **Portraits** are sprite crops, not painted portraits, so there are no expressions.
- **No voices, no shop or crowd ambience, no event music.** Phase 4 reuses the existing UI, discovery and rest sounds.
- **Village signs** are Label3D text, not painted boards.

## Shaders (hand-written, `assets/shaders/`)
* `pixel_sprite` (with weapon palette swap and hit flash);
* `telegraph` (danger shapes);
* `hp_bar`;
* `blob_shadow`, plus the Phase 1 terrain, water, foliage and grading shaders.

## Audio (`audio_gen.py`, synthesised)
| Group | Files |
|---|---|
| Phase 1 | Footsteps (grass, dirt), rustle, chop, stone hit, splash, pickup, craft, UI clicks, ambience loops, music theme |
| Phase 2 (`--phase2`) | swing_1–3, swing_heavy, impact_1–3, enemy_attack_1–2, slime_1–2, defeat, dodge, footstep_stone_1–3, item_drop, player_hurt, level_up, discovery, rest |

### Missing or placeholder audio (documented gaps)
Phase 3 gaps: hoe, watering can, cast and reel, fish splash and catch, sizzling food, furnace roar, door creak, bed, rain loop and thunder, and mine ambience (drips, echo).

These hooks exist and play a shared sound today; dedicated sounds would improve them:
* **Enemy voices.** There are no boar- or spirit-specific vocalisations. Both use `enemy_attack` (pitched); only the slime has its own sounds.
* **Spirit cast.** There is no charge-up hum for the spirit's delayed blast; the telegraph is visual only.
* **Combat music.** There is no combat or danger music layer; the exploration theme keeps playing during fights.
* **Locations.** There is no shrine or corrupted-grove ambience loop; the forest ambience plays everywhere.
* **Equipment.** Equip and unequip reuse the `pickup` sound.
* **Low health.** There is no heartbeat or other low-health warning sound; only a visual vignette.
* **Synthesis quality.** All sounds are simple procedural syntheses, good enough to give feedback but not production quality. Replacing them later only means swapping the WAVs; the event names in `scripts/audio/sound.gd` stay the same.

## Third-party code and plugins
Phase 4 adds no dependencies or plugins. All content is JSON data in `data/phase4/` written for this project.

None. The project only uses the Godot engine (MIT) and its built-in default font.

## Southreach

tools/art/character_gen.py renders 824 Wayfarer frames across eight headings. tools/art/npc_gen.py renders 205 frames each for villager, worker, elder and guard. Use Python with Pillow and NumPy and pass --jobs 2 to each script at project root. Reimport in Godot after both finish. Existing atlas dimensions, palette keys, anchors and animation names are retained. Wayhouse uses the same procedural house meshes as Willowbrook and player construction. The river, field props and encounter sprites reuse existing assets.

Fauna draws original pixel patterns for rabbit, deer, bird, butterfly, frog and fish. Replace the shared textures in scripts/frontier/fauna.gd while retaining the foot anchors. Biome wardrobe colors and regional creature variants live in data/biomes and data/enemies.

### Pixel-art buildings

`scripts/construction/house_art.gd` builds original 3D roofs, gables, windows, lanterns, chimneys and trim. Local +Z faces the street. The mesh stores face dimensions in metres and material IDs in UV2. `assets/shaders/house_pixels.gdshader` draws the shingle courses, straw, timber, brick and warm glass at 24 samples per metre. The pattern stays attached to the surface as the camera moves.

In `data/phase4/village_willowbrook.json`, set `roof_color` to a six-digit hex colour and `roof` to `thatch` or `roof_shingles`. In construction mode the preview and placed pieces reuse the same mesh. The door fittings attach to the existing hinge.

For fresh screenshots on Linux, run the following command from the project root in a graphical session. The probe uses seed 47, hides the HUD, zooms out for the village and restores normal zoom for the roadside shop and sample player build. It writes six PNGs to `/tmp/house_*.png`.

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --audio-driver Dummy --rendering-method gl_compatibility --fixed-fps 30 --resolution 1280x720 res://tests/smoke/house_probe.tscn -- --shots
```

### Windstep

The winged seed in `scripts/frontier/road_wisp.gd` is an original 21 × 13 pixel sprite. Its amber centre and mint wings also appear on the stone trail marker in `scripts/frontier/waystone.gd`. That mesh and its floating gem reuse the house geometry and material library. In `scripts/player/windstep.gd` a world-space particle trail reuses the existing chip texture and a rising sequence of pitches uses the pickup sound.

The Southreach skyline is a distant background quad. `southreach_horizon.gdshader` draws the stepped ridges and pine silhouettes in world coordinates using the current haze colour. These silhouettes have no collision or map markers.

## Grove and Petal Trail

Godot generates the tree meshes and painted leaf atlases in `scripts/world/grove.gd`. Trees reuse the original placement data. The forest still uses the baked atlas for small props. The blossom and Mallow sprites are pixel rows in `scripts/frontier/petal_trail.gd`. These additions need no external asset pack or Python bake.

The base environment grid is 24 pixels per metre in `assets/shaders/world_grid.gdshaderinc`. Keep the original texture density for material repeats. Sample at cell centres to preserve physical texture sizes. Perspective and individual tree scaling still affect the number of screen pixels per cell.

## Meadow audio

Run `python3 tools/audio/meadow.py` with NumPy installed to rebuild the four grass step variations, the felt mallet note and the blossom arpeggio. Reimport in Godot after rebuilding. Windstep transposes the single mallet sample through a G major pentatonic scale. The eight-second preview in `docs/audio` sequences the samples for listening and is excluded from game imports.
