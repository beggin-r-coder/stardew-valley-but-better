# Settlement events

Events are data (`data/phase4/events.json`), evaluated by `EventService.evaluate(now_h, weather)` from `Civilization.simulate`. Because they are a pure function of day, hour and weather plus a stable hash for chance-based events, they are deterministic across reloads.

| Event | Trigger | Effects | Join |
|---|---|---|---|
| Market Day | every 7 days (offset 3), 08–16 | buy ×0.9, sell ×1.1, villagers gather at the square | buy or sell during it: +5 reputation, +3 relationship with the villagers present |
| Travelling Merchant | every 5 days (offset 2), 08–18 | Niko's wagon opens (rare stock) | — |
| Harvest Gathering | every 14 days (offset 6), 16–22 | crops sell ×1.2, villagers celebrate at the stage; banner "Harvest Gathering — Today Only!" | walk to the stage: +15 reputation, +5 relationship |
| Supply Shortage | 20 % chance per day from day 4, 06–22 | planks and bread cost more and sell for more | — |
| Forest Threat | 20 % chance per day from day 5, 18–24 | slimes appear on the road outside the gate; Rook defends; the safe zone holds | defeat one while it is on: joins (+reputation) |

## Rules
- **Priority** decides which banner shows when several events overlap. Price effects multiply together.
- **Banners**: the HUD title appears once per event instance (`announced[instance_key]`).
- **Joining** happens once per instance (`joined["market_day@<day>"]`) and is saved, with a bounded history of 14 days.
- **Debug**: `debug("event")` cycles through the events and forces each for 4 hours (`EventService.force`). The F3 panel has a button.
- **Noticeboard**: shows today's and upcoming events, so players can plan.

## Rumours and discovery
- **Rumours** (`rumors.json`) are bought from Lyra (5 gold) or come from dialogue and quest rewards. `RumorLog` keeps them in the order heard.
- A rumour may `reveal` a location. The journal map then shows a "?" at that place until it is discovered.
- **Journal → Rumours** lists them.
