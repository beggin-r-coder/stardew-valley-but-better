extends Node
## Headless unit tests for pure gameplay logic.
## Run:  godot --headless --path . res://tests/run_tests.tscn
## Exit code 0 = all passed.

var _passed := 0
var _failed := 0
var _current := ""


func _ready() -> void:
	var tests := [
		"test_add_and_stack", "test_stack_overflow_into_new_slots", "test_inventory_full",
		"test_atomic_add", "test_remove_across_stacks", "test_remove_insufficient_is_noop",
		"test_move_swap_and_merge", "test_hotbar_auto_assign_and_cleanup", "test_hotbar_follows_moves",
		"test_tools", "test_craft_success", "test_craft_missing_ingredients_keeps_inventory",
		"test_craft_no_space_keeps_ingredients", "test_craft_station_requirement",
		"test_craft_frees_slot_for_output", "test_inventory_serialization_roundtrip",
		"test_serialization_ignores_unknown_and_bad_values", "test_save_roundtrip_and_backup",
		"test_save_rejects_corrupt", "test_save_validation", "test_direction_hysteresis",
		"test_world_time_phases",
	]
	for t in tests:
		_current = t
		call(t)
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL [%s] %s" % [_current, msg])


func item(id: String) -> ItemDefinition:
	return load("res://data/items/%s.tres" % id)


func recipe(id: String) -> CraftingRecipe:
	return load("res://data/recipes/%s.tres" % id)


func resolver(id: StringName) -> ItemDefinition:
	if ResourceLoader.exists("res://data/items/%s.tres" % id):
		return item(String(id))
	return null


# ------------------------------------------------------------------ inventory
func test_add_and_stack() -> void:
	var inv := Inventory.new(4, 2)
	check(inv.add_item(item("wood"), 5) == 0, "add 5 wood")
	check(inv.add_item(item("wood"), 3) == 0, "add 3 more")
	check(inv.count_item(&"wood") == 8, "count 8")
	check(inv.used_slots() == 1, "stacked into one slot")


func test_stack_overflow_into_new_slots() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("wood"), 150)
	check(inv.used_slots() == 2, "150 wood uses 2 slots (99+51)")
	check(inv.get_slot(0).quantity == 99 and inv.get_slot(1).quantity == 51, "split 99/51")


func test_inventory_full() -> void:
	var inv := Inventory.new(2, 2)
	inv.add_item(item("wooden_axe"), 1)
	inv.add_item(item("stone_pickaxe"), 1)
	var left := inv.add_item(item("wood"), 3)
	check(left == 3, "no room -> all returned")
	check(inv.count_item(&"wood") == 0, "nothing added")
	check(not inv.can_add(item("wood"), 1), "can_add false")


func test_atomic_add() -> void:
	var inv := Inventory.new(1, 1)
	inv.add_item(item("wood"), 98)
	check(not inv.add_item_atomic(item("wood"), 2), "atomic add of 2 into 1 space fails")
	check(inv.count_item(&"wood") == 98, "unchanged after failed atomic add")
	check(inv.add_item_atomic(item("wood"), 1), "atomic add of 1 works")


func test_remove_across_stacks() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("stone"), 120)
	check(inv.remove_item(&"stone", 110), "remove 110")
	check(inv.count_item(&"stone") == 10, "10 left")
	check(inv.used_slots() == 1, "emptied stack freed")


func test_remove_insufficient_is_noop() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("stone"), 3)
	check(not inv.remove_item(&"stone", 4), "cannot remove 4 of 3")
	check(inv.count_item(&"stone") == 3, "still 3")


func test_move_swap_and_merge() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("wood"), 10)
	inv.add_item(item("stone"), 5)
	inv.move_slot(0, 1)
	check(inv.get_slot(0).item.id == &"stone" and inv.get_slot(1).item.id == &"wood", "swapped")
	inv.move_slot(1, 3)
	inv.add_item(item("wood"), 1)  # goes into slot 3 (existing stack)
	check(inv.get_slot(3).quantity == 11, "stacked into moved stack")
	inv._slots[2] = ItemStack.new(item("wood"), 95)
	inv.move_slot(3, 2)
	check(inv.get_slot(2).quantity == 99 and inv.get_slot(3).quantity == 7, "partial merge 95+11 -> 99/7")


