class_name MerchantDefinition
extends RefCounted
## Immutable shop description (data/phase4/merchants.json). Stock levels, demand
## and restock timestamps are runtime state in MerchantService.

var id: StringName
var display_name := ""
var npc_id: StringName = &""
## [{"item": id, "base": n, "max": n, "restock_per_day": n, "min_rank": 0}]
var stock: Array = []
## The merchant buys items in these categories / with these tags from the player.
var buys_categories: PackedStringArray = []
var buys_tags: PackedStringArray = []
var buys_items: PackedStringArray = []
## Multiplier on base value when the player buys (a shop margin).
var sell_markup := 1.25
## Share of base value the merchant pays when the player sells.
var buy_ratio := 0.5
## Repair, blueprint, meal ... services offered at the counter.
var services: PackedStringArray = []
var restock_hours := 24.0
var travelling := false


static func from_dict(d: Dictionary) -> MerchantDefinition:
	var m := MerchantDefinition.new()
	m.id = StringName(str(d.get("id", "")))
	m.display_name = str(d.get("name", m.id))
	m.npc_id = StringName(str(d.get("npc", "")))
	m.stock = d.get("stock", []) if d.get("stock") is Array else []
	m.buys_categories = PackedStringArray(d.get("buys_categories", []))
	m.buys_tags = PackedStringArray(d.get("buys_tags", []))
	m.buys_items = PackedStringArray(d.get("buys_items", []))
	m.sell_markup = float(d.get("sell_markup", 1.25))
	m.buy_ratio = float(d.get("buy_ratio", 0.5))
	m.services = PackedStringArray(d.get("services", []))
	m.restock_hours = float(d.get("restock_hours", 24.0))
	m.travelling = bool(d.get("travelling", false))
	return m


func stock_entry(item_id: StringName) -> Dictionary:
	for s in stock:
		if StringName(str(s.get("item", ""))) == item_id:
			return s
	return {}


func buys(item: ItemDefinition) -> bool:
	if item == null or item.value <= 0 or item.category == ItemDefinition.Category.QUEST:
		return false
	if buys_items.has(String(item.id)):
		return true
	if buys_categories.has(ItemDefinition.Category.keys()[item.category].to_lower()):
		return true
	for t in item.tags:
		if buys_tags.has(t):
			return true
	return false


func validate() -> PackedStringArray:
	var e: PackedStringArray = []
	if buy_ratio >= sell_markup:
		e.append("%s: buy_ratio must be below sell_markup (no buy-resell profit)" % id)
	for s in stock:
		var it := Registry.get_item(StringName(str(s.get("item", ""))))
		if it == null:
			e.append("%s: unknown stock item %s" % [id, s.get("item")])
		elif it.value <= 0:
			e.append("%s: stock item %s has no value" % [id, it.id])
		if int(s.get("max", 0)) < int(s.get("base", 0)) or int(s.get("base", 0)) < 0:
			e.append("%s: bad stock limits for %s" % [id, s.get("item")])
	return e
