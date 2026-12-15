# Phase 2 audit (state of the project before Phase 2 work)

Audited at commit `6b0ec64` (the end of Phase 1 and its visual follow-ups), before
any Phase 2 code was written. This records what existed, what was missing and what
was wrong, so the Phase 2 changes can be checked against it.

## What already worked (Phase 1)

| Area | State at audit |
|---|---|
| Engine and platforms | Godot 4.7 with GDScript and the gl_compatibility renderer. There were Android (landscape, touch), desktop and GitHub Pages web builds. |
| World | One hand-made region, "The Verdant Wilds", baked into `scenes/world/regions/verdant_wilds.tscn`. It has a river, bridge, camp, cottage with workbench, ruins, lookout plateau and an eastern gate. |
| Player | 8-direction chibi sprite, smooth movement, sprint and stamina. The states were idle, walk, run, gather, interact and disabled. |
| Gathering | Resource nodes (branch pile, fibre grass, herbs, berries, stone, young tree and large log) used a timed hold-to-gather interaction. Depleted nodes regrew and were saved. |
| Inventory and crafting | 24-slot inventory, 6-slot hotbar and drag and drop. A data-driven `CraftingService` handled 5 recipes, with the workbench as a station. |
| Placement | Campfire kits could be placed and were saved. |
| Saves | JSON saves with `SAVE_VERSION = 1`. Writes went to a temp file first, then replaced the save, keeping a `.bak` backup that was used when the main save was corrupted. |
| Presentation | HD-2D look (pixel sprites in a 3D world), day/night, wind, leaf fall, river FX, DoF and colour grading. |
| Tests | 115 headless unit tests and a 21-check smoke run under xvfb. |

## Findings

### Missing for Phase 2 (everything the brief asks for)
1. **No combat of any kind.** There were no attacks, hitboxes, damage, enemies, death or respawn.
2. **Health had no damage source.** `PlayerStats.health` existed and was shown on the HUD, but nothing could lower it.
3. **No enemies, AI, navigation or spawning.** The region had no `NavigationRegion3D` and no navmesh.
4. **No progression.** There was no XP, levels, equipment or stat modifiers.
5. **No loot system.** Items came only from resource nodes and crafting.
6. **No discovery, checkpoint or rest mechanics.**
7. **The animation set covered movement and gathering only.** There were no attack, heavy, dodge, hurt, death, sit/rest, use, chop, mine or pickup animations.

### Bugs and inconsistencies
1. **`wooden_axe` was labelled "Stone Axe"** in its item data, so the item id and name disagreed. *Fixed:* it is now "Wooden Axe" with a wooden-head icon, and a real `stone_axe` exists as a separate upgrade.
2. **Tools only counted while they were in the bag.** `Inventory.has_tool()` was the only check, so a tool that is equipped (moved out of the bag) would stop working. *Fixed:* `Player.has_tool()` / `best_tool()` check equipment and inventory together.
3. **Duplicate sprite data.** Per-animation player sheets (`player_*.png`) were shipped alongside the atlas, roughly doubling the character texture memory. *Fixed:* the atlas is the only runtime source, and the per-animation sheets are no longer generated.
4. **Draw-call budget exceeded at the cottage.** The smoke run measured 178 draw calls at the cottage, against the 150 budget in `MOBILE_OPTIMIZATION.md`. *Not fixed in Phase 2*; see the Phase 2 report.
5. **Save format had no migration path.** `SaveService.migrate()` was an empty hook. *Fixed:* version 2 adds a v1 to v2 migration and value sanitising.

### Assets
* **No user-supplied assets exist in the repository.** All sprites, textures, icons, UI skin, sound effects and music come from the Python generators in `tools/art` and `tools/audio`. See [ASSET_MANIFEST.md](ASSET_MANIFEST.md).
* No third-party plugins or paid dependencies are used.

## Phase 2 plan that followed from the audit
1. Build a combat core: data-driven `AttackDefinition` / `WeaponDefinition`, `Hitbox` / `Hurtbox` on dedicated physics layers, a `DamageCalculator`, and `CharacterStats` with modifiers.
2. Add player combat states (attack, dodge, hurt, dead, rest and use) with an input buffer and cancel windows.
3. Add 3 enemy archetypes with a shared state machine, a baked navmesh and encounter zones.
4. Add RPG systems: `Progression` with anti-farming, `Equipment` handled as transactions, loot tables and world drops.
5. Make the world interactive: strike-based gathering, 7 discoveries, campfire rest and checkpoints, death and respawn, storage, and ambient life.
6. Update the HUD and touch layout, move saves to v2, add tests, docs and measurements.
