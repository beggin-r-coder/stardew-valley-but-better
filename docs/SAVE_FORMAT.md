# Save format (version 3)

Saves are JSON at `user://saves/<slot>.json`, written atomically: a temp file is written, then replaces the save, and the previous good save is kept as `.bak` and used if the main file is corrupt. Saves are validated on load. `SaveService.migrate` upgrades old versions in place, and `_sanitize` repairs out-of-range values instead of rejecting a save.

```
{
  "save_version": 3,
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
    "location":   "surface" | "mine",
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

## Robustness rules
- Unknown item ids are skipped when loading inventories and containers.
- Unknown buildables stay in the records but are not shown.
- An unknown crop becomes bare soil.
- An unknown recipe in a queue returns its ingredients to the output.
- Ids continue after the highest loaded id, so new pieces never collide.
- Time does not pass while the game is closed, unless `offline_progress` is on (capped at 72 h).

## Tested
- Unit tests: the full v2 sample migration, idempotency, sanitising, and round trips through JSON for structures, farm, production, inventory (durability and charge) and buffs. The Phase 2 save tests still pass.
- Phase 3 demo: save → menu → reset → continue, then compare structures, chest contents, plots, station fuel, inventory, day, hunger and door state.
