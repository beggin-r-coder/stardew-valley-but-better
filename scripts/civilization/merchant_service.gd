class_name MerchantService
extends RefCounted
## Runtime state and trade rules for every merchant (definitions in CivData).
##
## Per merchant: stock (float, so fractional daily restock accumulates), per-item
## demand (rises as the player buys, raising prices) and saturation (falls as the
## player sells, lowering what the merchant pays), all recovering toward 1 over
## game days. Restocking is analytic: one multiply per stock entry for any span of
## time, so sleeping a week costs the same as an hour (WorldSimulation).
##
## Anti-exploit guarantees (tested in tests/phase4_tests.gd):
##  * every sell price is strictly below the lowest buy price of that item anywhere
##    (no buy -> resell profit), whatever the modifiers
##  * buy and sell are atomic: gold, stock and inventory change together or not at all
##  * stock and restock timestamps are saved; loading never restocks
##  * quantities are validated (1..max_trade_quantity), stock never goes negative

signal traded(merchant_id: StringName, item_id: StringName, qty: int, gold: int, bought: bool)

const RESTOCK_INTERVAL_H := 1.0

var state: Dictionary = {}   # merchant id -> {"stock": {item: float}, "demand": {}, "sat": {}, "last": hours}
var cfg: Dictionary = {}


func setup(p_cfg: Dictionary, now_h: float) -> void:
	cfg = p_cfg
	for id in CivData.merchants:
		if not state.has(id):
			state[id] = _fresh(CivData.merchants[id], now_h)


func _fresh(m: MerchantDefinition, now_h: float) -> Dictionary:
	var st := {}
	for s in m.stock:
		st[StringName(str(s.item))] = float(s.get("base", 0))
	return {"stock": st, "demand": {}, "sat": {}, "last": now_h}


func stock_of(mid: StringName, item_id: StringName) -> int:
	var s: Dictionary = state.get(mid, {}).get("stock", {})
	return int(floor(float(s.get(item_id, 0.0)) + 0.0001))


# ------------------------------------------------------------------ prices
## ctx: {"rep_tier": int, "rel_tier": int, "mods": {buy_mult, sell_mult, buy_mult_items,
##       sell_mult_items, sell_mult_tags}}
func buy_price(mid: StringName, item: ItemDefinition, ctx: Dictionary, extra_demand := 0.0) -> int:
	var m: MerchantDefinition = CivData.merchants.get(mid)
	if m == null or item == null or item.value <= 0:
		return 0
	var st: Dictionary = state.get(mid, {})
	var e := m.stock_entry(item.id)
	var mx := maxf(float(e.get("max", 1)), 1.0)
	var have := float(st.get("stock", {}).get(item.id, 0.0))
	var scarcity := 1.0 + float(cfg.get("scarcity_weight", 0.3)) * clampf(1.0 - have / mx, 0.0, 1.0)
	var demand := minf(float(st.get("demand", {}).get(item.id, 1.0)) + extra_demand, float(cfg.get("demand_ceiling", 1.3)))
	var mods: Dictionary = ctx.get("mods", {})
	var ev := float(mods.get("buy_mult", 1.0)) * float(mods.get("buy_mult_items", {}).get(String(item.id), 1.0))
	var rep_d := _disc("reputation_discount", int(ctx.get("rep_tier", 0)))
	var rel_d := _disc("relationship_discount", int(ctx.get("rel_tier", 0)))
	var base := float(item.value) * m.sell_markup
	var p := base * demand * scarcity * ev * (1.0 - rep_d) * (1.0 - rel_d)
	p = clampf(p, base * float(cfg.get("price_min", 0.8)), base * float(cfg.get("price_max", 1.6)))
	return maxi(int(round(p)), 1)


## Lowest price any merchant could ever charge for this item (all discounts, low
## demand, full stock). Sell prices are capped strictly below it.
func floor_buy_price(item: ItemDefinition) -> int:
	var lo := INF
	for m: MerchantDefinition in CivData.merchants.values():
		lo = minf(lo, float(item.value) * m.sell_markup * float(cfg.get("price_min", 0.8)))
	if lo == INF:
		lo = float(item.value)
	return maxi(int(floor(lo)), 1)


## Price paid for one unit, rounded for display. Trades sum the fractional unit
## prices and round once, so cheap goods (wood at 1 gold) still add up when sold in
## bulk instead of flooring every unit to 0.
func sell_price(mid: StringName, item: ItemDefinition, ctx: Dictionary, durability_frac := 1.0, extra_sat := 0.0) -> int:
	return roundi(sell_unit(mid, item, ctx, durability_frac, extra_sat))


