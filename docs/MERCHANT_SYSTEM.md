# Merchant system

## Data (`data/phase4/merchants.json`)
```json
{"id": "general_store", "name": "Mira's General Store", "npc": "mira",
 "sell_markup": 1.25, "buy_ratio": 0.5,
 "buys_categories": ["material", "consumable"], "buys_tags": ["crop", "fish", "food"], "buys_items": [],
 "stock": [{"item": "turnip_seeds", "base": 12, "max": 20, "restock_per_day": 6},
           {"item": "tomato_seeds", "base": 6, "max": 10, "restock_per_day": 2, "min_rep": 1}],
 "travelling": false}
```
- **What a merchant buys** is the union of `buys_categories`, `buys_tags` and `buys_items`. Anything else is refused with "Mira's General Store doesn't buy that".
- **Stock entries** can lock behind `min_rep` (settlement tier) or `min_rel` (relationship tier). The shop shows the lock reason on the row.
- **Travelling merchants** (`travelling: true`, Niko) are open only while their event (`travelling_merchant`) is active.

## Runtime (`MerchantService`)
- State per merchant: `stock` (fractional), `demand`, `sat` (saturation), `last` (game hour of the last update). All of it is saved.
- `simulate(from_h, to_h)` is called by `WorldSimulation`. It restocks by `restock_per_day × elapsed days` and recovers demand and saturation towards 1.
- Restock is pure world time: it does not depend on frames, opening the shop, or reloading.
- Trades are atomic, with bounded dynamic prices; see `ECONOMY_ARCHITECTURE.md`.

## Shop UI (`scripts/ui/civ/shop_panel.gd`)
The layout follows the reference shop:
- **Tabs**: Buy, Sell and, for the smith, Repair.
- **Rows**: icon, name, stock, description, unit price.
- **Locked or unaffordable rows** are dimmed, with the reason.
- **Detail pane**: quantity −, +, ×5, the total ("Total" / "You get"), the reason the action is blocked, and a Confirm button.
- **Footer**: "Your Money" and the key hints.
- **Event banner**: "Event prices active" when a price event applies.

Input:
- touch: tap rows and buttons;
- keyboard: Tab switches tab, −/+ change the quantity, Enter confirms, Esc or I closes.

## Verified
- Unit tests cover: atomic buy and sell (bag full, purse full, out of stock), no buy/resell profit across all merchants, price bounds, saturation, durability scaling, restock only with world time, and save round-trip.
- The demo covers: sell wood to Tobias, buy seeds from Mira (stock 12 → 9), and see it back at 16 the next day; sell a fish to Finn; repair at Garrick; and a purchase during Market Day.
