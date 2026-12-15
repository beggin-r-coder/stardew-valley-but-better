# Phase 2 report: action combat, RPG progression and an interactive world

Branch `claude/cool-clarke-8nhbne`. Phase 2 starts after commit `6b0ec64`.

> **What "verified" means in this report.** Everything below was run in a Linux
> container: headless Godot for unit tests, and Xvfb with Mesa **llvmpipe** (a CPU
> software rasteriser) for the scripted gameplay runs and screenshots. **No Android
> device, no GPU and no human playtest was available.** Touch input was exercised
> only with synthetic touch events. Audio files were generated and their hooks
> checked in code, but nobody listened to them. Mobile performance is **not**
> verified.

## Summary
The Verdant Wilds is now an action RPG slice:
* **Combat.** Real-time melee with a 3-hit combo, heavy attack, dodge with i-frames, hit-stop, shake, slash trails and damage numbers.
* **Enemies.** Three enemy types with telegraphed, dodgeable attacks, a shared state machine, navmesh pathing and AI LOD. Eight data-driven encounter zones keep the starting clearing safe.
* **Progression.** Levels 1–10 with anti-farming, four equipment slots handled as transactions, and loot tables with world drops.
* **World.** Strike-based gathering with ore veins, seven discoverable locations, a ruin reward cache, campfire rest and checkpoints, death and respawn with a configurable penalty, a storage chest and butterflies.
* **Saves.** Version 2, migrating v1 saves.

The full required demo sequence runs as an automated test.

Docs: [PHASE_2_AUDIT](PHASE_2_AUDIT.md) · [COMBAT_ARCHITECTURE](COMBAT_ARCHITECTURE.md) ·
[ENEMY_AI](ENEMY_AI.md) · [RPG_PROGRESSION](RPG_PROGRESSION.md) ·
[ASSET_MANIFEST](ASSET_MANIFEST.md) · [MOBILE_OPTIMIZATION](MOBILE_OPTIMIZATION.md)

## Brief checklist
| Requirement | Status | Where |
|---|---|---|
| Audit | Done | `PHASE_2_AUDIT.md` |
| Visual identity kept (chibi adventurer, red scarf, backpack, lantern) | Done; same generator and palette | `tools/art/character_gen.py` |
| Asset manifest stating there are no user-supplied assets | Done | `ASSET_MANIFEST.md` |
| Animations: idle, walk, run, attack, heavy, dodge, hurt, death, gather, chop, mine, interact, pickup, sit, rest, use | Done: 19 animations × 5 drawn directions (west side mirrored) | `player_atlas.png` |
| Light, heavy, 3-hit combo, dodge, hit reaction, knockback, death, respawn | Done | `scripts/player/states/*` |
| Windup / active / recovery, `AttackDefinition`, input buffer, cancel windows | Done | `scripts/combat/attack_definition.gd`, `input_buffer.gd` |
| Hitbox/hurtbox layers, no repeat hits, no friendly fire, no rewards from the dead | Done; unit tested (arcs) and covered by the demo (kills) | `hitbox.gd`, `hurtbox.gd`, `enemy.gd` |
| Hit-stop 40–80 ms, shake with a disable option, trails, particles, hit flash, damage numbers, sounds, dodge dust | Done | `combat_feel.gd`, settings |
| Data-driven wooden/stone/iron swords, wooden/stone axes, stone pickaxe | Done | `data/items/*.tres` |
| Slime (wander, telegraph, retreat), boar (telegraphed committed charge), spirit (patrol, delayed area attack, bigger reward) | Done | `scripts/enemies/*` |
| States Idle…Dead, NavigationAgent3D, staggered updates, territory, line of sight, debug view | Done | `enemy.gd`, F3 → AI debug |
| Spawn zones: max count, respawn, probability, min distance, time of day, difficulty, safe start | Done | `encounter_zone.gd`, `region_content.gd` |
| Stats (HP, stamina, attack, defense, speed, crit, gather), regeneration delay, signal-driven HUD | Done | `character_stats.gd`, `hud.gd` |
| XP levels 1–10 with anti-farming | Done; unit tested | `progression.gd` |
| Loot tables (min, max, chance, guaranteed, conditional), world drops | Done; unit tested | `loot_table.gd`, `world_drop.gd` |
| Gathering: strikes, shake, chips, stumps, regrowth, ore, quick plant pickup | Done | `resource_node.gd`, `gather_state.gd` |
| Recipes: wooden sword, stone sword, axe, pickaxe, potion, campfire, storage chest | Done, plus stone axe, iron sword, rope, planks, armour and charm | `build_data.gd` |
| Equipment UI (only real slots, stats shown, touch and desktop, modifiers once, saved) | Done; unit tested | `inventory_panel.gd`, `equipment.gd` |
| 7 discoveries (title, sound, one-time XP, persistent) | Done; demo checks persistence and no repeat XP | `discovery_area.gd` |
| Living world (butterflies), scalable in settings | Done: butterflies plus fireflies, "Wildlife" slider | `butterflies.gd` |
| Campfire rest: checkpoint and save, blocked by threats | Done; demo checks both | `rest_spot.gd`, `rest_state.gd` |
| Death UI, respawn at checkpoint, configurable penalty | Done | `hud.gd`, `game.gd`, settings |
| HUD: HP, stamina, XP, level, hotbar; attack/dodge/interact/inventory buttons; left thumb moves, right thumb fights | Done | `hud.gd`, `touch_controls.gd` |
| Audio hooks; missing audio documented | Done | `sound.gd`, `ASSET_MANIFEST.md` |
| Mobile performance measured without overclaiming | Measured on llvmpipe only; see below | `MOBILE_OPTIMIZATION.md` |
| Save v2 with migration and validation | Done; unit tested | `save_service.gd` |
| Required demo sequence | Automated, 47 checks | `tests/smoke/demo_runner.tscn` |
| Automated tests: damage, loot, progression, equipment, persistence | Done | `tests/phase2_tests.gd` |

