# Economy architecture

## Gold (`scripts/civilization/wallet.gd`)
- Gold is an integer, clamped to [0, `max_gold` = 9 999 999]. `add` returns the amount actually added, so a full purse never "loses" a reward silently: the caller reports it.
- `spend` is all-or-nothing.
- **Ledger**: every change carries a reason (`sell:wood`, `buy:turnip_seeds`, `service:room`, `reward:quest_q_new_arrival`, `contract:c3`, `service:guild_registration`, ...), totalled per reason. `debug("economy")` prints it.
- Starting gold is 30 (`economy.json`). Gold is saved in `world.civ.gold`.

## Sources and sinks
| Sources | Sinks |
|---|---|
| Selling goods to merchants | Buying stock |
| Quest rewards (gold once) | Services: repair, meals, room, rumours, blueprints |
| Guild contracts | Guild registration fee |
| Event price bonuses | |

## Atomic trades (`merchant_service.gd`)
**Buy** runs these steps in order:
1. Check the block reason: closed, out of stock, locked by reputation or relationship, not enough gold, bag full, or invalid quantity.
2. Compute the total.
3. `wallet.spend`.
4. `inventory.add_item_atomic`. If that fails, the gold is refunded.
5. Update stock and demand.

**Sell** runs these steps in order:
1. Check the block reason: the merchant doesn't buy it, invalid quantity, or the purse is full.
2. Compute the total.
3. Remove the items from the slot.
4. `wallet.add`.
5. Update saturation. If the merchant also stocks this item and it is undamaged, the sold units return to the shelf.

Nothing is half-done: there is no state where items left the bag but no gold arrived, or the reverse.

## Price model
```
buy  = value × markup × demand × scarcity × event × (1 − rep_disc) × (1 − rel_disc)
       clamped to [0.8, 1.6] × value × markup, rounded, ≥ 1
sell_unit = value × buy_ratio × saturation × event × (1 + rep_bonus) × durability
       clamped to [0.5, 1.3] × value × buy_ratio, and < cheapest buy price anywhere
sell (qty) = round(Σ sell_unit over the quantity, saturation stepping per unit)
```
- **demand** rises 0.04 per unit bought, up to a ceiling of 1.3.
- **scarcity** is up to +30 % when the shelf is empty.
- **saturation** falls 0.05 per unit sold, down to a floor of 0.55.
- Demand and saturation recover 35 % per day.
- Fractional unit prices are summed and rounded once. Cheap goods (wood) therefore still pay a fair bundle price: 20 wood sells for 13 gold at Tobias. The per-unit cap still guarantees the anti-exploit rule.

## Anti-exploit rules (all unit-tested)
- **No buy → resell profit.** A unit's sale price is capped strictly below the lowest price any merchant could ever ask: every discount, an event at 0.9, a full shelf. A test checks every stocked item against every buyer, and a bulk test checks 20 wood.
- **Selling in bulk lowers the price.** Per-unit saturation applies inside the same trade.
- **Damaged gear is worth proportionally less.** A damaged item never refills the shelf.
- **Restock happens only with world time.** It is driven by `WorldSimulation` and needs elapsed game hours; reopening the shop or reloading the save gives nothing. A backwards clock (new game) resets the reference without restocking.
- **The room is paid once per night.** Asking again the same night is free.
- **Rewards are applied once** (see `QUEST_ARCHITECTURE.md`).
