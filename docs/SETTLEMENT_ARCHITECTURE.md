# Settlement architecture (Willowbrook)

Willowbrook is the first settlement. It is a **separate runtime-built area**, like the
Old Mine. It sits at `VillageArea.ORIGIN = (300, 0, 0)`, far from the forest region, and
the player reaches it through a transition. Everything about the village comes from
data:

| File | Contents |
|---|---|
| `data/phase4/settlements.json` | Settlement id, name, safe-zone flag, discovery XP, reputation thresholds and tier names, resident NPC ids, and named locations (street and interiors). |
| `data/phase4/village_willowbrook.json` | Layout in metres relative to the origin: buildings (rect, height, wall and trim textures, roof style and colour, door, sign, awning, interior id), lanes (cobble and dirt polylines), plazas, fields, dock, river line, props/decor, and per-area anchors (named points NPCs walk to). Doors link an outside anchor to an inside anchor; `safe_x` sets the guarded zone. |

## Building the area
`scripts/civilization/world/village_area.gd` builds the following once, at setup:
- **Ground**: grass planes and colliders split north and south of the river, with cobble and dirt lane strips.
- **River**: a flowing water shader, a `FishingZone` that uses the Phase 3 river fish table, banks and a dock.
- **Buildings**:
  - walls, timber trim, sloped roofs, awnings, signs and windows;
  - static parts are merged per material through `MeshBatch`, so the whole street is a few dozen draw calls.
- **Props**: well, noticeboard, stalls, stage, fences, windmill, field crops.
- **Interiors**: four enterable rooms (General Store, Blacksmith, The Mossy Tankard, Adventurers' Guild) at `(300|330|360|390, 0, 200)`. Each has counters and furniture, a dark backdrop, and a "Leave" door.

There are **no fake doors**. Every building door that the layout marks with `interior` is a `CivInteractable` that leads into its room. Doors without an interior are plain wall texture, not doors.

## Moving between areas
`Civilization` holds `area`, which is one of:
- `""` (outside, in the forest region);
- `"village"`;
- an interior id.

All moves go through `_transition`, which:
1. fades;
2. calls `set_area`, which sets camera bounds, weather (no rain indoors) and the NPC active area;
3. teleports the player;
4. fades back.

The area is set **before** the teleport, so the camera never snaps across the old bounds.

The entry points:
- the road sign "Travel to Willowbrook" near the ruins → gate path in the region;
- the village gate;
- building doors.

Both world positions are saved. On load, the area is derived from the player's position.

## Safe zone and guards
- `settlement.safe_zone` with `safe_x`: enemies (only Forest Threat ever brings any) are clamped outside the gate line.
- The guard Rook patrols and strikes hostiles. His hits carry the villager as attacker, so `Enemy._die` grants **no XP or loot** for guard kills.
- Villagers have no hurtbox, so the player can't harm them (no friendly fire by construction). `Factions.hostile(a, b)` is the data-driven pair table for any future targeting.

## Discovery
- The first arrival grants discovery XP once (`add_once_xp("discover_willowbrook")`).
- It emits `GameEvents.discovered(&"willowbrook")` and shows the title card.
- The journal map then shows the village and its street map.
