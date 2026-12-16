extends RefCounted
## Phase 3 unit tests: construction, storage, farming, fishing, production, tool
## durability, buffs, survival, world simulation and the v2 -> v3 save migration.
## Construction and farming need physics queries, so setup() builds a tiny flat
## test world (one 40 x 40 m StaticBody named "Terrain") and waits for physics.

var runner: Node
var world: Node3D
var cm: ConstructionManager
var farm: FarmManager


func _init(p_runner: Node) -> void:
	runner = p_runner


func check(cond: bool, msg: String) -> void:
	runner.check(cond, msg)


func item(id: String) -> ItemDefinition:
	return Registry.get_item(StringName(id))


func tests() -> Array:
	return [
		"test_door_trim", "test_roof_geometry", "test_construction_costs_atomic", "test_placement_validation", "test_demolish_refund_and_dependants",
		"test_structure_persistence", "test_storage_transfer_capacity_filter", "test_crop_growth_needs_water",
		"test_watering_can_charge", "test_harvest_atomic_and_regrow", "test_farm_persistence",
		"test_fishing_loot_rules", "test_production_fuel_and_queue", "test_production_output_full_stall",
		"test_production_persistence_and_refund", "test_tool_durability", "test_buffs",
		"test_world_simulation_advance", "test_survival", "test_save_migration_v3",
	]


## Builds the physics test world. Must be awaited before the tests run.
func setup() -> void:
	world = Node3D.new()
	world.name = "P3TestWorld"
	world.position = Vector3(0, 0, 0)
	runner.add_child(world)
	var ground := StaticBody3D.new()
	ground.name = "Terrain"
	ground.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)  # top surface at y = 0
	ground.add_child(cs)
	world.add_child(ground)
	world.global_position = Vector3(500, 0, 500)  # far from anything else
	cm = ConstructionManager.new()
	cm.bounds = Rect2(480, 480, 40, 40)
	world.add_child(cm)
	farm = FarmManager.new()
	farm.construction = cm
	farm.bounds = cm.bounds
	world.add_child(farm)
	await runner.get_tree().physics_frame
	await runner.get_tree().physics_frame


func teardown() -> void:
	ProductionService.clear_all()
	if world:
		world.free()


func _place(def_id: String, at: Vector3, inv: Inventory, rot := 0.0) -> Dictionary:
	cm._last_place_ms = -100000  # the double-tap guard is not under test here
	return cm.place(Registry.get_buildable(StringName(def_id)), at, rot, inv)


func _cell_at(c: Vector2i, y := 0.0) -> Vector3:
	var cc := ConstructionManager.cell_center(c)
	return Vector3(cc.x, y, cc.y)


func _bag(entries: Array) -> Inventory:
	var inv := Inventory.new(24, 6)
	for e in entries:
		inv.add_item(item(e[0]), e[1])
	return inv


# ================================================================== construction
func test_door_trim() -> void:
	var door := StaticBody3D.new()
	var parts := BuildMaterials.build_parts(Registry.get_buildable(&"door"), door, null, door)
	parts.door.rotation.y = PI / 2
	check(parts.meshes.size() == 2, "door has both panel and fittings")
	for mesh in parts.meshes:
		check(mesh.get_parent() == parts.door, "hinge rotates panel and fittings together")
	check(parts.door_shapes.size() == 1, "door trim adds no obstruction")
	door.free()


func test_roof_geometry() -> void:
	for id in [&"roof", &"thatch_roof"]:
		var def := Registry.get_buildable(id)
		var placed := StaticBody3D.new()
		var preview := Node3D.new()
		var real := BuildMaterials.build_parts(def, placed, null, placed)
		var ghost := BuildMaterials.build_parts(def, preview, true)
		check(real.meshes.size() == 1, "%s uses one roof mesh" % id)
		check(real.meshes[0].mesh == ghost.meshes[0].mesh, "%s preview matches construction" % id)
		check(real.meshes[0].material_override != ghost.meshes[0].material_override, "%s preview has separate shading" % id)
		var shapes := placed.find_children("*", "CollisionShape3D", false, false)
		check(shapes.size() == def.parts.size(), "%s keeps rain and support volumes" % id)
		for i in shapes.size():
			var shape := shapes[i] as CollisionShape3D
			var size := BuildMaterials.v3(def.parts[i].box)
			check(shape.shape.size.is_equal_approx(size), "%s collider size" % id)
			check(shape.position.is_equal_approx(BuildMaterials.v3(def.parts[i].at) + Vector3.UP * size.y * 0.5), "%s collider position" % id)
		placed.free()
		preview.free()


