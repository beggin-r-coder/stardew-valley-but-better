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

## Effects and UI
| Asset | Generator | Contents |
|---|---|---|
| `fx/slash.png`, `slash_wide.png`, `spark.png`, `ring.png` | `fx_gen.py` | 4-frame pixel sword trails, impact spark and ring. |
| `ui/icons/*.png` | `env_gen.py` | 25 item icons. Phase 2 adds the 3 swords, wooden and stone axe, slime gel, raw meat, boar hide, spirit essence, corrupted heartwood, iron ore, healing potion, storage chest, hide cap, hide vest and spirit charm. |
| `ui/skin/*.png` | `texture_gen.py` | Panel and button skin plus touch glyphs. Phase 2 adds the sword (attack) and dodge glyphs. |
| Butterflies | `scripts/world/butterflies.gd` | 8×6 px wing textures drawn in code at runtime. |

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
These hooks exist and play a shared sound today; dedicated sounds would improve them:
* **Enemy voices.** There are no boar- or spirit-specific vocalisations. Both use `enemy_attack` (pitched); only the slime has its own sounds.
* **Spirit cast.** There is no charge-up hum for the spirit's delayed blast; the telegraph is visual only.
* **Combat music.** There is no combat or danger music layer; the exploration theme keeps playing during fights.
* **Locations.** There is no shrine or corrupted-grove ambience loop; the forest ambience plays everywhere.
* **Equipment.** Equip and unequip reuse the `pickup` sound.
* **Low health.** There is no heartbeat or other low-health warning sound; only a visual vignette.
* **Synthesis quality.** All sounds are simple procedural syntheses, good enough to give feedback but not production quality. Replacing them later only means swapping the WAVs; the event names in `scripts/audio/sound.gd` stay the same.

## Third-party code and plugins
None. The project only uses the Godot engine (MIT) and its built-in default font.
