# Fishing system

Code: `scripts/fishing/`
- `FishingState`: a player state.
- `FishingService`: pure loot rules.
- `FishingZone`: an Area3D on physics layer 4.
- `FishDefinition` and `FishingZoneDefinition`.

## Flow (one player state)
`AIMING → CASTING → WAITING → BITE → REELING → SUCCESS | FAILURE`, plus `CANCELLED`.

1. Use the rod (hotbar). A marker sweeps; press Use to cast at it. Casting needs a `FishingZone` under the marker and stops at the zone's `surface_y`.
2. Wait. The bite delay is rolled from the zone (`bite_min`/`bite_max`) and is shorter in rain. When the bobber dips, press within the fish's bite window.
3. Reel. Hold Use to reel; release to let the line slack. Tension must stay out of the red; progress fills while reeling. Bigger and rarer fish pull harder.
4. Result. A fish is added (or dropped if the bag is full). The rod loses 1 durability, XP is granted and `fish_caught` is emitted.

Moving, dodging, being hit or switching item cancels the state. `exit()` always removes the bobber and line, so combat can interrupt fishing and nothing is granted twice. The HUD fish meter reads the message, phase, tension and progress from the state. The controls are identical on keyboard, controller and touch.

## Loot rules (`FishingService.candidates/roll`)
- A fish must list the zone's `kind` in its `habitats`.
- `active_time`: `day` is 06:00–20:00; `night` is the rest.
- `weather = rain` fish need rain.
- `min_rod_tier`: the copper rod is tier 2.
- Weight = `weight × zone multiplier`. Rare fish are boosted at night (`night_rare_mult`) and in rain (×1.5).

| Fish | Habitats | Time | Rod | Weight |
|---|---|---|---|---|
| Minnow | river, pond, lake | any | – | 40 |
| River perch | river | day | – | 30 |
| Carp | pond | any | – | 22 |
| Trout | river | any | – | 18 |
| Catfish | pond, lake | night | – | 16 |
| Silverfin (rare) | river, lake | night | copper | 5 |

## Zones
| Zone | Where |
|---|---|
| River | box zones along every river segment except the bridge, built by `SurfaceFeatures` from the ground-surface map |
| Spring Pond | a generated pond with a stone rim near the farm area (first flat candidate site) |
| Underground lake | in the Old Mine |

## Tested
- Unit tests:
  - habitat, time and rod-tier rules;
  - 400 seeded rolls all valid with variety;
  - no zone → no fish;
  - bite delay range.
- Phase 3 demo: a real cast at the pond through the player state, with `force_bite` to skip the random wait (labelled in the log), reeling via the Use action, rod wear.
