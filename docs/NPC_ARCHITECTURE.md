# NPC architecture

## Pieces
| Script | Role |
|---|---|
| `defs/npc_definition.gd` | Immutable data: name, title, occupation, body model and palette, faction, home, traits, gift tastes, barks, schedule (array of `ScheduleEntry`), dialogue id, merchant id, services. |
| `npc/npc_manager.gd` (`NPCManager`) | The **single registry**: one `Villager` node per NPC id, created once and never duplicated, plus a state dictionary per NPC. It runs the simulation. |
| `npc/villager.gd` (`Villager`) | The view: 8-direction sprite with the NPC palette (shared atlas, `pixel_sprite` shader palette swap), name label, speech bubble and quest marker (`!` / `?`). |
| `npc/villager_talk.gd` | An `Interactable` ("E Talk: Mira"). It is refused with a reason while the NPC is asleep or away. |
| `Civilization` | Owns the NPCManager and hands it the context: hour, weather, events, gathering point. |

## Two simulation levels
- **Active**: NPCs in the player's current area (the street or one interior).
  - "Think" decisions are staggered: at most `THINKS_PER_FRAME = 2` per physics frame, each NPC at most every `THINK_SECONDS = 0.6`.
  - A path is requested **only when the destination changes**.
  - NPCs walk at 1.5 m/s along waypoint paths, play the arrival animation (idle, sit, use, chop, rest), bark when the player is near, and turn to face the player during a conversation.
- **Logical**: everyone else.
  - `WorldSimulation` calls `simulate()` every 0.25 h of game time.
  - Each NPC simply takes its scheduled anchor, area and hidden flag. A sleep of 8 hours costs one schedule lookup per NPC.
  - When an NPC's new destination lies in the player's area, it **enters visibly through the right door** and walks the rest of the way.

## State machine
Each NPC's state dictionary holds: area, pos, anchor, activity, anim, hidden, talk, path/pi, patrol index, think timer, stuck timer, ghost timer, wait, talking, strike cooldown, moving, goal, via (door). Activities are:
- `idle`, `work`, `eat`, `socialize`, `shop`, `patrol`, `rest`, `sleep`, `away`, `celebrate`;
- plus the transient walking, waiting-to-pass and talking.

## Navigation
- The region has no navmesh, and baking one on mobile at runtime is costly. Instead each area has an **authored waypoint graph** (`AStar3D`), built from the lane polylines:
  - samples every ≤ `LANE_SAMPLE` metres;
  - points within 1.6 m are merged;
  - every anchor links to the nearest lane point.
- A test asserts that the village graph is **one connected component**: 138 points, and an entrance → tavern path of 21 points.
- Cross-area routes go through door anchors.
- Stuck handling:
  1. When an NPC blocks the path, the walker waits politely.
  2. After a while it "ghosts" through (collision with other NPCs is not physical).
  3. After 8 s without progress it re-paths.
  4. As a last resort it hops to the next waypoint.
- Hops are counted in `stats.stuck_fixes` (0 in the demo run).

## Guard behaviour
Rook (faction `guards`) patrols the `patrol_*` anchors. A hostile within his reach in the village gets a strike: a `HitInfo` whose attacker is the villager. That means no rewards, as in Phase 2's `_die(killer)` rule.

## Stress
`NPCManager.spawn_extras(n)` adds anonymous villagers (`extra_N`) using real schedules from the cast, and `clear_extras()` removes them. They are not saved. See `MOBILE_OPTIMIZATION.md` for the llvmpipe numbers at 12/20/40.

## Persistence
`to_dict` stores per-NPC area, anchor, position and activity. On load, `resync_all` re-plans from the clock, so a stale position can never leave an NPC out of schedule.