func test_construction_costs_atomic() -> void:
	cm.clear()
	var fdef := Registry.get_buildable(&"foundation")
	check(fdef != null and not fdef.materials.is_empty(), "foundation definition has a cost")
	var need := 0
	for ing in fdef.materials:
		if ing.item and ing.item.id == &"wood":
			need = ing.quantity
	# one short: nothing is taken, nothing is placed
	var poor := _bag([["wood", need - 1], ["stone", 20]])
	var before := JSON.stringify(poor.to_dict())
	var r := _place("foundation", _cell_at(Vector2i(250, 250)), poor)
	check(not r.ok and r.reason.begins_with("Need"), "unaffordable piece rejected with a reason (%s)" % r.reason)
	check(JSON.stringify(poor.to_dict()) == before and cm.count() == 0, "failed placement takes nothing")
	var rich := _bag([["wood", 30], ["stone", 20]])
	var w0 := rich.count_item(&"wood")
	r = _place("foundation", _cell_at(Vector2i(250, 250)), rich)
	check(r.ok and cm.count() == 1, "affordable foundation placed")
	check(w0 - rich.count_item(&"wood") == need, "exactly the listed cost was taken")
	var rec := cm.record(r.id)
	var paid_wood := 0
	for e in rec.paid:
		if str(e[0]) == "wood":
			paid_wood = int(e[1])
	check(paid_wood == need, "record remembers what was paid")
	# from-item buildables consume the item
	var kit := _bag([["storage_chest", 1]])
	r = _place("small_chest", _cell_at(Vector2i(252, 252)) + Vector3(0.3, 0, 0.2), kit)
	check(r.ok and kit.count_item(&"storage_chest") == 0, "chest placed from its item, item consumed (%s)" % r.get("reason", ""))
	cm.free_build = true
	var empty := _bag([])
	r = _place("foundation", _cell_at(Vector2i(254, 250)), empty)
	check(r.ok, "free build places without materials")
	cm.free_build = false
	cm.clear()


func test_placement_validation() -> void:
	cm.clear()
	var inv := _bag([["wood", 99], ["stone", 99], ["planks", 99], ["fiber", 99]])
	var c := Vector2i(250, 248)
	check(_place("foundation", _cell_at(c), inv).ok, "foundation placed")
	var fdef := Registry.get_buildable(&"foundation")
	var dup := cm.validate(fdef, _cell_at(c), 0.0)
	check(not dup.ok, "duplicate foundation rejected (%s)" % dup.reason)
	var roof := cm.validate(Registry.get_buildable(&"roof"), _cell_at(c + Vector2i(3, 0), 2.4), 0.0)
	check(not roof.ok, "floating roof rejected (%s)" % roof.reason)
	var wall_far := cm.validate(Registry.get_buildable(&"wall"), _cell_at(c + Vector2i(4, 0)) + Vector3(0, 0.3, -0.75), 0.0)
	check(not wall_far.ok, "wall without a floor rejected (%s)" % wall_far.reason)
	var fy := float(cm.record(cm.records.keys()[0]).pos[1])
	var wall := cm.validate(Registry.get_buildable(&"wall"), _cell_at(c, fy) + Vector3(0, 0.3, -0.75), 0.0)
	check(wall.ok, "wall on a foundation edge is valid (%s)" % wall.reason)
	var out := cm.validate(fdef, Vector3(400, 0, 400), 0.0)
	check(not out.ok, "outside the buildable area rejected (%s)" % out.reason)
	cm.protected_zones = [[Vector2(510, 510), 3.0]]
	var prot := cm.validate(fdef, Vector3(510, 0, 510), 0.0)
	check(not prot.ok and prot.reason == "This place is protected", "protected zone rejected")
	cm.protected_zones = []
	var door := cm.validate(Registry.get_buildable(&"door"), _cell_at(c, fy) + Vector3(0, 0.3, 0.75), 0.0)
	check(not door.ok, "door needs a doorway (%s)" % door.reason)
	cm.clear()