## Required demo sequence (automated)
`tests/smoke/demo_runner.tscn` plays the sequence on the real game scene. It uses the
same entry points as real input: the attack/dodge buffer, interaction and crafting.
To keep the run short, it teleports between steps and tops up materials before each
craft.

1. **Spawn.** New game: level 1, nothing equipped.
2. **Gather.** Branches and fibre; gathering pays XP.
3. **Craft an axe.** Wooden axe by hand; the first craft pays one-time XP.
4. **Chop.** Fell a young tree for wood; the stump remains.
5. **Craft a pickaxe.** Rope and a stone pickaxe at the workbench.
6. **Mine.** Mine stone; the iron deposit becomes minable.
7. **Craft and equip a sword.** Wooden sword, equipped from the bag.
8. **Fight a slime.** The slime dies to sword combos, pays XP and drops slime gel, which is picked up.
9. **Fight a boar with a dodge.** The boar telegraphs a charge lane; the player dodges through it and takes no damage, then defeats the boar.
10. **Discover the ruins.** The Forgotten Stone Ruins are discovered (XP claimed once; re-entering pays nothing). The reward cache opens and its loot is picked up.
11. **Rest.** Resting is refused with a slime threatening. With no threat, the player sits, heals fully, sets a checkpoint and saves.
12. **Die and respawn.** Death shows the death screen and applies the penalty; *Rise again* respawns at the campfire checkpoint.
13. **Exit and continue.** Save, return to the menu, wipe runtime state, then Continue. Level, XP, equipped weapon, inventory, checkpoint, discovery and the opened cache are all restored.
14. **Crowd performance sample.** Six extra enemies fighting, on High and Medium.

Last run: **47 checks, 0 failed** (Xvfb + llvmpipe).

## Tests
| Suite | Command | Result |
|---|---|---|
| Unit (Phase 1 and Phase 2) | `godot --headless --path . res://tests/run_tests.tscn` | **278 passed, 0 failed** |
| Phase 1 smoke | `xvfb-run -a godot --path . res://tests/smoke/smoke_runner.tscn -- --out=DIR` | **21 / 21** |
| Phase 2 demo | `xvfb-run -a godot --path . res://tests/smoke/demo_runner.tscn -- --out=DIR` | **47 / 47** |
| Script check | `bash tools/build/check_scripts.sh` | Clean (warnings are errors) |

Bugs that the tests caught and that were fixed during Phase 2:
* **Touch triggered attacks.** On touch screens, Godot's emulated mouse click from every finger counted as the left-mouse *attack* binding, so steering the joystick swung the weapon. Emulated mouse events are now ignored for gameplay input.
* **The player was not in the `player` group**, so enemies, drops and butterflies could not find them.
* **Boar charge lane mis-oriented.** It used `Basis.scaled()`, which scales in global axes, so the lane only lined up when the boar charged north–south. It now uses `scaled_local()`, and the pixel grid is uniform per metre.
* **New Game kept the previous character's level.**
* **Zone difficulty did not scale enemy damage.**
* **Penalty rounding.** With the default 10 % penalty, small stacks rounded to zero loss.
* **The anti-farm curve paid full XP one event later than designed.**
* **Pool tweens.** A `get_meta()` default-value error in the effect pools spammed errors.

