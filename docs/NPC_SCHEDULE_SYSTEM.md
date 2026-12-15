# NPC schedule system

A schedule is a list of entries in `data/phase4/npcs.json`:

```json
{"start": 8, "end": 12, "activity": "idle", "at": "well", "anim": "idle", "alt": "tavern_table_b",
 "talk": true, "priority": 0, "if": {"weather": ["rain"]}}
```

| Field | Meaning |
|---|---|
| `start`, `end` | Hours 0–24. `end < start` wraps past midnight (`21 → 7`). |
| `activity` | idle, work, eat, socialize, shop, patrol, rest, sleep, away, ... |
| `at` | Anchor id. The anchor's area (street or interior) is looked up from the layout. |
| `alt` | Alternative destination when the main one is unsuitable. Today that is **rain** for outdoor anchors: the NPC goes indoors. |
| `anim` | Animation on arrival. |
| `talk` | `false` makes the NPC refuse conversation with a reason ("Rowan is asleep"). |
| `priority`, `if` | Conditional overrides: `weather`, `not_weather`, `event`, `no_event`, `days`. When several entries match, the highest priority wins; ties go to the later entry. |

## Resolution (`NPCManager.plan(id, ctx)`)
1. Pick the entry covering the hour whose conditions hold.
   - No entry: go home and sleep.
2. If it is raining and the anchor is outdoors and `alt` exists, use `alt`.
3. During an event with a gathering point (Market Day → square, Harvest Gathering → stage), social activities (idle, socialize, eat) move to a free spot around that point.
   - Excluded: the guard and the travelling merchant.
   - The activity becomes `celebrate` when the event says so.
4. Patrol entries cycle through the patrol anchors.
5. `spot()` spreads NPCs that share an anchor on a small ring, so they don't stack.

## Where schedules run
- **Logical**: `simulate()` every 0.25 game hours and on every time skip. It is exact for any span because it is a pure function of the clock.
- **Active**: the same plan, then a path through the waypoint graph.

## Verified
- Unit tests cover the night/day plans and rain alternatives for every outdoor entry.
- In the Phase 4 demo, 5 of 12 villagers changed activity between 06:05 and 13:00, after sleeping in the tavern.
- `debug("schedules")` prints every NPC's `activity@anchor`.