func test_demolish_refund_and_dependants() -> void:
	cm.clear()
	var inv := _bag([["wood", 99], ["stone", 99], ["planks", 99], ["fiber", 99]])
	var c := Vector2i(246, 246)
	var f := _place("foundation", _cell_at(c), inv)
	var fy := float(cm.record(f.id).pos[1])
	var w := _place("wall", _cell_at(c, fy) + Vector3(0, 0.3, -0.75), inv)
	check(f.ok and w.ok, "foundation + wall placed")
	check(cm.dependants(f.id).has(w.id), "wall depends on its foundation")
	var why := cm.can_demolish(f.id, inv)
	check(why != "", "supporting piece cannot be removed (%s)" % why)
	var wdef := Registry.get_buildable(&"wall")
	var expected := cm.refund_for(cm.record(w.id), wdef)
	var counts0 := inv.counts()
	var r := cm.demolish(w.id, inv)
	check(r.ok, "wall removed")
	var ok_refund := not expected.is_empty()
	for e in expected:
		if inv.count_item(StringName(e[0])) - int(counts0.get(StringName(e[0]), 0)) != int(e[1]):
			ok_refund = false
	check(ok_refund, "refund matches refund_fraction of what was paid %s" % [expected])
	# damaged pieces refund less; repair restores health for a cost
	var w2 := _place("wall", _cell_at(c, fy) + Vector3(0, 0.3, -0.75), inv)
	var full := cm.refund_for(cm.record(w2.id), wdef)
	cm.damage(w2.id, int(wdef.max_health * 0.6))
	var dmg := cm.refund_for(cm.record(w2.id), wdef)
	var sum := func(a: Array) -> int:
		var t := 0
		for e in a:
			t += int(e[1])
		return t
	check(sum.call(dmg) < sum.call(full), "damaged piece refunds less (%d < %d)" % [sum.call(dmg), sum.call(full)])
	check(not cm.repair_cost(w2.id).is_empty() and cm.repair(w2.id, inv).ok, "damaged piece can be repaired")
	check(int(cm.record(w2.id).hp) == wdef.max_health, "repair restores full health")
	# containers: contents come back to the bag on removal, never lost
	var ch := _place("small_chest", _cell_at(c + Vector2i(2, 0)), _bag([["storage_chest", 1]]))
	var box := cm.container_for(ch.id)
	box.add_item(item("stone"), 7)
	var bag := _bag([])
	var s0 := bag.count_item(&"stone")
	check(cm.demolish(ch.id, bag).ok and bag.count_item(&"stone") == s0 + 7, "removing a chest returns its contents")
	cm.clear()


func test_structure_persistence() -> void:
	cm.clear()
	var inv := _bag([["wood", 99], ["stone", 99], ["planks", 99], ["fiber", 99], ["rope", 20], ["iron_ingot", 10], ["storage_chest", 1]])
	var c := Vector2i(244, 252)
	var f := _place("foundation", _cell_at(c), inv)
	var fy := float(cm.record(f.id).pos[1])
	_place("doorway", _cell_at(c, fy) + Vector3(0, 0.3, 0.75), inv)
	var d := _place("door", _cell_at(c, fy) + Vector3(0, 0.3, 0.75), inv)
	check(d.ok, "door placed in doorway (%s)" % d.get("reason", ""))
	var lc := _place("large_chest", _cell_at(c + Vector2i(3, 0)), inv)
	check(lc.ok, "large chest placed (%s)" % lc.get("reason", ""))
	if lc.ok:
		cm.container_for(lc.id).add_item(item("iron_ore"), 5)
	if d.ok:
		(cm.nodes[d.id] as Structure).toggle_door()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(cm.to_dict()))  # through JSON, like the save file
	var n := cm.count()
	cm.clear()
	check(cm.count() == 0, "cleared")
	cm.load_dict(saved)
	check(cm.count() == n, "all pieces restored (%d)" % cm.count())
	if lc.ok:
		var box := cm.container_for(lc.id)
		check(box.capacity == Registry.get_buildable(&"large_chest").container_slots, "large chest keeps its capacity (%d)" % box.capacity)
		check(box.count_item(&"iron_ore") == 5, "chest contents restored")
		var again := Inventory.new(box.capacity, 0)
		again.load_dict(JSON.parse_string(JSON.stringify(box.to_dict())), Registry.item_resolver())
		check(JSON.stringify(again.to_dict()) == JSON.stringify(box.to_dict()), "container save is a fixed point (no drift)")
	if d.ok:
		check((cm.nodes[d.id] as Structure).is_open(), "door open state restored")
	var nxt := _place("foundation", _cell_at(c + Vector2i(-3, 0)), inv)
	check(nxt.ok and not saved.records.any(func(r: Dictionary) -> bool: return str(r.id) == nxt.id), "new ids never collide with loaded ones")
	# corrupted duplicates and unknown definitions do not crash loading
	saved.records.append({"id": "s999", "def": "no_such_piece", "pos": [0, 0, 0]})
	cm.load_dict(saved)
	check(cm.record("s999").get("def") == "no_such_piece" and not cm.nodes.has("s999"), "unknown piece kept in data but not shown")
	cm.clear()