## Performance (llvmpipe; not representative of phones)
Draw calls are hardware-independent; FPS on a CPU rasteriser is not meaningful.

| View | Draws (High) |
|---|---|
| Spawn | 147–154 |
| Cottage | 187–217 (**over the 150 budget**) |
| Night camp | 171–175 |
| 15 enemies fighting | 236–251 High, **196 Medium** |

Steps taken to keep the cost down:
* AI LOD and sleep, staggered thinking, an offline-baked navmesh, a population cap of 14;
* pooled hit effects;
* batched butterflies (MultiMesh);
* a shared enemy shadow material, with enemy sprite shadows on High and Ultra only;
* distance-faded, quality-gated landmark lights.

Details and next steps are in [MOBILE_OPTIMIZATION.md](MOBILE_OPTIMIZATION.md).

## Known limitations
* **Not saved.** Enemies and world drops are not saved. Zones repopulate after loading, and uncollected drops are lost on quit.
* **Storage chest** cannot be picked back up once placed.
* **Over budget.** The cottage view and large fights exceed the 150 draw-call budget on High.
* **Enemy sprites are not batched.** Each needs its own hit-flash uniform.
* **Mirroring.** Enemies are drawn in 5 directions; the west side is mirrored, so asymmetric details flip.
* **Hit-stop** slows `Engine.time_scale` globally for at most 80 ms, which also briefly slows ambient effects. It is cleared on pause and death.
* **Balance** (damage, HP, XP curve, respawn times) was tuned with scripted runs only. It needs human playtesting, especially on touch.
* **Tint.** The `modulate` tint of `Sprite3D` does not affect nodes that use the custom pixel shader; effects use shader parameters instead.
* **Unreviewed audio.** The procedural audio was not reviewed by ear. Several enemy-specific sounds are missing (see below).
* **Phone layout unchecked.** The touch layout (attack 60 px radius, dodge 42 px) was laid out for a 1280×720 safe area and checked in screenshots only. Comfort on real 6–7" phones is unverified.

## Missing assets (documented gaps)
There are no user-supplied assets, and everything is procedural. Gaps that would benefit from dedicated assets:
* boar and spirit vocalisations;
* a spirit charge-up sound;
* combat and danger music;
* shrine and grove ambience;
* equip sounds;
* a low-health cue.

See [ASSET_MANIFEST.md](ASSET_MANIFEST.md).

## Screenshots (Xvfb + llvmpipe, 1280×720, High)
| | |
|---|---|
| ![Chopped tree](screenshots/phase2/d02_chopped.png) Chopping with the axe | ![Equipment](screenshots/phase2/d03_equipment.png) Equipment and stats |
| ![Slime](screenshots/phase2/d04_slime.png) Approaching the woods | ![Slime loot](screenshots/phase2/d05_slime_loot.png) Slime defeated, loot |
| ![Boar telegraph](screenshots/phase2/d06a_boar_telegraph.png) Boar charge lane telegraph | ![Ruins](screenshots/phase2/d07_ruins_title.png) Ruins discovery |
| ![Cache](screenshots/phase2/d08_cache.png) Ruin cache opened | ![Resting](screenshots/phase2/d09_resting.png) Resting at a campfire |
| ![Death](screenshots/phase2/d10_death.png) Death screen | ![Crowd](screenshots/phase2/d12_crowd.png) Crowd fight, level-up |

## Recommendations for Phase 3
1. **Device pass first.** Run on 2–3 real Android phones (Medium preset), with a GPU profile of a crowd fight. Tune touch button sizes and hold-for-heavy timing with real thumbs. Add a shader prewarm in the main menu.
2. **Draw-call work.**
   * Batch resource nodes per type, with the focused node promoted to its own instance.
   * Move enemy sprites to MultiMesh with per-instance custom data (flash, palette index).
   * Bring the cottage view under 150.
3. **Persist dynamic state.** Save world drops (or convert them into a "lost satchel" at the death spot) and optionally enemy health.
4. **Combat depth.**
   * Add a lock-on toggle for touch and a stamina-free roll cooldown option.
   * Add enemy variants per zone difficulty, and an elite with a two-phase pattern at the Corrupted Grove.
5. **Audio.** Add dedicated enemy voices, a dynamic combat music layer that fades in when enemies are alerted, and per-location ambience.
6. **Content tools.** Move `RegionContent` tables (zones, discoveries, ore) into an editable resource with an in-editor gizmo, so designers can place encounters without code.
7. **Playtest-driven balance.** Collect telemetry in debug builds (time to kill, deaths per zone, XP per hour) to tune the curves.
