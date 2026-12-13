class_name Inventory
extends RefCounted
## Pure inventory model (no UI, no scene-tree access) - fully unit testable.
## Slots are either null (empty) or an ItemStack. The hotbar stores slot indices
## so assigning an item to the hotbar never duplicates it.

signal changed
signal slot_changed(index: int)
signal hotbar_changed

const NO_SLOT := -1

var capacity: int
var hotbar_size: int
var _slots: Array = []
var hotbar: PackedInt32Array = PackedInt32Array()
var selected_hotbar: int = 0


func _init(p_capacity: int = 24, p_hotbar_size: int = 6) -> void:
	capacity = p_capacity
	hotbar_size = p_hotbar_size
	_slots.resize(capacity)
	hotbar.resize(hotbar_size)
	for i in hotbar_size:
		hotbar[i] = NO_SLOT


# ---------------------------------------------------------------- queries
func get_slot(index: int) -> ItemStack:
	if index < 0 or index >= capacity:
		return null
	return _slots[index]


func is_slot_empty(index: int) -> bool:
	var s: ItemStack = get_slot(index)
	return s == null or s.is_empty()


func count_item(item_id: StringName) -> int:
	var total := 0
	for s in _slots:
		if s != null and s.item.id == item_id:
			total += s.quantity
	return total


func has_item(item_id: StringName, quantity: int = 1) -> bool:
	return count_item(item_id) >= quantity


func has_tool(tool_type: StringName) -> bool:
	return best_tool(tool_type) != null


func best_tool(tool_type: StringName) -> ItemDefinition:
	var best: ItemDefinition = null
	for s in _slots:
		if s != null and s.item.tool_type == tool_type:
			if best == null or s.item.tool_efficiency > best.tool_efficiency:
				best = s.item
	return best


## How many of `item` could be added right now.
func space_for(item: ItemDefinition) -> int:
	var space := 0
	for s in _slots:
		if s == null:
			space += item.max_stack_size
		elif s.item.id == item.id:
			space += s.item.max_stack_size - s.quantity
	return space


func can_add(item: ItemDefinition, quantity: int) -> bool:
	return space_for(item) >= quantity


func used_slots() -> int:
	var n := 0
	for s in _slots:
		if s != null:
			n += 1
	return n


# ---------------------------------------------------------------- mutations
## Adds up to `quantity`, stacking into existing stacks first.
## Returns the quantity that did NOT fit (0 on full success).
func add_item(item: ItemDefinition, quantity: int) -> int:
	if item == null or quantity <= 0:
		return quantity
	var remaining := quantity
	# 1) top up existing stacks
	for i in capacity:
		var s: ItemStack = _slots[i]
		if s != null and s.item.id == item.id and s.quantity < item.max_stack_size:
			var moved := mini(remaining, item.max_stack_size - s.quantity)
			s.quantity += moved
			remaining -= moved
			slot_changed.emit(i)
			if remaining == 0:
				break
	# 2) fill empty slots
	if remaining > 0:
		for i in capacity:
			if _slots[i] == null:
				var moved := mini(remaining, item.max_stack_size)
				_slots[i] = ItemStack.new(item, moved)
				remaining -= moved
				slot_changed.emit(i)
				_auto_assign_hotbar(i)
				if remaining == 0:
					break
	if remaining != quantity:
		changed.emit()
	return remaining


## Adds everything or nothing. Returns true on success.
func add_item_atomic(item: ItemDefinition, quantity: int) -> bool:
	if not can_add(item, quantity):
		return false
	var left := add_item(item, quantity)
	assert(left == 0)
	return true


## Removes `quantity` of an item across stacks (last stacks first). All-or-nothing.
func remove_item(item_id: StringName, quantity: int) -> bool:
	if quantity <= 0:
		return true
	if count_item(item_id) < quantity:
		return false
	var remaining := quantity
	for i in range(capacity - 1, -1, -1):
		var s: ItemStack = _slots[i]
		if s != null and s.item.id == item_id:
			var take := mini(remaining, s.quantity)
			s.quantity -= take
			remaining -= take
			if s.quantity <= 0:
				_slots[i] = null
				_unassign_hotbar_slot(i)
			slot_changed.emit(i)
			if remaining == 0:
				break
	changed.emit()
	return true


func remove_from_slot(index: int, quantity: int = 1) -> bool:
	var s: ItemStack = get_slot(index)
	if s == null or s.quantity < quantity:
		return false
	s.quantity -= quantity
	if s.quantity <= 0:
		_slots[index] = null
		_unassign_hotbar_slot(index)
	slot_changed.emit(index)
	changed.emit()
	return true


