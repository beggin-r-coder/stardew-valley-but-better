# Relationships and settlement reputation

These are two independent tracks: **relationship** is per NPC, **reputation** is per settlement. Neither changes the other implicitly. A quest reward lists each separately.

## Relationships (`scripts/civilization/relationships.gd`, `data/phase4/gifts.json`)
- Points are integers, clamped to [-200, 1000].
- Tiers:

  | Tier | Name | Points from |
  |---|---|---|
  | 0 | Stranger | 0 |
  | 1 | Acquaintance | 60 |
  | 2 | Friendly | 180 |
  | 3 | Trusted | 400 |
  | 4 | Close friend | 700 |

- **Talking**: +6, once per NPC per in-game day. The first meeting is recorded before the counter increments, so first-meeting lines show exactly once.
- **Gifts**:
  - points by taste: loved +45, liked +25, neutral +8, disliked −20;
  - tastes come from the NPC's `gifts` lists (items and tags);
  - limits: 1 gift per NPC per day and 2 per week;
  - the item is consumed only if the gift is accepted;
  - tools and durable gear can't be given.
- **Quests and events**: quest rewards name NPCs explicitly (`"relationship": {"rowan": 20}`). Joining an event gives a small bonus to the NPCs present.
- **Effects**:
  - shop discounts of 0/2/4/7/10 % by tier;
  - dialogue branches (`tier_min`);
  - stock locks (`min_rel`).

## Reputation (`scripts/civilization/reputation.gd`)
- Tiers:

  | Tier | Name | Points from |
  |---|---|---|
  | 0 | Unknown | 0 |
  | 1 | Recognized | 100 |
  | 2 | Respected | 300 |
  | 3 | Honored | 600 |
  | 4 | Local hero | 1000 |

- **Sources**:
  - quest rewards (10–60);
  - claimed guild contracts (+4 each);
  - joining events (Market Day +5, Harvest Gathering +15).
- **Effects**:
  - shop discounts of 0/2/5/8/12 %;
  - sale bonus of half of that;
  - stock locks (`min_rep`, e.g. tomato seeds at Recognized, with the reason shown in the shop);
  - quest requirements (`"reputation": 2`).
- `tier_reached` fires once per tier, for the HUD title.

## Persistence and UI
- Both tracks are saved in `world.civ`.
- Journal → People shows the portrait, tier, points to the next tier and where to find each person now.
- Journal → Willowbrook shows the reputation bar.
