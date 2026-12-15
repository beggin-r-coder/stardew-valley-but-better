class_name Equipment
extends Node
## Equipped items. Moving an item between the bag and a slot is a transaction: it
## either completes fully or leaves both untouched (no duplication, no loss).
## Every slot's ItemDefinition.stat_bonuses is pushed to CharacterStats under its own
## modifier source ("equip_<slot>"), and CharacterStats recomputes from scratch, so a
## bonus is applied exactly once however many times equip/load runs.
##
## Slots: only those that exist in the game are listed in SLOTS (no off hand: every
## weapon is one-handed and shields are out of scope), so the UI never shows dead slots.

signal changed(slot: StringName)

const SLOTS: Array[StringName] = [&"main_hand", &"head", &"body", &"accessory"]
const SLOT_NAMES := {&"main_hand": "Main hand", &"head": "Head", &"body": "Body", &"accessory": "Accessory"}

var items: Dictionary = {}  # slot -> ItemDefinition
var stats: CharacterStats
var inventory: Inventory
var level_provider: Callable  # () -> int


func setup(p_stats: CharacterStats, p_inventory: Inventory, p_level: Callable) -> void:
	stats = p_stats
	inventory = p_inventory
	level_provider = p_level


func get_item(slot: StringName) -> ItemDefinition:
	return items.get(slot)


func weapon() -> WeaponDefinition:
	return items.get(&"main_hand") as WeaponDefinition


## Empty string when allowed, otherwise a player-facing reason.
func can_equip(item: ItemDefinition) -> String:
	if item == null or not item.is_equippable():
		return "That can't be equipped"
	if not SLOTS.has(item.equipment_slot):
		return "No slot for that item"
	var lvl := int(level_provider.call()) if level_provider.is_valid() else 1
	if item.required_level > lvl:
		return "Requires level %d" % item.required_level
	return ""


## Equips the item in bag slot `index`. The previously equipped item returns to the bag.
func equip_from_inventory(index: int) -> String:
	var stack := inventory.get_slot(index)
	if stack == null:
		return "Nothing there"
	var item := stack.item
	var reason := can_equip(item)
	if reason != "":
		return reason
	var slot := item.equipment_slot
	var old: ItemDefinition = items.get(slot)
	if not inventory.remove_from_slot(index, 1):
		return "Nothing there"
	if old != null and not inventory.add_item_atomic(old, 1):
		inventory.add_item_atomic(item, 1)  # roll back: the slot we just freed takes it back
		return "Inventory full"
	items[slot] = item
	_apply(slot)
	changed.emit(slot)
	return ""


func unequip(slot: StringName) -> String:
	var item: ItemDefinition = items.get(slot)
	if item == null:
		return ""
	if not inventory.add_item_atomic(item, 1):
		return "Inventory full"
	items.erase(slot)
	_apply(slot)
	changed.emit(slot)
	return ""


func _apply(slot: StringName) -> void:
	if stats == null:
		return
	var item: ItemDefinition = items.get(slot)
	stats.set_modifier(StringName("equip_%s" % slot), item.stat_bonuses if item else {})


func reapply_all() -> void:
	for s in SLOTS:
		_apply(s)


func clear() -> void:
	items.clear()
	reapply_all()
	for s in SLOTS:
		changed.emit(s)


# ------------------------------------------------------------------ persistence
func to_dict() -> Dictionary:
	var d := {}
	for s in items:
		d[String(s)] = String((items[s] as ItemDefinition).id)
	return d


func load_dict(d: Dictionary, resolver: Callable) -> void:
	items.clear()
	for k in d:
		var slot := StringName(str(k))
		if not SLOTS.has(slot):
			continue
		var item: ItemDefinition = resolver.call(StringName(str(d[k])))
		if item != null and item.equipment_slot == slot:
			items[slot] = item
	reapply_all()
	for s in SLOTS:
		changed.emit(s)