func test_storage_transfer_capacity_filter() -> void:
	var a := _bag([["wood", 30], ["stone", 5], ["raw_meat", 2]])
	var crate := Inventory.new(2, 0)
	crate.accept_filter = ConstructionManager.filter_for(&"materials")
	var moved := StoragePanel.transfer_all(a, crate)
	check(crate.count_item(&"raw_meat") == 0 and a.count_item(&"raw_meat") == 2, "materials filter refuses food")
	check(a.count_item(&"wood") + crate.count_item(&"wood") == 30 and a.count_item(&"stone") + crate.count_item(&"stone") == 5,
		"transfer conserves items (moved %d)" % moved)
	check(crate.used_slots() <= 2, "capacity respected")
	var pantry := Inventory.new(4, 0)
	pantry.accept_filter = ConstructionManager.filter_for(&"food")
	check(pantry.accepts(item("berries")) and pantry.accepts(item("trout")) and not pantry.accepts(item("wood")), "pantry accepts food, fish only")
	StoragePanel.transfer_all(crate, a)
	check(crate.used_slots() == 0 and a.count_item(&"wood") == 30, "everything comes back")


# ================================================================== farming
func _fresh_plot(c: Vector2i) -> Vector2i:
	farm.clear()
	var p := Vector3(c.x + 0.5, 0, c.y + 0.5)
	var why := farm.till(p)
	check(why == "", "tilled (%s)" % why)
	return c


func test_crop_growth_needs_water() -> void:
	var c := _fresh_plot(Vector2i(505, 505))
	var inv := _bag([["turnip_seeds", 3]])
	check(farm.plant(c, item("turnip_seeds"), inv) == "" and inv.count_item(&"turnip_seeds") == 2, "planting uses one seed")
	check(farm.plant(c, item("turnip_seeds"), inv) != "", "can't plant twice")
	var d := Registry.get_crop(&"turnip")
	farm.simulate(0.0, 10.0)
	check(float(farm.plot_at(c).prog) == 0.0, "dry soil: no growth")
	farm.water(c)
	var wh := float(farm.plot_at(c).moist)
	check(wh > 0.0, "watering moistens the plot for %.0f h" % wh)
	farm.simulate(10.0, 15.0)
	check(absf(float(farm.plot_at(c).prog) - 5.0) < 0.01, "5 wet hours = 5 h of growth")
	farm.simulate(15.0, 15.0 + wh + 10.0)
	check(absf(float(farm.plot_at(c).prog) - minf(wh, d.growth_hours)) < 0.01, "growth stops when the water runs out")
	check(float(farm.plot_at(c).moist) == 0.0, "soil dried")
	farm.raining = true
	farm.simulate(100.0, 100.0 + d.growth_hours)
	farm.raining = false
	check(farm.is_mature(farm.plot_at(c)), "rain waters and the crop matures")
	check(FarmManager.stage_index(d, 0.0) == 0 and FarmManager.stage_index(d, d.growth_hours) == FarmManager.STAGES.size() - 1, "stage 0 -> mature")
	# untended empty soil reverts
	var c2 := Vector2i(507, 505)
	farm.till(Vector3(c2.x + 0.5, 0, c2.y + 0.5))
	farm.simulate(200.0, 200.0 + FarmManager.UNTENDED_HOURS + 1.0)
	check(farm.plot_at(c2).is_empty() and not farm.plot_at(c).is_empty(), "untended bare soil reverts, planted soil stays")
	farm.clear()


func test_watering_can_charge() -> void:
	var can := ItemStack.new(item("watering_can"), 1)
	check(can.charge == item("watering_can").max_charge and can.charge > 0, "can starts full (%d)" % can.charge)
	var inv := Inventory.new(6, 0)
	inv.add_stack(can)
	var st := inv.get_slot(0)
	st.charge -= 3
	var back := Inventory.new(6, 0)
	back.load_dict(JSON.parse_string(JSON.stringify(inv.to_dict())), Registry.item_resolver())
	check(back.get_slot(0) and back.get_slot(0).charge == st.charge, "charge survives save (%d)" % st.charge)


