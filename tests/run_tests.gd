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
		"test_world_time_phases", "test_tree_manifest", "test_meadow_atlases", "test_ground_surface_map", "test_wind_strength",
	]
	for t in tests:
		_current = t
		call(t)
	var p2 := preload("res://tests/phase2_tests.gd").new(self)
	for t in p2.tests():
		_current = t
		p2.call(t)
	var p3 := preload("res://tests/phase3_tests.gd").new(self)
	await p3.setup()
	for t in p3.tests():
		_current = t
		p3.call(t)
	p3.teardown()
	var p4 := preload("res://tests/phase4_tests.gd").new(self)
	await p4.setup()
	for t in p4.tests():
		_current = t
		p4.call(t)
	p4.teardown()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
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
	# wooden axe: 3 wood + 2 fibre (Phase 2 data)
	inv.add_item(item("wood"), 5)
	inv.add_item(item("fiber"), 3)
	var r := CraftingService.craft(recipe("wooden_axe"), inv, &"workbench")
	check(r == CraftingService.Result.OK, "craft ok")
	check(inv.count_item(&"wood") == 2 and inv.count_item(&"fiber") == 1, "ingredients consumed exactly")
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
	inv.add_item(item("fiber"), 10)
	inv.add_item(item("berries"), 1)
	var r := CraftingService.craft(recipe("wooden_axe"), inv, &"workbench")
	check(r == CraftingService.Result.NO_SPACE, "no space reported")
	check(inv.count_item(&"wood") == 10 and inv.count_item(&"fiber") == 10, "ingredients preserved")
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
	# walk is packed at atlas row 0, col 0 of the 26-column shelf-packed atlas
	check(ac.library.frame_index(&"walk", 2, 3) == 2 * 26 + 3, "atlas frame index for walk/S/3")
	ac.free()


func test_world_time_phases() -> void:
	check(WorldTime.phase_for(8.0) == &"dawn" or WorldTime.phase_for(8.0) == &"morning", "8h is morning-ish")
	check(WorldTime.phase_for(14.0) == &"afternoon", "14h afternoon")
	check(WorldTime.phase_for(20.0) == &"dusk", "20h dusk")
	check(WorldTime.phase_for(23.0) == &"night", "23h night")


func test_tree_manifest() -> void:
	var ids := ["tree_oak_round", "tree_oak_big", "tree_oak_tall", "tree_tiered", "tree_willow", "tree_pine_tall",
		"tree_pine_small", "tree_oak_wide", "tree_branchy", "tree_cypress", "tree_autumn", "young_tree"]
	for id in ids:
		check(PixelProps.has(id), "manifest has %s" % id)
		check(float(PixelProps.info(id).get("sway_px", 0.0)) > 0.0, "%s sways" % id)
		check(PixelProps.texture(id) != null, "%s texture loads" % id)
	check(not PixelProps.has("tree_oak_a"), "old tree ids are gone")
	# swaying trees use texel-column sway, not the quad shear
	var m := PixelProps.material_for("tree_willow", 0.035, true)
	check(is_equal_approx(float(m.get_shader_parameter("wind_strength")), 0.0), "willow: no quad shear")
	check(float(m.get_shader_parameter("sway_px")) > 0.0, "willow: texel sway set")
	var rock := PixelProps.material_for("boulder_a", 0.02)
	check(is_equal_approx(float(rock.get_shader_parameter("sway_px")), 0.0), "non-tree props keep shear wind")


func test_meadow_atlases() -> void:
	# The hub uses prepacked regions, while streamed props read single textures.
	# Ignore RGB padding on transparent pixels added by the texture importer.
	var layout := preload("res://tools/art/meadow_props.gd").MAPS
	for kind in layout:
		var atlas: Image = load("res://scenes/world/regions/verdant_wilds_data/%s_atlas.res" % kind).get_image()
		for id in layout[kind]:
			var image := PixelProps.texture(id).get_image()
			var offset := Vector2i(layout[kind][id], 0)
			var matches := not image.is_invisible()
			for y in image.get_height():
				for x in image.get_width():
					var p := Vector2i(x,y)
					var a := image.get_pixelv(p)
					var b := atlas.get_pixelv(p+offset)
					if a.a != b.a or (a.a>0 and a!=b):
						matches = false
						break
				if not matches: break
			check(matches, "%s atlas matches %s" % [kind,id])


func test_ground_surface_map() -> void:
	var fx := GroundFX.new()
	add_child(fx)
	var img := load(GroundFX.SURFACE_PATH) as Image
	check(img != null, "ground_surface.res loads")
	if img == null:
		fx.queue_free()
		return
	var b: Rect2 = img.get_meta("bounds")
	var wy := float(img.get_meta("water_y"))
	var river: PackedVector2Array = img.get_meta("river")
	check(river.size() > 10, "river centre line baked")
	# the river centre is wadeable water (only when the feet are below the surface)
	var c := river[river.size() / 2 + 6]
	var at := Vector3(c.x + 1.8, wy - 0.15, c.y)
	check(fx.sample(at).a > 0.5, "shelf next to the river centre is water")
	check(fx.surface_at(at) == &"water", "feet below water level -> water")
	check(fx.surface_at(Vector3(at.x, wy + 0.5, at.z)) != &"water", "feet above water level -> not water")
	# far outside the map: plain grass, nothing sampled
	check(fx.surface_at(Vector3(b.end.x + 50, 0, 0)) == &"grass", "outside map -> grass")
	var paths := 0
	for z in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			if img.get_pixel(x, z).r > 0.5:
				paths += 1
	check(paths > 20, "dirt path cells baked (%d)" % paths)
	fx.queue_free()


func test_wind_strength() -> void:
	WindSystem.gust = 0.0
	var lo := 10.0
	var hi := -10.0
	for i in 40:
		var w := WindSystem.strength_at(Vector3(i * 1.7, 0, i * -0.9))
		lo = minf(lo, w)
		hi = maxf(hi, w)
	check(lo >= 0.2 - 0.001 and hi <= 1.2 + 0.001, "calm wind within [0.2, 1.2] (%.2f..%.2f)" % [lo, hi])
	WindSystem.gust = 1.0
	check(WindSystem.strength_at(Vector3.ZERO) >= 1.4 - 0.001, "gust raises the wind")
	WindSystem.gust = 0.0
