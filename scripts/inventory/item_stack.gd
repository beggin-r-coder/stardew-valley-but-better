class_name ItemStack
extends RefCounted
## A quantity of one item type occupying a single inventory slot.
## Future per-instance state (durability, enchantments, rolled stats) belongs here.

var item: ItemDefinition
var quantity: int = 0


func _init(p_item: ItemDefinition = null, p_quantity: int = 0) -> void:
	item = p_item
	quantity = p_quantity


func is_empty() -> bool:
	return item == null or quantity <= 0


func space_left() -> int:
	return 0 if item == null else item.max_stack_size - quantity


func can_merge(other_item: ItemDefinition) -> bool:
	return item != null and other_item != null and item.id == other_item.id and quantity < item.max_stack_size


func duplicate_stack() -> ItemStack:
	return ItemStack.new(item, quantity)


func to_dict() -> Dictionary:
	return {"id": String(item.id), "qty": quantity}