## Fractional unit sale price, capped below the cheapest price any merchant would
## ever ask (so buying back and reselling can never make a profit).
func sell_unit(mid: StringName, item: ItemDefinition, ctx: Dictionary, durability_frac := 1.0, extra_sat := 0.0) -> float:
	var m: MerchantDefinition = CivData.merchants.get(mid)
	if m == null or not m.buys(item):
		return 0.0
	var st: Dictionary = state.get(mid, {})
	var sat := maxf(float(st.get("sat", {}).get(item.id, 1.0)) - extra_sat, float(cfg.get("saturation_floor", 0.55)))
	var mods: Dictionary = ctx.get("mods", {})
	var ev := float(mods.get("sell_mult", 1.0)) * float(mods.get("sell_mult_items", {}).get(String(item.id), 1.0))
	for t in item.tags:
		ev *= float(mods.get("sell_mult_tags", {}).get(t, 1.0))
	var rep_bonus := 0.5 * _disc("reputation_discount", int(ctx.get("rep_tier", 0)))
	var base := float(item.value) * m.buy_ratio
	var p := base * sat * ev * (1.0 + rep_bonus)
	p = clampf(p, base * float(cfg.get("sell_min", 0.5)), base * float(cfg.get("sell_max", 1.3)))
	p *= clampf(durability_frac, 0.0, 1.0)
	return clampf(p, 0.0, float(floor_buy_price(item) - 1))


func _disc(key: String, t: int) -> float:
	var a: Array = cfg.get(key, [0.0])
	return float(a[clampi(t, 0, a.size() - 1)]) if not a.is_empty() else 0.0


# ------------------------------------------------------------------ checks
## "" when the player may buy `qty` now, else the reason shown in the shop.
func buy_block_reason(mid: StringName, item_id: StringName, qty: int, ctx: Dictionary, inv: Inventory, wallet: Wallet) -> String:
	var m: MerchantDefinition = CivData.merchants.get(mid)
	var item := Registry.get_item(item_id)
	if m == null or item == null:
		return "Not sold here"
	if qty < 1 or qty > int(cfg.get("max_trade_quantity", 99)):
		return "Invalid quantity"
	var e := m.stock_entry(item_id)
	if e.is_empty():
		return "Not sold here"
	if int(ctx.get("rep_tier", 0)) < int(e.get("min_rep", 0)):
		var def: SettlementDefinition = CivData.settlements.get(&"willowbrook")
		return "Requires reputation: %s" % (def.tier_names[int(e.min_rep)] if def else str(e.min_rep))
	if stock_of(mid, item_id) < qty:
		return "Out of stock" if stock_of(mid, item_id) == 0 else "Only %d in stock" % stock_of(mid, item_id)
	if not inv.can_add(item, qty):
		return "Not enough bag space"
	if not wallet.can_afford(total_buy(mid, item, qty, ctx)):
		return "Not enough gold"
	return ""


func total_buy(mid: StringName, item: ItemDefinition, qty: int, ctx: Dictionary) -> int:
	var step := float(cfg.get("demand_step", 0.04))
	var sum := 0
	for i in qty:
		sum += buy_price(mid, item, ctx, step * i)
	return sum


func total_sell(mid: StringName, item: ItemDefinition, qty: int, ctx: Dictionary, durability_frac := 1.0) -> int:
	var step := float(cfg.get("saturation_step", 0.05))
	var sum := 0.0
	for i in qty:
		sum += sell_unit(mid, item, ctx, durability_frac, step * i)
	return roundi(sum)


# ------------------------------------------------------------------ trades
## Atomic purchase. Returns {"ok": bool, "reason": String, "gold": int}.
func buy(mid: StringName, item_id: StringName, qty: int, ctx: Dictionary, inv: Inventory, wallet: Wallet) -> Dictionary:
	var why := buy_block_reason(mid, item_id, qty, ctx, inv, wallet)
	if why != "":
		return {"ok": false, "reason": why, "gold": 0}
	var item := Registry.get_item(item_id)
	var cost := total_buy(mid, item, qty, ctx)
	if not wallet.spend(cost, "buy:%s" % item_id):
		return {"ok": false, "reason": "Not enough gold", "gold": 0}
	if not inv.add_item_atomic(item, qty):
		wallet.add(cost, "refund")
		return {"ok": false, "reason": "Not enough bag space", "gold": 0}
	var st: Dictionary = state[mid]
	st.stock[item_id] = maxf(float(st.stock.get(item_id, 0.0)) - qty, 0.0)
	st.demand[item_id] = minf(float(st.demand.get(item_id, 1.0)) + float(cfg.get("demand_step", 0.04)) * qty,
		float(cfg.get("demand_ceiling", 1.3)))
	traded.emit(mid, item_id, qty, cost, true)
	GameEvents.note("bought")
	GameEvents.item_bought.emit(item_id, qty, mid)
	return {"ok": true, "reason": "", "gold": cost}