func test_harvest_atomic_and_regrow() -> void:
	var c := _fresh_plot(Vector2i(509, 509))
	var inv := _bag([["tomato_seeds", 1]])
	farm.plant(c, item("tomato_seeds"), inv)
	var d := Registry.get_crop(&"tomato")
	var early := farm.harvest(c, inv)
	check(not early.ok, "immature crop can't be harvested (%s)" % early.reason)
	farm.grow_all()
	var full := Inventory.new(1, 0)
	full.add_item(item("stone"), item("stone").max_stack_size)
	var r := farm.harvest(c, full)
	check(not r.ok and farm.is_mature(farm.plot_at(c)), "full bag: harvest refused, crop stays ready")
	var bag := Inventory.new(12, 0)
	r = farm.harvest(c, bag)
	check(r.ok and bag.count_item(d.harvest_item.id) >= d.yield_min, "harvest gives %d %s" % [bag.count_item(d.harvest_item.id), d.harvest_item.id])
	check(d.regrow_hours > 0.0 and str(farm.plot_at(c).crop) == "tomato" and not farm.is_mature(farm.plot_at(c)), "tomato regrows after harvest")
	check(not farm.harvest(c, bag).ok, "no double harvest")
	var c2 := Vector2i(511, 509)
	farm.till(Vector3(c2.x + 0.5, 0, c2.y + 0.5))
	farm.plant(c2, item("carrot_seeds"), _bag([["carrot_seeds", 1]]))
	farm.grow_all()
	check(farm.harvest(c2, bag).ok and str(farm.plot_at(c2).crop) == "", "single-harvest crop leaves empty soil")
	farm.clear()


func test_farm_persistence() -> void:
	var c := _fresh_plot(Vector2i(513, 507))
	farm.plant(c, item("wheat_seeds"), _bag([["wheat_seeds", 1]]))
	farm.water(c)
	farm.simulate(0.0, 4.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(farm.to_dict()))
	farm.clear()
	farm.load_dict(saved)
	var pl := farm.plot_at(c)
	check(str(pl.crop) == "wheat" and absf(float(pl.prog) - 4.0) < 0.01 and float(pl.moist) > 0.0, "plot restored with crop, growth and water")
	saved.plots.append({"x": 1, "z": 1, "crop": "removed_crop", "prog": 99})
	farm.load_dict(saved)
	check(str(farm.plot_at(Vector2i(1, 1)).crop) == "", "unknown crop becomes bare soil")
	farm.clear()


# ================================================================== fishing
func test_fishing_loot_rules() -> void:
	var river: FishingZoneDefinition = load("res://data/fishing_zones/river.tres")
	var pond: FishingZoneDefinition = load("res://data/fishing_zones/pond.tres")
	var ids := func(a: Array) -> Array:
		return a.map(func(e: Array) -> StringName: return (e[0] as FishDefinition).id)
	var day_basic: Array = ids.call(FishingService.candidates(river, 12.0, false, 0))
	var night_good: Array = ids.call(FishingService.candidates(river, 23.0, false, 2))
	var night_basic: Array = ids.call(FishingService.candidates(river, 23.0, false, 0))
	check(not day_basic.has(&"silverfin"), "silverfin never bites by day")
	check(night_good.has(&"silverfin") and not night_basic.has(&"silverfin"), "silverfin needs night and a copper rod")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var counts := {}
	for i in 400:
		var f := FishingService.roll(pond, 12.0, false, 0, rng)
		check(f != null and f.habitats.has("pond"), "pond roll gives a pond fish")
		counts[f.id] = int(counts.get(f.id, 0)) + 1
	check(counts.size() >= 2, "rolls vary (%s)" % [counts])
	check(FishingService.roll(null, 12.0, false, 0, rng) == null, "no zone, no fish")
	var d1 := FishingService.bite_delay(pond, false, rng)
	check(d1 >= pond.bite_min and d1 <= pond.bite_max, "bite delay within the zone range")


# ================================================================== production
func _furnace(id := "t_furnace") -> ProductionState:
	ProductionService.remove_state(id)
	return ProductionService.ensure(id, &"furnace")


