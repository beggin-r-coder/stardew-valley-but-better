# Economy balance (Phase 4 first pass)

All values are data: `data/phase4/item_values.json` holds base values, `economy.json` the bounds, `merchants.json` the markup and ratios, and `services.json` the prices. These numbers are a starting point tuned on the scripted demo, **not** on play sessions.

## Reference values (gold)
| Group | Examples |
|---|---|
| Raw materials | wood 2, stone 2, fibre 2, herb 3, coal 5, copper ore 8, iron ore 14 |
| Processed | planks 5, rope 6, copper ingot 20, iron ingot 34 |
| Seeds | wheat/turnip 3, carrot 4, potato 5, tomato 6 |
| Food | bread 14, roasted fish 16, soup 22, hunter's stew 30, adventurer's meal 40 |
| Tools | hoe 15, stone axe/pick 18, fishing rod 20, copper tools 50, iron tools 90 |

## Merchant margins
| Merchant | Sells at | Buys at | Buys |
|---|---|---|---|
| Mira, General Store | ×1.25 | ×0.5 | materials, consumables, crops, fish, food |
| Garrick, Forge | ×1.3 | ×0.5 | ore, metal, weapons, tools, armour |
| Elara, Remedies | ×1.25 | ×0.55 | herbs, monster parts |
| Finn, Catch | ×1.25 | ×0.6 | fish |
| Tobias, Lumber | ×1.3 | ×0.5 | wood, planks, fibre, rope, stone |
| Lyra, Tavern | ×1.3 | ×0.45 | produce, cooked food |
| Niko, Wagon (visits) | ×1.45 | ×0.6 | gems, rare, monster |

## Services and fees
| Item | Price |
|---|---|
| Guild registration | 20 |
| Room | 20 per night |
| Hunter's stew at the table | 26 |
| Tea | 8 |
| Rumour | 5 |
| Repair | ⌈value × 0.6 × missing durability⌉, minimum 2 |
| Blueprints (Tobias) | 25–80 |

## Rewards
- **Quests**: 15 quests, 15–100 gold each, 470 gold in total over the whole chain, plus XP, items, reputation and relationship.
- **Contracts**:
  - reward = Σ per-unit gold within the target's range, capped at 400;
  - e.g. 6 slimes pay 33 gold and 18 guild points; 4 boars pay 41 gold and 22 points.

## Demo-measured flow (one in-game day, scripted)
- Start with 30 gold.
- Income: 20 wood earned +13, one fish +3, a contract +33, the first quest +20.
- Spending: 3 seeds −12, registration −20 (topped up in the demo), repair −6, stew −26, room −20.
- The player ends the first day near break-even, which is intended: Phase 4 gold should feel earned.

**Not yet verified:** long-session inflation and the price of a day's farming versus fishing. They need play-testing (see the backlog).
