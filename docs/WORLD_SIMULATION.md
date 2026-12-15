# World simulation (one time source)

`scripts/simulation/world_simulation.gd` (`WorldSimulation`) is the only place
game-time effects are applied. It sits on top of `WorldTime` (1 game hour = 40 real
seconds at the default 16-minute day).

## How it works
- Systems call `register(obj, interval_hours, label)`. Each must implement
  `simulate(from_hours, to_hours)`, where hours are absolute: `(day - 1) * 24 + hour`.
- `_process` polls every 0.25 s. Each system runs when its interval has elapsed,
  receiving the exact span since its last run, so a slow frame never loses or
  duplicates time.
- `advance_hours(h)` is the **only** way time jumps. It is used by sleeping and the
  debug "advance time" control. It flushes every system to "now", moves the clock,
  then flushes again, so each system sees one pass covering the whole span. A
  10-hour sleep is one loop over the farm plots, not 10 hours of frames.
- `flush()` brings everything up to date before saving or reading state (the
  production panel calls it every 0.5 s).
- If the clock moves backwards (a load or a new game), every system resyncs. State is never rewound or simulated twice.
- `resync(saved_unix)` runs after loading. Offline progress is **off** by default (`offline_progress`). When enabled it is capped at `MAX_OFFLINE_HOURS = 72`.

## Registered systems
| System | Interval | What it does per pass |
|---|---|---|
| FarmManager | 0.1 h | Moisture drains, growth advances only while wet, untended bare soil reverts after 72 h |
| ProductionService | 0.1 h | Every station's queue progresses and burns fuel |
| ResourceRegrowth | 0.05 h | Depleted nodes whose regrow hour has passed come back, unless a building now stands there |
| Survival | 0.1 h | Hunger falls and fatigue rises per the survival mode |
| WeatherSystem | 0.25 h | Weather transitions (Markov chain, 3–7 h per state); rain waters the farm |
| Civilization (Phase 4) | 0.25 h | One pass for the whole settlement: merchants restock and recover demand/saturation; the guild expires contracts and refreshes the board at 06:00; events start and end (banners); NPC schedules are re-planned (logical NPCs take their scheduled place, and NPCs bound for the player's area walk in through a door); timed quests fail when expired; `day_started` fires once per day; Forest Threat spawns or clears |

## Sleep
`WorldSystems.sleep()` fades out and calls `sleep_now(hours)`. That runs `advance_hours`, heals, restores stamina, calls `survival.rest`, clears buffs, sets the bed or fire as the checkpoint, and saves. The hours slept are:
- after 18:00 or before 06:00: until 06:00;
- otherwise a 3-hour nap.

Sleep is refused while enemies are within 12 m.

**Phase 4:**
- Renting a tavern room calls the same `WorldSystems.sleep(null)`. There is no second clock path.
- `sleep_now` emits `GameEvents.slept(hours)`.
- After a sleep, every Phase 4 system has advanced by exactly the slept span. For example, Mira's seed stock went from 9 to 16 overnight in the demo (6 per day, plus the extra hours).

## Tested
`tests/phase3_tests.gd::test_world_simulation_advance` checks:
- crossing midnight;
- one pass per span;
- the backwards-clock guard;
- interval timing;
- unregistering.

The Phase 3 demo sleeps through a real night and checks crop growth and the day counter.