func test_hotbar_auto_assign_and_cleanup() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("berries"), 2)
	check(inv.hotbar[0] == 0, "first new stack auto-assigned to hotbar 1")
	inv.remove_item(&"berries", 2)
	check(inv.hotbar[0] == Inventory.NO_SLOT, "hotbar cleared when stack consumed")


func test_hotbar_follows_moves() -> void:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("wooden_axe"), 1)
	inv.assign_hotbar(1, 0)
	check(inv.hotbar[1] == 0 and inv.hotbar[0] == Inventory.NO_SLOT, "assign moves binding, no duplicates")
	inv.move_slot(0, 3)
	check(inv.hotbar[1] == 3, "binding follows the item")
	check(inv.hotbar_stack(1).item.id == &"wooden_axe", "hotbar resolves to axe")


func test_tools() -> void:
	var inv := Inventory.new(4, 2)
	check(not inv.has_tool(&"axe"), "no axe")
	inv.add_item(item("wooden_axe"), 1)
	check(inv.has_tool(&"axe"), "has axe")
	check(inv.best_tool(&"pickaxe") == null, "no pickaxe")


# ------------------------------------------------------------------ crafting
func test_craft_success() -> void:
	var inv := Inventory.new(6, 2)
	inv.add_item(item("wood"), 5)
	inv.add_item(item("stone"), 3)
	var r := CraftingService.craft(recipe("wooden_axe"), inv, &"workbench")
	check(r == CraftingService.Result.OK, "craft ok")
	check(inv.count_item(&"wood") == 2 and inv.count_item(&"stone") == 1, "ingredients consumed exactly")
	check(inv.count_item(&"wooden_axe") == 1, "axe granted")


func test_craft_missing_ingredients_keeps_inventory() -> void:
	var inv := Inventory.new(6, 2)
	inv.add_item(item("wood"), 1)
	var r := CraftingService.craft(recipe("wooden_axe"), inv, &"workbench")
	check(r == CraftingService.Result.MISSING_INGREDIENTS, "missing reported")
	check(inv.count_item(&"wood") == 1, "nothing consumed")


func test_craft_no_space_keeps_ingredients() -> void:
	# ingredients are not fully consumed (stack remains) and every slot is occupied
	var inv := Inventory.new(3, 2)
	inv.add_item(item("wood"), 10)
	inv.add_item(item("stone"), 10)
	inv.add_item(item("berries"), 1)
	var r := CraftingService.craft(recipe("wooden_axe"), inv, &"workbench")
	check(r == CraftingService.Result.NO_SPACE, "no space reported")
	check(inv.count_item(&"wood") == 10 and inv.count_item(&"stone") == 10, "ingredients preserved")
	check(inv.count_item(&"wooden_axe") == 0, "no axe created")


func test_craft_station_requirement() -> void:
	var inv := Inventory.new(6, 2)
	inv.add_item(item("wood"), 5)
	check(CraftingService.craft(recipe("planks"), inv, &"") == CraftingService.Result.WRONG_STATION, "needs workbench")
	check(CraftingService.craft(recipe("planks"), inv, &"workbench") == CraftingService.Result.OK, "ok at workbench")
	check(inv.count_item(&"planks") == 3 and inv.count_item(&"wood") == 3, "2 wood -> 3 planks")


func test_craft_frees_slot_for_output() -> void:
	# full inventory, but consuming the whole fiber stack frees the slot for rope
	var inv := Inventory.new(2, 2)
	inv.add_item(item("fiber"), 3)
	inv.add_item(item("stone"), 1)
	check(CraftingService.craft(recipe("rope"), inv) == CraftingService.Result.OK, "craft into freed slot")
	check(inv.count_item(&"rope") == 1 and inv.count_item(&"fiber") == 0, "rope crafted")


# ------------------------------------------------------------------ persistence
func test_inventory_serialization_roundtrip() -> void:
	var inv := Inventory.new(6, 3)
	inv.add_item(item("wood"), 42)
	inv.add_item(item("wooden_axe"), 1)
	inv.assign_hotbar(2, 1)
	inv.select_hotbar(2)
	var json := JSON.stringify(inv.to_dict())
	var inv2 := Inventory.new(6, 3)
	inv2.load_dict(JSON.parse_string(json), resolver)
	check(inv2.count_item(&"wood") == 42, "wood restored")
	check(inv2.hotbar[2] == 1 and inv2.selected_hotbar == 2, "hotbar restored")


