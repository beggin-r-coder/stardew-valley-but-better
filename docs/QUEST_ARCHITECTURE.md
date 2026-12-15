# Quest architecture

## States (8)
`UNAVAILABLE → AVAILABLE → ACCEPTED → IN_PROGRESS ⇄ READY → COMPLETED`, plus `FAILED` (time limit) and `ABANDONED` (can be accepted again).
- **Availability** is re-evaluated from `requires`: `quests`, `level`, `relationship`, `reputation`, `guild`.
- **READY** is re-evaluated whenever items change. Dropping a delivery item moves the quest back to IN_PROGRESS.

## Objectives are event-driven
`GameEvents` (an autoload) is the single fact bus. Each existing system emits one line into it:

| Fact | Emitted by |
|---|---|
| `enemy(id, by_player, pos)` | `Enemy._die` (once) |
| `gathered`, `mined` | `ResourceNode` (ore-tagged yields count as mined) |
| `harvested` | `FarmManager` |
| `fished` | `FishingState` |
| `crafted` | `Game._on_crafted`, `WorldSystems._on_job_completed` |
| `built` | `BuildMode` |
| `discovered`, `entered` | `DiscoveryArea`, mine entry, village arrival |
| `talked`, `item_bought`, `item_sold`, `item_delivered`, `service_used`, `slept`, `day_started` | Civilization and its services |

`Civilization._on_fact` forwards each fact to `QuestService.on_event` and `GuildService.on_event`. `QuestService.OBJECTIVE_EVENTS` maps objective types to the fact kinds they count.

## Item semantics: the three cases are distinct
| Type | Meaning | Checked |
|---|---|---|
| `collect` | **possessed**: have N in the bag at turn-in (nothing taken) | live from the inventory |
| `acquire` | **obtained after accepting**: gathered, crafted, harvested, fished, mined, bought or looted | counted from facts; items owned before don't count |
| `deliver` | **handed over**: N taken from the bag at turn-in | live; removed atomically (all present, or nothing is taken) |

Facts that happened before acceptance still count for `discover` and `reach` (a ruin found earlier) and for `complete_quest`.

## Rewards exactly once
- `QuestService.turn_in` returns the rewards only on the READY → COMPLETED step and marks the record `rewarded`.
- `Civilization.turn_in_quest` refuses a completed quest ("Already handed in"). This was found and fixed by the Phase 4 demo, where a second call returned ok without rewards but re-emitted the completion fact.
- `apply_rewards`:
  - gold goes through the wallet;
  - XP goes through `add_once_xp` with a per-quest key, so even a replayed save can't grant it twice;
  - items, reputation, relationship, guild points, blueprint unlocks and rumours are applied in turn.
- **Items that don't fit are held as pending.** "Collect held rewards" appears at any villager. They are never lost and never doubled.

## Content
15 quests in `data/phase4/quests.json`:
- **Main/side chain**: New Arrival → Tools of the Trade → Beneath the Forest → Hammer and Flame (Garrick).
- **Other quests**: Farmer's Beginning, River's Bounty, Village Supplier, Trouble in the Woods → Boar Problem, Herbal Remedies, A Place to Call Home, A Warm Meal, Forgotten Ruins → Corrupted Grove (guild), and A Friend of Willowbrook (needs Respected).

## UI
- **Journal → Quests**:
  - lists active and completed quests;
  - shows objectives with live progress, rewards and the turn-in hint;
  - Track/Untrack and Abandon buttons;
  - a toggle for **optional quest markers** (`!` offers, `?` ready over villagers).
- **HUD tracker**: the tracked quest, objective checkboxes and "→ Return to X". Tapping it opens the journal.
