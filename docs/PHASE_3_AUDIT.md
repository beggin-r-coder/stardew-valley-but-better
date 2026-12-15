# Phase 3 audit (state of the project before Phase 3 work)

Audited at commit `fd9d30c` (the end of Phase 2), before any Phase 3 code was
written. It records what existed, what was missing and what had to change, so the
Phase 3 work can be checked against it.

## What already worked (Phases 1 and 2)

| Area | State at audit |
|---|---|
| World | One hand-made region (The Verdant Wilds) with a river, bridge, camp, cottage, ruins, plateau and gate. A day/night clock ran at 16 real minutes per game day. |
| Player | 8-direction sprite with a state machine: idle, move, gather, interact, attack, dodge, hurt, dead and rest. |
| Combat and RPG | Hitboxes, 3 enemy types with AI and navigation, XP and levels, equipment, loot, checkpoint and respawn. |
| Gathering | Resource nodes with hold-to-gather and per-node regrowth countdowns. |
| Inventory and crafting | 24 slots, hotbar and drag and drop. Instant recipes only, with workbench and campfire stations. |
| Placement | Free placement of a campfire kit and a storage chest as Phase 2 "placed" entries (no grid, no validation beyond a ground ray). |
| Saves | JSON `SAVE_VERSION = 2` with an atomic temp-file write and a `.bak` fallback. |
| Tests | 278 headless unit checks, a smoke run, and a Phase 2 demo runner. |

## Findings: what Phase 3 needed

1. **No construction system.** There were no buildable definitions, snapping, support rules, housing, doors, roofs or indoor detection. Placement was two hard-coded item types.
2. **No game-time simulation layer.** Each resource node ran its own timer. Nothing could "advance time" consistently, so sleeping could not grow crops or finish smelting.
3. **The clock could be paused by the Low preset.** That was acceptable for lighting but not once crops and stations depend on time. The clock now always runs.
4. **Items had no per-stack state.** There was no durability or charge, so tool wear and watering cans needed `ItemStack` fields and save support.
5. **Recipes were instant only.** Nothing supported processing time, fuel or queues.
6. **No food, hunger, fatigue or buffs.**
7. **No farming, fishing, mine, weather or production stations.**
8. **The save format had no "world" section.** Phase 2 "placed" chests and campfires needed migrating into the new construction records without losing contents.
9. **There was no tool tier on resource nodes.** Any pickaxe mined anything.
10. **The HUD and touch layer had no room for build controls.** They needed a docked build panel and a touch exclusion zone so building taps did not move the player.

## Risks found during the audit
- **Physics queries on the terrain.** The terrain is one `StaticBody3D` called `Terrain`, and its trees and rocks share collision layer 1. Build validation must skip the terrain body but treat every other collider as an obstacle.
- **Web build cost.** All new systems are plain dictionaries driven by one simulation pass. Visible instances use MultiMesh wherever they repeat (soil, crops, mine rock), to protect draw calls on the web and Android builds.
