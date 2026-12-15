class_name ItemStack
extends RefCounted
## A quantity of one item type occupying a single inventory slot, plus per-instance
## state: durability (tools/weapons with ItemDefinition.max_durability) and charge
## (watering can water). Both are -1 when the item does not use them. Items that
## carry state are unstackable (max_stack_size 1), so stacks never merge state.

var item: ItemDefinition
var quantity: int = 0
var durability: int = -1
var charge: int = -1


func _init(p_item: ItemDefinition = null, p_quantity: int = 0) -> void:
	item = p_item
	quantity = p_quantity
	if item:
		if item.has_durability():
			durability = item.max_durability
		if item.max_charge > 0:
			charge = item.max_charge


func is_empty() -> bool:
	return item == null or quantity <= 0


## True for a worn-out tool: it stays in the bag (repairable) but provides nothing.
func is_broken() -> bool:
	return durability == 0


func has_state() -> bool:
	return durability >= 0 or charge >= 0


func space_left() -> int:
	return 0 if item == null else item.max_stack_size - quantity


func can_merge(other_item: ItemDefinition) -> bool:
	return item != null and other_item != null and item.id == other_item.id and quantity < item.max_stack_size


func duplicate_stack() -> ItemStack:
	var s := ItemStack.new(item, quantity)
	s.durability = durability
	s.charge = charge
	return s


func durability_fraction() -> float:
	if durability < 0 or item == null or item.max_durability <= 0:
		return 1.0
	return clampf(float(durability) / item.max_durability, 0.0, 1.0)


func to_dict() -> Dictionary:
	var d := {"id": String(item.id), "qty": quantity}
	if durability >= 0:
		d["dur"] = durability
	if charge >= 0:
		d["chg"] = charge
	return d


## Restores per-instance state from a save entry (values are clamped).
func apply_state(d: Dictionary) -> void:
	if item.has_durability() and d.has("dur"):
		durability = clampi(int(d["dur"]), 0, item.max_durability)
	if item.max_charge > 0 and d.has("chg"):
		charge = clampi(int(d["chg"]), 0, item.max_charge)
