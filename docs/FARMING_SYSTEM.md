# Farming system

Code: `scripts/farming/`
- `FarmManager`: plots, simulation and rendering.
- `FarmCursor`: interact-to-harvest target.
- `CropDefinition`.

Tool use: `scripts/core/tool_use.gd`.

## Plots are dictionaries
Farmland is a 1 m grid. Each plot is:

```
{x, z, y, h[4], moist, crop, prog, fert, harv, idle}
```

There are no nodes, bodies or timers per crop. `MAX_PLOTS = 150`.

**Rendering:** one MultiMesh for soil (a shader with a wet/dry tint) and one for crops. Crops use the generated 5-stage atlas `assets/environments/crops/crops.png`, billboarded toward the camera. The MultiMeshes rebuild only when something visible changes (stage or wetness). FarmManager also writes a 1 px-per-metre mask of tilled cells (`farm_mask` global). The grass shader collapses blades rooted on tilled soil, so plots stay visible through the meadow.

## Rules
- **Till** with the hoe. The cell must be:
  - inside the farm bounds and outside protected zones;
  - terrain, not too wet (`water_y + 0.12`) and not steep (≤ 0.32 m across the cell);
  - not under a building and clear of obstacles.

  Using the hoe on bare soil clears it.
- **Plant** seeds on empty tilled soil. One seed is used. Each crop lists the seasons it can be **sown** in (`seasons` in its `.tres`; empty means any season). Out of season the plot says so, for example "Tomato can only be planted in Summer". A crop already in the ground keeps growing when the season turns.
- **Winter** halves growth for crops that don't list winter. The plot reads "slowed by frost". Hardy crops (turnip, carrot) and the herb grow at full speed.
- **Water** with the watering can. Each use costs 1 charge (10 per can). The can is refilled at water.
- **Upgraded tools** are forged at the anvil. Each tool reaches the tile in front of the player and, by tier, more tiles along the farm grid:

  | Tool | Tier | Reach | Charge |
  |---|---|---|---|
  | Stone hoe, watering can | 1 / 0 | 1 tile | 10 |
  | Copper hoe, copper watering can | 2 | 3 tiles in a row | 25 |
  | Iron hoe, iron watering can | 3 | 3 × 3 patch | 50 |

  Every tile is checked on its own: blocked tiles are skipped. Tilling costs 6 stamina plus 2 per extra tile. Watering costs 1 charge per tile and stops when the can runs dry.
- Watering keeps the plot moist for the crop's `water_hours`. **Growth only advances while moist.** Rain soaks every plot.
- **Harvest** when mature, using the interact button on the plot or the API:
  - it is atomic: with a full bag nothing happens and the crop stays ready;
  - it may return a seed;
  - regrowing crops (tomato, herb) go back to `growth − regrow` hours, others leave empty soil.
- Untended bare soil reverts after 72 dry hours. Planted soil never reverts.

## Crops (data/crops)
| Crop | Growth (wet h) | Regrow | Sown in | Notes |
|---|---|---|---|---|
| Wheat | 30 | – | spring, summer, autumn | bread, seeds from fibre grass (20 %) |
| Carrot | 26 | – | spring, autumn, winter | hardy |
| Potato | 36 | – | spring, summer | |
| Tomato | 40 | 20 | summer | |
| Turnip | 20 | – | spring, autumn, winter | fastest, hardy |
| Medicinal herb | 28 | 18 | any | seeds from herb plants (30 %) |

A season lasts 7 days (`scripts/world/seasons.gd`): days 1–7 are spring, 8–14 summer, 15–21 autumn, 22–28 winter, then year 2 begins. Offline catch-up (`FarmManager.simulate`) applies the season of each simulated hour.

Seed sources:
- the one-time Farmer's Seed Box by the cottage;
- workbench recipes (1 crop → 2 seeds);
- bonus drops from fibre grass and herb plants.

## Tested
- Unit tests:
  - dry soil doesn't grow, growth equals wet hours, growth stops when dry;
  - rain;
  - stages;
  - untended soil reverting;
  - can charge persistence;
  - immature, full-bag and double harvests;
  - regrowth;
  - save/load and unknown crops.
- Phase 3 demo: till, plant, water with the real tool path, growth over a night of sleep, harvest via the interact button.