func sell_block_reason(mid: StringName, inv: Inventory, slot: int, qty: int, wallet: Wallet) -> String:
	var m: MerchantDefinition = CivData.merchants.get(mid)
	var st := inv.get_slot(slot)
	if m == null or st == null:
		return "Nothing to sell"
	if not m.buys(st.item):
		return "%s doesn't buy that" % m.display_name
	if qty < 1 or qty > st.quantity or qty > int(cfg.get("max_trade_quantity", 99)):
		return "Invalid quantity"
	if wallet.gold >= wallet.max_gold:
		return "Your purse is full"
	return ""


## Atomic sale from one inventory slot. Returns {"ok", "reason", "gold"}.
func sell(mid: StringName, inv: Inventory, slot: int, qty: int, ctx: Dictionary, wallet: Wallet) -> Dictionary:
	var why := sell_block_reason(mid, inv, slot, qty, wallet)
	if why != "":
		return {"ok": false, "reason": why, "gold": 0}
	var stack := inv.get_slot(slot)
	var item := stack.item
	var frac := 1.0
	if item.has_durability():
		frac = float(stack.durability) / float(item.max_durability)
	var gold := total_sell(mid, item, qty, ctx, frac)
	if not inv.remove_from_slot(slot, qty):
		return {"ok": false, "reason": "Nothing to sell", "gold": 0}
	wallet.add(gold, "sell:%s" % item.id)
	var st: Dictionary = state[mid]
	st.sat[item.id] = maxf(float(st.sat.get(item.id, 1.0)) - float(cfg.get("saturation_step", 0.05)) * qty,
		float(cfg.get("saturation_floor", 0.55)))
	var m: MerchantDefinition = CivData.merchants[mid]
	var e := m.stock_entry(item.id)
	if not e.is_empty() and frac >= 1.0:
		st.stock[item.id] = minf(float(st.stock.get(item.id, 0.0)) + qty, float(e.get("max", 0)))
	traded.emit(mid, item.id, qty, gold, false)
	GameEvents.note("sold")
	GameEvents.item_sold.emit(item.id, qty, mid)
	return {"ok": true, "reason": "", "gold": gold}


# ------------------------------------------------------------------ time
## WorldSimulation hook: restock and let demand / saturation drift back to 1.
func simulate(_from_h: float, to_h: float) -> void:
	for mid in state:
		var m: MerchantDefinition = CivData.merchants.get(mid)
		if m == null:
			continue
		var st: Dictionary = state[mid]
		var elapsed := to_h - float(st.get("last", to_h))
		if elapsed <= 0.0:
			st["last"] = to_h  # clock moved back (new game): never restock from it
			continue
		st["last"] = to_h
		var days := elapsed / 24.0
		for e in m.stock:
			var id := StringName(str(e.item))
			var cur := float(st.stock.get(id, 0.0))
			st.stock[id] = clampf(cur + float(e.get("restock_per_day", 0.0)) * days, 0.0, maxf(float(e.get("max", 0)), cur))
		var rec := float(cfg.get("recovery_per_day", 0.35)) * days
		for k in st.demand.keys():
			st.demand[k] = move_toward(float(st.demand[k]), 1.0, rec)
		for k in st.sat.keys():
			st.sat[k] = move_toward(float(st.sat[k]), 1.0, rec)


## Debug: fill every merchant to max stock.
func refresh_all() -> void:
	for mid in state:
		var m: MerchantDefinition = CivData.merchants.get(mid)
		for e in m.stock:
			state[mid].stock[StringName(str(e.item))] = float(e.get("max", 0))


func to_dict() -> Dictionary:
	var out := {}
	for mid in state:
		var st: Dictionary = state[mid]
		out[String(mid)] = {"stock": _sd(st.stock), "demand": _sd(st.demand), "sat": _sd(st.sat), "last": st.last}
	return out


static func _sd(d: Dictionary) -> Dictionary:
	var o := {}
	for k in d:
		o[String(k)] = snappedf(float(d[k]), 0.001)
	return o


func load_dict(d: Dictionary, now_h: float) -> void:
	state.clear()
	for id in CivData.merchants:
		var m: MerchantDefinition = CivData.merchants[id]
		var st := _fresh(m, now_h)
		var src: Variant = d.get(String(id))
		if src is Dictionary:
			for key in ["stock", "demand", "sat"]:
				if src.get(key) is Dictionary:
					for k in src[key]:
						var v := float(src[key][k])
						if is_nan(v) or is_inf(v):
							continue
						if key == "stock":
							var e := m.stock_entry(StringName(k))
							if e.is_empty():
								continue
							v = clampf(v, 0.0, float(e.get("max", 0)))
						else:
							v = clampf(v, 0.3, 2.0)
						st[key][StringName(k)] = v
			st["last"] = minf(float(src.get("last", now_h)), now_h)
		state[id] = st
