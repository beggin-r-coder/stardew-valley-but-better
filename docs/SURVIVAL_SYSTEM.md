# Survival, weather, sleep and the mine

## Hunger and fatigue (`scripts/survival/survival.gd`)
Survival is a setting (`Settings.survival_mode`, in the pause-menu settings). It is simulated by `WorldSimulation`, so sleeping or skipping time drains hunger consistently.

| Mode | Hunger/h | Fatigue/h | Starvation |
|---|---|---|---|
| Off | 0 | 0 | – (bars hidden) |
| Relaxed | 2.2 | 2.6 | none |
| Adventure | 3.4 | 3.6 | none |
| Survival | 4.5 | 4.4 | 2 HP/h, never below 1 HP |

Effects are deliberately gentle and never instantly lethal:
- **Hunger.** Below 25 the player is "Hungry" and stamina regenerates at ×0.65. At 0 the player is "Starving" and regen is ×0.4.
- **Fatigue.** At 75 or more the player is "Tired" (−20 max stamina). At 92 or more they are "Exhausted" (−35 max stamina, −8 % speed).

Eating restores hunger. Sleeping clears fatigue and costs a little hunger (35 % of the normal rate for the hours slept, never below 5). The HUD shows Food and Rest bars under stamina, plus a status line.

## Sleep
- Beds, straw beds, and the campfire rest spot (from 21:00 to 04:30) all sleep.
- Sleep is refused with enemies nearby.
- Sleeping fades to black, then runs one `WorldSimulation.advance_hours` pass: crops, stations, regrowth, weather and survival all advance.
- Waking restores health and stamina, clears buffs, sets the checkpoint and autosaves.
- Before 18:00, sleeping is a 3-hour nap.

## Weather (`scripts/survival/weather_system.gd`)
- The states are Clear, Cloudy, Light rain, Heavy rain and Fog.
- A weighted Markov chain picks the next state every 3–7 game hours. It is seeded and saved, so a reload continues the same weather.
- Rain:
  - spawns one CPUParticles3D that follows the camera (amount scales with the quality preset);
  - dims the light through `DayNightController.weather_dim`;
  - waters every plot;
  - shortens fishing bite delays.
- Fog raises the fog density.
- Underground, weather is hidden but still simulated.

## Tool tiers and durability
- Tier 0 is wood, 1 stone, 2 copper, 3 iron.
- Resource nodes have `required_tier`:
  - iron, coal and copper deposits need stone (tier 1);
  - crystal needs copper (tier 2).
- A tool that is too weak shows "Needs a copper pickaxe or better".
- Tools and weapons lose 1 durability per use or hit. A broken tool (0) stays in the bag but is skipped by `best_tool`, so the next-best tool is used automatically. The HUD warns when a tool breaks.
- Durability can be turned off in settings (`Settings.tool_durability`).

## The Old Mine (`scripts/world/mine_area.gd`)
- A compact underground level built at runtime from an ASCII `LAYOUT`. It contains:
  - rock (one MultiMesh);
  - coal, copper, iron and crystal deposits;
  - stone rubble, torches, enemy spots and an underground lake fishing zone.
- The entrance is a timber-framed cave mouth near the farm area (`SurfaceFeatures`). Interacting with it fades out and teleports the player.
- While underground, the sun and sky are off, the player's lantern is on, camera bounds are set to the mine, and enemies spawn from the layout spots.
- The ladder brings the player back to the surface.
- Deposit depletion is saved and regrows through `ResourceRegrowth`.

## Tested
- Unit tests:
  - survival drain, eating, rest, save, and the off mode;
  - tool tiers;
  - broken tools skipped;
  - durability saved;
  - crystal needing tier 2.
- Phase 3 demo:
  - eating (hunger and buff);
  - entering the mine, mining copper, the crystal refusal, leaving;
  - sleeping in the built bed at 22:00 → 06:00 the next day, with checkpoint and crop growth.