func test_serialization_ignores_unknown_and_bad_values() -> void:
	var inv := Inventory.new(4, 2)
	inv.load_dict({"slots": [{"id": "does_not_exist", "qty": 5}, {"id": "wood", "qty": 99999}, "garbage", null],
		"hotbar": [3, 99], "selected": 7}, resolver)
	check(inv.get_slot(0) == null, "unknown item skipped")
	check(inv.get_slot(1).quantity == 99, "quantity clamped to stack size")
	check(inv.hotbar[0] == Inventory.NO_SLOT and inv.hotbar[1] == Inventory.NO_SLOT, "invalid hotbar refs dropped")
	check(inv.selected_hotbar == 1, "selection clamped")


func _sample_save() -> Dictionary:
	var inv := Inventory.new(4, 2)
	inv.add_item(item("stone"), 7)
	return {"player": {"position": [1.0, 2.0, 3.0], "facing": 3}, "inventory": inv.to_dict(), "world": {"hour": 9.0}}


func test_save_roundtrip_and_backup() -> void:
	var slot := "unit_test_slot"
	SaveService.delete_save(slot)
	check(SaveService.save(_sample_save(), slot) == SaveService.Status.OK, "first save")
	var d := _sample_save()
	d.player.position = [5.0, 0.0, -2.0]
	check(SaveService.save(d, slot) == SaveService.Status.OK, "second save")
	var res: Array = SaveService.load_save(slot)
	check(res[0] == SaveService.Status.OK, "load ok")
	check(res[1].player.position[0] == 5.0, "latest data loaded")
	check(FileAccess.file_exists(SaveService.path_for(slot) + ".bak"), "backup kept")
	SaveService.delete_save(slot)


func test_save_rejects_corrupt() -> void:
	var slot := "unit_test_corrupt"
	SaveService.delete_save(slot)
	SaveService.save(_sample_save(), slot)   # becomes .bak after next save
	SaveService.save(_sample_save(), slot)
	var f := FileAccess.open(SaveService.path_for(slot), FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	var res: Array = SaveService.load_save(slot)
	check(res[0] == SaveService.Status.RECOVERED_FROM_BACKUP, "falls back to backup")
	DirAccess.remove_absolute(SaveService.path_for(slot) + ".bak")
	res = SaveService.load_save(slot)
	check(res[0] == SaveService.Status.CORRUPTED, "corrupted without backup")
	SaveService.delete_save(slot)


func test_save_validation() -> void:
	check(SaveService.validate(_sample_save().merged({"save_version": 1})), "valid save passes")
	check(not SaveService.validate({"save_version": 1, "player": {"position": [0, "x", 0]}, "inventory": {}}), "bad position rejected")
	check(not SaveService.validate([1, 2, 3]), "non-dict rejected")
	check(not SaveService.validate({"save_version": 1, "player": {"position": [NAN, 0, 0]}, "inventory": {}}), "NaN rejected")


# ------------------------------------------------------------------ animation / time
func test_direction_hysteresis() -> void:
	var ac := AnimationController.new()
	ac.library = SpriteAnimationLibrary.from_manifest("res://assets/characters/player/player_animations.json")
	ac.direction = 0  # facing east
	ac.set_facing_screen(Vector2(cos(deg_to_rad(28.0)), sin(deg_to_rad(28.0))))
	check(ac.direction == 0, "28 deg stays east (hysteresis)")
	ac.set_facing_screen(Vector2(cos(deg_to_rad(36.0)), sin(deg_to_rad(36.0))))
	check(ac.direction == 1, "36 deg switches to south-east")
	ac.set_facing_screen(Vector2(cos(deg_to_rad(20.0)), sin(deg_to_rad(20.0))))
	check(ac.direction == 1, "back to 20 deg keeps south-east")
	check(ac.library.frame_index(&"walk", 2, 3) == (8 + 2) * 8 + 3, "atlas frame index for walk/S/3")
	ac.free()


func test_world_time_phases() -> void:
	check(WorldTime.phase_for(8.0) == &"dawn" or WorldTime.phase_for(8.0) == &"morning", "8h is morning-ish")
	check(WorldTime.phase_for(14.0) == &"afternoon", "14h afternoon")
	check(WorldTime.phase_for(20.0) == &"dusk", "20h dusk")
	check(WorldTime.phase_for(23.0) == &"night", "23h night")
