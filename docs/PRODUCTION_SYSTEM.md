# Production, cooking and smelting

Code: `scripts/production/`
- `ProductionState`: one station's queue, fuel and output.
- `ProductionService`: registry plus simulation.
- `ProductionStation`: the interaction.

UI: `scripts/ui/production_panel.gd`.

## Model
Recipes with `processing_hours > 0` are processing recipes. They are listed per station by `Registry.processing_recipes_for` and can also run at `alt_stations` (e.g. campfire food at the stove). Instant recipes (tools) still use the Phase 2 crafting panel.

Each station has a `ProductionState`:
- `queue` holds up to 6 jobs, as `{recipe, progress hours, taken ingredients}`;
- `fuel` has 2 slots and accepts only items with `fuel_hours`;
- `output` has 6 slots.

Behaviour:
- **Ingredients are taken when queued.** Cancelling returns exactly what was taken, or fails if the bag is full.
- Jobs run in order. Fuelled recipes (`requires_fuel`) burn fuel only while working: one fuel item at a time, `burn_left` hours each. An idle station burns nothing.
- When the output can't take a finished item, the job stalls with status "Output full": no loss and no fuel burned. It resumes once there is room.
- Simulation runs in `WorldSimulation` passes (every 0.1 h, and in one pass when sleeping), so a station finishes overnight exactly as if you had waited.
- The panel calls `flush()` every 0.5 s while open, so progress bars move in real time.
- Demolishing a station returns its output, fuel and queued ingredients to the bag first, or refuses.

## Stations and recipes
| Station | Fuel | Recipes |
|---|---|---|
| Cooking fire / campfire | yes | roasted fish (any `#fish`), cooked meat, baked potato, roasted carrots |
| Cooking pot | yes | vegetable soup, herbal tea, hunter's stew |
| Stove (level 3) | yes | bread, adventurer's meal, berry tart, plus all campfire and pot recipes |
| Furnace | yes | copper ingot (0.75 h), iron ingot (1 h), charcoal |
| Sawmill | no | planks |
| Workbench / anvil | – | instant tool recipes (hoe, can, copper/iron tools) |

Fuel values (hours per item): wood 0.5, planks 0.4, coal 2, charcoal 2.5.

## Food and buffs
- Food restores hunger (`restores_hunger`), may heal, and may apply a buff.
- `BuffSystem` allows at most 3 active buffs:
  - the same buff refreshes its duration;
  - within a group, a stronger tier replaces a weaker one and a weaker one is refused;
  - the oldest buff is dropped when full.
- Buffs are stat modifiers (attack, defense, speed, stamina regen, hunger rate, health regen).
- Buffs expire in real time, are cleared by sleeping, and are saved.
- The 6 buffs are nourished, hearty, adventurer, soothing, brisk and hunter.

## Tested
- Unit tests:
  - wrong station, ingredients taken, no fuel → no progress, non-fuel rejected;
  - exact fuel hours, one output per processing span, idle burns nothing;
  - queue limit, exact cancel refund, collect;
  - a sawmill with no fuel;
  - output-full stall with no fuel burn while stalled;
  - persistence of queue, progress and fuel;
  - demolish refund and refusal with a full bag;
  - buff refresh, group replacement, expiry, save and cap.
- Phase 3 demo: fish cooked in real time at a built cooking fire, collected and eaten (hunger and buff); 6 copper smelts at a built furnace with the queue limit and cancel; a copper pickaxe made at a built anvil.
