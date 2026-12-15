# Phase 4 Audit — before Living Civilization

Audit of the project at commit `7f7feee` (end of Phase 3) before adding villages,
NPCs, quests and the economy. Every finding is classified as one of:

- **Blocking defect**: must be fixed before Phase 4 systems can be correct.
- **Required integration work**: a missing hook that Phase 4 needs.
- **Nonblocking limitation**: known and acceptable; Phase 4 works around it.
- **Deferred refinement**: logged in `REFINEMENT_BACKLOG.md`.

## Baseline (verified on llvmpipe/xvfb at 7f7feee)

| Check | Result |
|---|---|
| Unit tests | 814 passed, 0 failed |
| Smoke | 22/22 |
| Phase 2 demo | 47/47 |
| Phase 3 demo | 69/69 |
| check_scripts | clean |

No device testing has been done; all performance numbers are llvmpipe software
rendering and are only comparative.

## What already exists and is reused

| Area | Existing piece | Phase 4 use |
|---|---|---|
| Time | `WorldTime` (hour, day), `WorldSimulation.register(obj, interval, label)` with `simulate(from_h, to_h)` and `advance_hours()` | NPC schedules, restocks, contract expiry and events register as simulated systems, so sleeping or loading advances them by the same span |
| Areas | `MineArea`: a runtime-built level far from the region, entered with a fade and a teleport; camera bounds and lighting switched by `WorldSystems.set_underground` | Willowbrook and its interiors use the same pattern (built from a layout at runtime and reached through a road exit), with a generalized `location` instead of the underground flag |
| Interactables | `Interactable` (INSTANT/TIMED, prompt verb and name) | NPCs, shop counters, doors, noticeboard and guild board are Interactables, so the existing detector, prompt and touch "interact" button work unchanged |
| Characters | `character_gen.py` (SDF raymarch, manifest atlas); `SpriteAnimationLibrary` (8 directions with mirroring); `AnimationController` | NPC sprites come from the same generator with per-NPC model and palette variants, and are played by the same controller |
| Combat | `Hurtbox` teams (`player`/`enemy`) on separate physics layers; `Enemy._die(killer)` grants rewards only when `killer is Player` | NPCs get no hurtbox, so the player cannot hit them (no friendly fire by construction). Kills by guards pass a non-player killer, so they give no XP or loot |
| Items | `ItemDefinition.value` exists but only 13 items set it | Must be filled in for every sellable item (see below) |
| Saves | `SaveService` v3 with chained `migrate()` and `_sanitize()` | v4 adds a `civ` block and a `location`; the migration fills defaults |
| UI | `UIKit` panels and buttons, HUD dialog, `TouchControls` with `InputEventAction` | Dialogue box, shop, journal and contract board are built with UIKit; touch uses the same interact button and on-screen buttons |

## Findings

### Blocking defects

1. **Item values missing.** Only 13 of 64 items have a non-zero `value`. Merchant
   prices would be 0, and buying would be free. *Fix:* give every item a base value
   in `data/phase4/item_values.json`, applied at registry load (the item .tres files
   keep their authored value when it is set). The test `test_every_item_has_value`
   enforces this.
2. **No event bus.** Kills, gathering, harvests, fish, crafting and building are
   reported through scattered signals (some on the player, some on managers, some on
   short-lived enemy nodes). Event-driven quest objectives cannot subscribe reliably
   to enemies that are created later. *Fix:* a `GameEvents` autoload; each existing
   source emits one line into it.

### Required integration work

3. **Location model.** `WorldSystems.underground: bool` only knows surface and mine.
   Phase 4 needs surface, mine, village and interior. *Change:* `location: String`,
   while `underground` stays as a derived flag so Phase 3 code and tests keep working.
4. **Discovery events** come from `DiscoveryArea` nodes in the region only. The
   village needs its own discovery, raised from code when the player first arrives.
5. **Kills by non-player killers.** `Enemy._die` already skips rewards when the
   killer is not the player. Guards use this. The `GameEvents.enemy_defeated` signal
   carries `by_player` so contracts only count the player's kills.
6. **Hostile spawns inside safe zones.** `EncounterZone`s exist only in the region,
   and the village is a separate area, so no hostile can spawn there. Forest Threat
   events may send creatures to the village edge, where guards handle them.
7. **Gift and sale of tools.** Tools and weapons with durability must not be sold
   for full value while broken. *Rule:* the sell price scales with remaining
   durability.
8. **Sleeping elsewhere.** `WorldSystems.sleep_now` is the single time-advance path.
   Renting a tavern room calls the same function, so there is no second clock path.

### Nonblocking limitations

9. **Navigation.** The project has no NavigationMesh. The region is a sculpted
   heightfield with forests, and baking at runtime on mobile is costly. NPCs only
   walk inside the village and interiors, which are authored layouts. *Decision:* an
   authored waypoint graph (`AStar3D`) per area, with path requests only when a
   schedule entry changes the destination, and stuck detection with re-path and
   teleport fallback. `NavigationAgent3D` is not used; the reason is recorded in
   `NPC_ARCHITECTURE.md`.
10. **Character memory.** The player atlas is 2496×3840. Twelve NPCs at that size
    would be about 450 MB of VRAM. NPC atlases use 64×64 frames, 5 drawn directions
    (W, SW and NW mirrored) and 8 animations, and are loaded only when the village is
    entered.
11. **Interiors.** Interiors are separate runtime spaces next to the village (like the
    mine). The doors are real transitions, not fake doors. The cost is one fade per
    entry.

### Deferred refinement

12. Unique NPC portraits are crops of the in-game sprite, not painted portraits.
13. NPC voice and bark audio: none (no audio asset was authorized). The UI click is
    reused.
14. Village terrain is flat with authored props. A sculpted heightfield is deferred.

## Plan (milestones)

- **A.** Audit; data definitions and validation; services (wallet, relationships,
  reputation, quests, guild, merchants, services, events, rumors, factions); save v4.
- **B.** Willowbrook area, buildings, interiors, transitions; NPC sprites; NPC AI,
  schedules and logical simulation.
- **C.** UI: dialogue, shop, journal, quest tracker, contract board, HUD gold, map.
- **D.** Tests, the 34-step demo loop, NPC stress measurements, docs.