## Swaps or merges two slots (merge when same item type and room available).
func move_slot(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= capacity or to >= capacity:
		return
	var a: ItemStack = _slots[from]
	var b: ItemStack = _slots[to]
	if a == null:
		return
	if b != null and b.item.id == a.item.id and b.quantity < b.item.max_stack_size:
		var moved := mini(a.quantity, b.item.max_stack_size - b.quantity)
		b.quantity += moved
		a.quantity -= moved
		if a.quantity <= 0:
			_slots[from] = null
			_retarget_hotbar(from, to)
	else:
		_slots[from] = b
		_slots[to] = a
		_swap_hotbar_targets(from, to)
	slot_changed.emit(from)
	slot_changed.emit(to)
	changed.emit()


func clear() -> void:
	for i in capacity:
		_slots[i] = null
	for i in hotbar_size:
		hotbar[i] = NO_SLOT
	changed.emit()
	hotbar_changed.emit()


# ---------------------------------------------------------------- hotbar
func assign_hotbar(hotbar_index: int, slot_index: int) -> void:
	if hotbar_index < 0 or hotbar_index >= hotbar_size:
		return
	# an inventory slot can only be bound to one hotbar key
	for i in hotbar_size:
		if hotbar[i] == slot_index:
			hotbar[i] = NO_SLOT
	hotbar[hotbar_index] = slot_index
	hotbar_changed.emit()


func clear_hotbar(hotbar_index: int) -> void:
	if hotbar_index >= 0 and hotbar_index < hotbar_size:
		hotbar[hotbar_index] = NO_SLOT
		hotbar_changed.emit()


func hotbar_stack(hotbar_index: int) -> ItemStack:
	if hotbar_index < 0 or hotbar_index >= hotbar_size:
		return null
	return get_slot(hotbar[hotbar_index])


func select_hotbar(index: int) -> void:
	selected_hotbar = posmod(index, hotbar_size)
	hotbar_changed.emit()


func selected_stack() -> ItemStack:
	return hotbar_stack(selected_hotbar)


func _auto_assign_hotbar(slot_index: int) -> void:
	for i in hotbar_size:
		if hotbar[i] == slot_index:
			return
	for i in hotbar_size:
		if hotbar[i] == NO_SLOT:
			hotbar[i] = slot_index
			hotbar_changed.emit()
			return


func _unassign_hotbar_slot(slot_index: int) -> void:
	var dirty := false
	for i in hotbar_size:
		if hotbar[i] == slot_index:
			hotbar[i] = NO_SLOT
			dirty = true
	if dirty:
		hotbar_changed.emit()


func _retarget_hotbar(from: int, to: int) -> void:
	for i in hotbar_size:
		if hotbar[i] == from:
			hotbar[i] = to
	hotbar_changed.emit()


func _swap_hotbar_targets(a: int, b: int) -> void:
	for i in hotbar_size:
		if hotbar[i] == a:
			hotbar[i] = b
		elif hotbar[i] == b:
			hotbar[i] = a
	hotbar_changed.emit()


# ---------------------------------------------------------------- transactions
## Deep copy used for all-or-nothing transactions (crafting).
func snapshot() -> Inventory:
	var inv := Inventory.new(capacity, hotbar_size)
	for i in capacity:
		var s: ItemStack = _slots[i]
		inv._slots[i] = null if s == null else s.duplicate_stack()
	inv.hotbar = hotbar.duplicate()
	inv.selected_hotbar = selected_hotbar
	return inv


## Replaces this inventory's contents with another's (commit of a transaction).
func commit_from(other: Inventory) -> void:
	for i in capacity:
		var s: ItemStack = other._slots[i]
		_slots[i] = null if s == null else s.duplicate_stack()
	hotbar = other.hotbar.duplicate()
	selected_hotbar = other.selected_hotbar
	for i in capacity:
		slot_changed.emit(i)
	changed.emit()
	hotbar_changed.emit()


# ---------------------------------------------------------------- persistence
func to_dict() -> Dictionary:
	var slots: Array = []
	for i in capacity:
		var s: ItemStack = _slots[i]
		slots.append(null if s == null else s.to_dict())
	return {"capacity": capacity, "slots": slots, "hotbar": Array(hotbar), "selected": selected_hotbar}


## `resolver` maps an item id (StringName) to an ItemDefinition (or null).
## Unknown ids are skipped (forward compatibility with removed content).
func load_dict(data: Dictionary, resolver: Callable) -> void:
	for i in capacity:
		_slots[i] = null
	var slots: Array = data.get("slots", [])
	for i in mini(slots.size(), capacity):
		var e = slots[i]
		if e is Dictionary and e.has("id"):
			var def: ItemDefinition = resolver.call(StringName(str(e["id"])))
			var qty := clampi(int(e.get("qty", 0)), 0, 9999)
			if def != null and qty > 0:
				_slots[i] = ItemStack.new(def, mini(qty, def.max_stack_size))
	var hb: Array = data.get("hotbar", [])
	for i in hotbar_size:
		var v := int(hb[i]) if i < hb.size() else NO_SLOT
		hotbar[i] = v if v >= 0 and v < capacity and _slots[v] != null else NO_SLOT
	selected_hotbar = clampi(int(data.get("selected", 0)), 0, hotbar_size - 1)
	changed.emit()
	hotbar_changed.emit()