func test_production_fuel_and_queue() -> void:
	var fu := _furnace()
	var r := Registry.get_recipe(&"smelt_copper")
	check(r != null and r.is_processing() and r.requires_fuel, "smelt_copper is a fuelled processing recipe")
	var inv := _bag([["copper_ore", 30], ["wood", 10], ["berries", 3]])
	check(fu.enqueue(Registry.get_recipe(&"roasted_fish"), inv) != "", "wrong station refused")
	var ore0 := inv.count_item(&"copper_ore")
	check(fu.enqueue(r, inv) == "", "queued")
	var per := ore0 - inv.count_item(&"copper_ore")
	check(per > 0, "ingredients taken at queue time (%d)" % per)
	fu.simulate(r.processing_hours * 2.0)
	check(fu.status == "Needs fuel" and fu.output.used_slots() == 0, "no fuel: no progress (%s)" % fu.status)
	check(fu.add_fuel(inv, inv.best_tool_slot(&"none")) != "", "nothing to burn in an empty slot")
	var berry_slot := -1
	var wood_slot := -1
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st and st.item.id == &"berries":
			berry_slot = i
		if st and st.item.id == &"wood":
			wood_slot = i
	check(fu.add_fuel(inv, berry_slot) != "", "berries are not fuel")
	check(fu.add_fuel(inv, wood_slot) == "" and inv.count_item(&"wood") == 0, "wood loaded as fuel")
	var h0 := fu.fuel_hours_left()
	check(absf(h0 - 10.0 * item("wood").fuel_hours) < 0.001, "fuel hours = %.1f" % h0)
	var done := fu.simulate(r.processing_hours)
	check(done.size() == 1 and fu.output.count_item(r.output_item.id) == r.output_quantity, "one ingot after processing_hours")
	check(absf(fu.fuel_hours_left() - (h0 - r.processing_hours)) < 0.001, "fuel burned only while working")
	fu.simulate(5.0)
	check(absf(fu.fuel_hours_left() - (h0 - r.processing_hours)) < 0.001 and fu.status == "Idle", "idle station burns nothing")
	for i in ProductionState.MAX_QUEUE:
		fu.enqueue(r, inv)
	check(fu.queue.size() == ProductionState.MAX_QUEUE and fu.enqueue(r, inv) == "Queue is full", "queue limit")
	var before := inv.count_item(&"copper_ore")
	check(fu.cancel(fu.queue.size() - 1, inv) == "" and inv.count_item(&"copper_ore") == before + per, "cancel returns exactly the ingredients")
	var collected := fu.collect(inv)
	check(collected == r.output_quantity and fu.output.used_slots() == 0, "collect moves output into the bag")
	# instant recipes need no fuel (campfire cooking needs fuel; sawmill does not)
	var saw := ProductionService.ensure("t_saw", &"sawmill")
	var sp := Registry.get_recipe(&"saw_planks")
	if sp:
		var sinv := _bag([["wood", 10]])
		saw.enqueue(sp, sinv)
		saw.simulate(sp.processing_hours)
		check(saw.output.used_slots() == 1, "sawmill works without fuel")
	ProductionService.remove_state("t_saw")
	ProductionService.remove_state("t_furnace")


func test_production_output_full_stall() -> void:
	var fu := _furnace("t_stall")
	var r := Registry.get_recipe(&"smelt_copper")
	var inv := _bag([["copper_ore", 60], ["coal", 20]])
	fu.fuel.add_item(item("coal"), 20)
	# fill every output slot with something else
	for i in fu.output.capacity:
		fu.output.add_item(item("stone"), item("stone").max_stack_size)
	fu.enqueue(r, inv)
	fu.simulate(r.processing_hours + 2.0)
	check(fu.status == "Output full" and fu.queue.size() == 1, "full output stalls the job (nothing lost)")
	var fuel_after := fu.fuel_hours_left()
	fu.simulate(5.0)
	check(absf(fu.fuel_hours_left() - fuel_after) < 0.001, "stalled job burns no more fuel")
	fu.output.clear()
	fu.simulate(0.0)
	check(fu.queue.is_empty() and fu.output.count_item(r.output_item.id) == r.output_quantity, "job completes once there is room")
	ProductionService.remove_state("t_stall")


func test_production_persistence_and_refund() -> void:
	var fu := _furnace("t_save")
	var r := Registry.get_recipe(&"smelt_copper")
	var inv := _bag([["copper_ore", 20], ["coal", 3]])
	fu.fuel.add_item(item("coal"), 3)
	fu.enqueue(r, inv)
	fu.enqueue(r, inv)
	fu.simulate(r.processing_hours * 0.5)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(fu.to_dict()))
	var back := ProductionState.new("t_save2", &"")
	back.load_dict(saved)
	check(back.station_id == &"furnace" and back.queue.size() == 2, "queue restored")
	check(absf(back.head_fraction() - 0.5) < 0.01, "progress restored (%.2f)" % back.head_fraction())
	check(absf(back.fuel_hours_left() - fu.fuel_hours_left()) < 0.001, "fuel and burn restored")
	var bag := Inventory.new(24, 0)
	check(back.refund_into(bag, false), "refund fits")
	check(bag.count_item(&"copper_ore") == 2 * (20 - inv.count_item(&"copper_ore")) / 2 and bag.count_item(&"coal") >= 2 and back.is_empty(),
		"demolish refund: queued ingredients and fuel return")
	var tiny := Inventory.new(1, 0)
	tiny.add_item(item("stone"), item("stone").max_stack_size)
	check(not fu.refund_into(tiny, true), "refund refused when the bag can't hold it")
	ProductionService.remove_state("t_save")


