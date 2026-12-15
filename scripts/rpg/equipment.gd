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
## slot -> remaining durability, for equipped items that wear (ItemDefinition.max_durability).
## Carried over from / back to the bag stack, so equipping never repairs anything.
var durability: Dictionary = {}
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
	if is_broken(&"main_hand"):
		return null  # a broken weapon fights like bare hands until repaired
	return items.get(&"main_hand") as WeaponDefinition


func is_broken(slot: StringName) -> bool:
	return int(durability.get(slot, -1)) == 0


## Wears the item in `slot`. Returns true if this broke it.
func wear(slot: StringName, amount: int) -> bool:
	if not durability.has(slot) or int(durability[slot]) <= 0:
		return false
	durability[slot] = maxi(int(durability[slot]) - amount, 0)
	if int(durability[slot]) == 0:
		_apply(slot)
		changed.emit(slot)
		return true
	return false


## Repairs the equipped item to full. Returns false if there is nothing to repair.
func repair(slot: StringName) -> bool:
	var it: ItemDefinition = items.get(slot)
	if it == null or not it.has_durability() or int(durability.get(slot, it.max_durability)) >= it.max_durability:
		return false
	durability[slot] = it.max_durability
	_apply(slot)
	changed.emit(slot)
	return true


func _stack_for(slot: StringName) -> ItemStack:
	var it: ItemDefinition = items.get(slot)
	var st := ItemStack.new(it, 1)
	if durability.has(slot):
		st.durability = int(durability[slot])
	return st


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
	var old_stack := _stack_for(slot) if old != null else null
	var new_dur := stack.durability
	var taken := stack.duplicate_stack()
	taken.quantity = 1
	if not inventory.remove_from_slot(index, 1):
		return "Nothing there"
	if old_stack != null and not inventory.add_stack(old_stack):
		inventory.add_stack(taken)  # roll back: the slot we just freed takes it back
		return "Inventory full"
	items[slot] = item
	if new_dur >= 0:
		durability[slot] = new_dur
	else:
		durability.erase(slot)
	_apply(slot)
	changed.emit(slot)
	return ""


func unequip(slot: StringName) -> String:
	var item: ItemDefinition = items.get(slot)
	if item == null:
		return ""
	if not inventory.add_stack(_stack_for(slot)):
		return "Inventory full"
	items.erase(slot)
	durability.erase(slot)
	_apply(slot)
	changed.emit(slot)
	return ""


func _apply(slot: StringName) -> void:
	if stats == null:
		return
	var item: ItemDefinition = items.get(slot)
	stats.set_modifier(StringName("equip_%s" % slot), item.stat_bonuses if item and not is_broken(slot) else {})


func reapply_all() -> void:
	for s in SLOTS:
		_apply(s)


func clear() -> void:
	items.clear()
	durability.clear()
	reapply_all()
	for s in SLOTS:
		changed.emit(s)


# ------------------------------------------------------------------ persistence
func to_dict() -> Dictionary:
	var d := {}
	for s in items:
		d[String(s)] = String((items[s] as ItemDefinition).id)
	if not durability.is_empty():
		var dd := {}
		for s in durability:
			dd[String(s)] = int(durability[s])
		d["_dur"] = dd
	return d


func load_dict(d: Dictionary, resolver: Callable) -> void:
	items.clear()
	durability.clear()
	var dd: Dictionary = d.get("_dur", {}) if d.get("_dur") is Dictionary else {}
	for k in d:
		var slot := StringName(str(k))
		if not SLOTS.has(slot):
			continue
		var item: ItemDefinition = resolver.call(StringName(str(d[k])))
		if item != null and item.equipment_slot == slot:
			items[slot] = item
			if item.has_durability():
				durability[slot] = clampi(int(dd.get(String(slot), item.max_durability)), 0, item.max_durability)
	reapply_all()
	for s in SLOTS:
		changed.emit(s)
