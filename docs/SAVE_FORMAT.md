# Save format (version 4)

Saves are JSON at `user://saves/<slot>.json`, written atomically: a temp file is written, then replaces the save, and the previous good save is kept as `.bak` and used if the main file is corrupt. Saves are validated on load. `SaveService.migrate` upgrades old versions in place, and `_sanitize` repairs out-of-range values instead of rejecting a save.

```
{
  "save_version": 4,
  "region_id": "verdant_wilds",
  "player":    { position, facing, stats, progression{level,xp,once}, equipment{...},
                 checkpoint[3], survival{hunger, fatigue}, buffs[{id, left}] },
  "inventory": { capacity, hotbar[], selected, slots[{id, qty, dur?, chg?}|null] },
  "world_time": { hour, day },
  "regions":   { "<id>": { nodes{persistent_id: state}, placed[] } },
  "world": {
    "structures": { next, records[{id, def, pos[3], rot, hp, slot, on, paid[[item,qty]], region, inv?}] },
    "farm":       { plots[{x, z, y, h[4], moist, crop, prog, fert, harv, idle}] },
    "production": { "<state id>": {station, queue[{r, p, taken}], fuel, out, burn, status} },
    "weather":    { kind, next, seed, steps },
    "mine":       { state{deposit ids: state} },
    "location":   "surface" | "mine" | "village" | "<interior id>",
    "civ": {                       // Phase 4 (Willowbrook)
      "gold": { gold, max, ledger{reason: total} },
      "relationships": { points{npc: n}, talks{npc: n}, last_talk_day{npc: day}, gift_log{npc: [days]} },
      "reputation": { points{settlement: n} },
      "merchants": { "<merchant>": { stock{item: f}, demand{item: f}, sat{item: f}, last } },
      "quests": { records{id: {state, progress[], accepted_h, rewarded, count}}, tracked, pending[], discovered{} },
      "guild": { registered, points, board_index, next_refresh_h, seed, next_id, contracts[{id, kind, ..., state}] },
      "events": { forced{}, joined{instance: true}, announced{instance: true} },   // last 14 days only
      "rumors": { known[], revealed{} },
      "npcs": { "<npc>": { area, anchor, pos[3], activity } },
      "blueprints": [ids], "room_night": n, "visited": bool, "area": "", "markers": bool
    },
    "saved_unix": <float>
  }
}
```

## Migration v2 → v3 (`_migrate_v3`)
- Phase 2 `placed` storage chests and campfire kits become construction records. Chests become `small_chest` with their contents in `inv`; kits become `campfire`. Positions are kept, and each records its item as `paid`, so demolishing refunds the item.
- Any other `placed` entry is kept untouched.
- Missing world sections, survival (100/0) and buffs ([]) are added.
- Migration is idempotent: migrating a v3 save changes nothing.
- Sanitising drops structure records with missing or non-finite positions and clamps hunger and fatigue.

## Migration v3 → v4 (`_migrate_v4`)
- Adds `world.civ = {}` when it is missing. Loading an empty block gives the defaults: 30 gold, no relationships, reputation or quests, merchants at base stock, a fresh guild board, and Willowbrook undiscovered.
- The location is kept as it was: the village did not exist in v3, so a v3 player is always on the surface or in the mine.
- Idempotent: migrating a v4 save changes nothing (unit-tested).
- Each service sanitises its own block on load. Unknown NPC, quest, merchant and item ids are dropped. Gold is clamped. Quest states outside the enum reset to AVAILABLE. Contracts with bad states are dropped.
- **The area is never trusted.** It is derived from the saved player position, so a hand-edited save can't place the player "inside" a room they aren't in.

## Robustness rules
- Unknown item ids are skipped when loading inventories and containers.
- Unknown buildables stay in the records but are not shown.
- An unknown crop becomes bare soil.
- An unknown recipe in a queue returns its ingredients to the output.
- Ids continue after the highest loaded id, so new pieces never collide.
- Time does not pass while the game is closed, unless `offline_progress` is on (capped at 72 h).

## Tested
- Unit tests: the full v2 sample migration, idempotency, sanitising, and round trips through JSON for structures, farm, production, inventory (durability and charge) and buffs. The Phase 2 save tests still pass.
- Phase 4 tests: v3 → v4 migration, idempotency, and a full civ round trip (gold, ledger, relationships, reputation, merchants, quests with pending rewards, guild board, events, rumours, NPC positions).
- Phase 4 demo: after a full in-game day, save → menu → reset → continue, then compare gold, reputation, a relationship, guild registration and points, quest state, the paid room night, merchant stock, rumours, the location (village), inventory and the villager count (12).
- Phase 3 demo: save → menu → reset → continue, then compare structures, chest contents, plots, station fuel, inventory, day, hunger and door state.

## Southreach

Version 4 accepts an optional frontier object with an independent generator version. See WORLD_PERSISTENCE.md. Saves made before Southreach continue with default geography. Keep backups when switching between game builds because an old client will not retain unknown frontier state.