# ================================================================== tools, buffs, survival
func test_tool_durability() -> void:
	var axe := item("wooden_axe")
	var stone_axe := item("stone_axe")
	check(axe.has_durability() and stone_axe.tool_tier > axe.tool_tier, "axes have durability and tiers")
	var inv := Inventory.new(6, 0)
	inv.add_item(axe, 1)
	inv.add_item(stone_axe, 1)
	check(inv.best_tool(&"axe") == stone_axe, "best tool = highest tier")
	var s := inv.get_slot(inv.best_tool_slot(&"axe"))
	s.durability = 0
	check(s.is_broken() and inv.best_tool(&"axe") == axe, "broken tools are skipped")
	inv.get_slot(inv.best_tool_slot(&"axe")).durability = 0
	check(inv.best_tool(&"axe") == null and not inv.has_tool(&"axe"), "all broken: no tool")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(inv.to_dict()))
	var back := Inventory.new(6, 0)
	back.load_dict(saved, Registry.item_resolver())
	check(back.get_slot(0).durability == 0 and back.get_slot(1).durability == 0, "durability saved")
	var fresh := ItemStack.new(stone_axe, 1)
	check(fresh.durability == stone_axe.max_durability and fresh.durability_fraction() == 1.0, "new tools are at full durability")
	check(stone_axe.max_stack_size == 1, "tools don't stack")
	var dep: ResourceNodeData = load("res://data/world/resource_nodes/crystal_deposit.tres") if ResourceLoader.exists("res://data/world/resource_nodes/crystal_deposit.tres") else null
	check(dep != null and dep.required_tier >= 2, "crystal needs tier %d" % (dep.required_tier if dep else -1))
	check(item("copper_pickaxe").tool_tier >= (dep.required_tier if dep else 99), "copper pickaxe can mine crystal")


func test_buffs() -> void:
	var stats := CharacterStats.new()
	var b := BuffSystem.new()
	b.setup(stats)
	var nour := Registry.get_buff(&"nourished")
	var hearty := Registry.get_buff(&"hearty")
	check(nour != null and hearty != null, "buff definitions load")
	check(b.apply(nour) == "" and b.has(&"nourished"), "buff applied")
	b.tick(nour.duration * 0.5)
	check(b.apply(nour) == "" and absf(float(b.active[0].left) - nour.duration) < 0.01 and b.active.size() == 1, "same buff refreshes, no stacking")
	var same_group: BuffDefinition = null
	for id in [&"hearty", &"adventurer", &"soothing", &"brisk", &"hunter"]:
		var d := Registry.get_buff(id)
		if d and d.group == nour.group and d.id != nour.id:
			same_group = d
	if same_group:
		var stronger := same_group.tier >= nour.tier
		var res := b.apply(same_group)
		check((res == "") == stronger and b.has(same_group.id) == stronger, "same group: stronger replaces, weaker is refused")
	b.clear()
	b.apply(nour)
	var saved := b.to_dict()
	b.tick(nour.duration + 1.0)
	check(not b.has(&"nourished") and b.active.is_empty(), "buff expires")
	var b2 := BuffSystem.new()
	var restored_stats := CharacterStats.new()
	b2.setup(restored_stats)
	b2.load_list(JSON.parse_string(JSON.stringify(saved)))
	check(b2.has(&"nourished"), "buffs restored from save")
	b2.load_list([{"id": "nope", "left": 5}])
	check(b2.active.is_empty(), "unknown buff ignored")
	for id in [&"nourished", &"hearty", &"adventurer", &"soothing", &"brisk", &"hunter"]:
		b2.apply(Registry.get_buff(id))
	check(b2.active.size() <= BuffSystem.MAX_ACTIVE, "at most %d active" % BuffSystem.MAX_ACTIVE)
	b.free()
	b2.free()
	stats.free()
	restored_stats.free()


func test_survival() -> void:
	var old := Settings.survival_mode
	Settings.survival_mode = 1
	var s := Survival.new()
	s.simulate(0.0, 10.0)
	check(s.hunger < 100.0 and s.fatigue > 0.0, "hunger falls and fatigue rises over time (%.1f / %.1f)" % [s.hunger, s.fatigue])
	var h := s.hunger
	s.eat(25.0)
	check(absf(s.hunger - minf(h + 25.0, 100.0)) < 0.01, "eating restores hunger")
	s.rest(8.0)
	check(s.fatigue == 0.0 and s.hunger >= 5.0, "sleep clears fatigue")
	var saved := s.to_dict()
	var s2 := Survival.new()
	s2.load_dict(saved)
	check(absf(s2.hunger - s.hunger) < 0.01, "survival restored")
	Settings.survival_mode = 0
	var s3 := Survival.new()
	s3.simulate(0.0, 100.0)
	check(s3.hunger == 100.0 and s3.fatigue == 0.0, "survival off: nothing changes")
	Settings.survival_mode = old
	s.free()
	s2.free()
	s3.free()


class _Probe:
	extends RefCounted
	var spans: Array = []
	func simulate(a: float, b: float) -> void:
		spans.append([a, b])


func test_world_simulation_advance() -> void:
	var wt := WorldTime.new()
	wt.paused = true
	wt.hour = 20.0
	wt.day = 3
	var sim := WorldSimulation.new()
	sim.world_time = wt
	var p := _Probe.new()
	sim.register(p, 0.5, "probe")
	sim.register(p, 0.5, "probe")
	check(sim.system_names().size() == 1, "a system registers once")
	sim.advance_hours(10.0)
	check(wt.day == 4 and absf(wt.hour - 6.0) < 0.001, "advance crosses midnight (day %d, %.1f h)" % [wt.day, wt.hour])
	var total := 0.0
	for e in p.spans:
		total += float(e[1]) - float(e[0])
	check(absf(total - 10.0) < 0.001 and p.spans.size() == 1, "one pass covers the whole span")
	check(absf(sim.now() - (3 * 24.0 + 6.0)) < 0.001, "absolute hours = %.1f" % sim.now())
	wt.hour = 1.0  # clock moved backwards (load)
	sim.tick()
	var n := p.spans.size()
	sim.flush()
	check(p.spans.size() == n, "backwards clock never re-simulates")
	sim.resync()
	wt.advance(0.2)
	sim.tick()
	check(p.spans.size() == n, "interval respected (0.2 h < 0.5 h)")
	wt.advance(0.4)
	sim.tick()
	check(p.spans.size() == n + 1, "runs after its interval")
	sim.unregister(p)
	sim.advance_hours(5.0)
	check(p.spans.size() == n + 1, "unregistered systems stop")
	sim.free()
	wt.free()


# ================================================================== saves
func test_save_migration_v3() -> void:
	var chest_inv := Inventory.new(12, 0)
	chest_inv.add_item(item("stone"), 9)
	chest_inv.add_item(item("berries"), 4)
	var v2 := {
		"save_version": 2,
		"player": {"position": [1.0, 0.0, 1.0], "progression": {"level": 3, "xp": 40, "once": []}, "equipment": {}},
		"regions": {"verdant_wilds": {"placed": [
			{"item": "storage_chest", "pos": [503.0, 0.0, 503.0], "state": chest_inv.to_dict()},
			{"item": "campfire_kit", "pos": [507.0, 0.0, 503.0]},
			{"item": "mystery", "pos": [1.0, 0.0, 1.0]},
		]}},
	}
	var data := SaveService.migrate(JSON.parse_string(JSON.stringify(v2)))
	check(int(data.save_version) == SaveService.SAVE_VERSION, "migrated to v%d" % SaveService.SAVE_VERSION)
	var recs: Array = data.world.structures.records
	check(recs.size() == 2, "old chest + campfire became construction records")
	check(data.regions.verdant_wilds.placed.size() == 1, "unknown placed entries are kept")
	check(data.player.survival is Dictionary and data.player.buffs is Array, "survival + buffs added")
	check(int(data.player.progression.level) == 3, "progression kept")
	for k in ["farm", "production", "weather", "mine"]:
		check(data.world.get(k) is Dictionary, "world.%s present" % k)
	cm.clear()
	cm.load_dict(data.world.structures)
	var chest_id := ""
	for id in cm.records:
		if str(cm.records[id].def) == "small_chest":
			chest_id = id
	check(chest_id != "" and cm.container_for(chest_id).count_item(&"stone") == 9 and cm.container_for(chest_id).count_item(&"berries") == 4,
		"old chest contents restored")
	var refund := cm.refund_for(cm.record(chest_id), Registry.get_buildable(&"small_chest"))
	check(refund.size() == 1 and str(refund[0][0]) == "storage_chest", "migrated chest refunds its item")
	# idempotent and sanitizing
	var again := SaveService.migrate(JSON.parse_string(JSON.stringify(data)))
	check(again.world.structures.records.size() == 2, "migrating twice changes nothing")
	again.world.structures.records.append({"id": "bad", "def": "wall", "pos": [NAN, 0, 0]})
	again.player.survival.hunger = 500.0
	SaveService.migrate(again)
	check(again.world.structures.records.size() == 2 and float(again.player.survival.hunger) == 100.0, "bad records dropped, values clamped")
	cm.clear()
