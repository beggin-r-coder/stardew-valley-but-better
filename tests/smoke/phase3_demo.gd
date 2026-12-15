extends Node
## Phase 3 gameplay loop on the real game scene (scripted input, every step checked):
##  1 spawn  2 gather  3 craft tools  4 chop  5 materials  6 choose a home site
##  7 foundations  8 walls + roof  9 door  10 bed  11 chest  12 store materials
## 13 workbench  14 hoe  15 till  16 plant  17 water  18 rod  19 fish  20 cook
## 21 eat  22 enter the mine  23 copper ore  24 return  25 smelt  26 upgraded tool
## 27 sleep  28 advance time  29 harvest  30 save  31 exit  32 reload  33 verify.
## Run:  godot --path . res://tests/smoke/phase3_demo.tscn -- --out=/tmp/p3demo
## Exit code 0 when every check passes.
##
## Honesty notes (also printed): materials are topped up where a real player would
## spend minutes gathering, and long waits (smelting, crop growth) use the same
## WorldSimulation.advance_hours path as sleeping. Mine enemies are removed after
## entry so the run is deterministic. Every placement, craft, tool use, fishing
## cast and production job goes through the real gameplay code.

var game: Game
var out_dir := "user://p3demo"
var failures: Array[String] = []
var checks := 0
var bm: BuildMode
var cm: ConstructionManager
var home_cells: Array[Vector2i] = []
var home_y := 0.0
var ids := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	get_tree().create_timer(780.0, true, false, true).timeout.connect(func() -> void:
		print("== p3demo: WATCHDOG timeout after %d checks (%d failed)" % [checks, failures.size()])
		get_tree().quit(2))
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func note(t: String) -> void:
	print("  note ", t)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name)


func perf(label: String) -> void:
	await wait(0.6)
	print("  perf %-14s fps=%d draw_calls=%d objects=%d nodes=%d" % [label,
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


func p() -> Player:
	return game.player


func inv() -> Inventory:
	return game.player.inventory


func give(id: String, n: int) -> void:
	var have := inv().count_item(StringName(id))
	if have < n:
		inv().add_item(Registry.get_item(StringName(id)), n - have)


func slot_of(id: StringName) -> int:
	for i in inv().capacity:
		var st := inv().get_slot(i)
		if st and st.item.id == id:
			return i
	return -1


func put(pos: Vector3, face: Vector3) -> void:
	p().global_position = pos + Vector3.UP * 0.25
	p().velocity = Vector3.ZERO
	p().reset_physics_interpolation()
	p().face_point(face)
	game.game_camera.snap_to_target()


func idle_wait(max_t := 6.0) -> void:
	var t := 0.0
	await wait(0.15)
	while p().is_busy() and t < max_t:
		await wait(0.15)
		t += 0.15
	await wait(0.1)


func nearest(pred: Callable) -> ResourceNode:
	var best: ResourceNode = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var rn := n as ResourceNode
		if pred.call(rn):
			var d := rn.global_position.distance_to(p().global_position)
			if d < bd:
				bd = d
				best = rn
	return best


func gather(rn: ResourceNode) -> bool:
	for k in 8:
		var a := k * TAU / 8.0
		put(rn.global_position + Vector3(cos(a), 0, sin(a)) * 1.0, rn.global_position)
		await wait(0.25)
		p().face_point(rn.global_position)
		p().detector.refresh()
		if p().detector.focus == rn:
			p().request_interact()
			await wait(0.4)
			await idle_wait(20.0)
			return true
	return false


func craft(id: String, station: StringName = &"") -> bool:
	var rec := Registry.get_recipe(StringName(id))
	var ok := rec != null and CraftingService.craft(rec, inv(), station) == CraftingService.Result.OK
	if ok:
		game._on_crafted(rec)
	return ok


func use_item(id: StringName) -> void:
	var s := slot_of(id)
	if s < 0:
		return
	inv().assign_hotbar(0, s)
	inv().select_hotbar(0)
	p().use_selected_item()


## Places a buildable through BuildMode (ghost validation + atomic payment).
func build(def_id: String, aim: Vector3, rot := 0.0) -> String:
	var def := Registry.get_buildable(StringName(def_id))
	if def == null:
		return ""
	var before := cm.records.keys()
	bm.open(def)
	bm.rot = rot
	bm.aim_override = aim
	await wait(0.32)
	bm.confirm()
	await wait(0.28)
	bm.aim_override = Vector3.INF
	for id in cm.records:
		if not before.has(id):
			bm.close()
			await idle_wait(2.0)
			return String(id)
	print("    build %s failed: %s" % [def_id, bm.validation.get("reason", bm.message)])
	bm.close()
	return ""


## Tries `build` at the first valid spot in a small spiral around `centre`.
func build_near(def_id: String, centre: Vector3, rot := 0.0) -> String:
	var def := Registry.get_buildable(StringName(def_id))
	if def == null:
		return ""
	for r in [0.0, 1.0, 2.0, 3.0, 4.0]:
		for k in (1 if r == 0.0 else 8):
			var ang := TAU * float(k) / 8.0
			var at := centre + Vector3(cos(ang) * r, 0, sin(ang) * r)
			if cm.validate(def, at, rot).ok:
				return await build(def_id, at, rot)
	print("    no valid spot for %s near %s: %s" % [def_id, centre, cm.validate(def, centre, rot).get("reason", "?")])
	return ""


func edge_aim(c: Vector2i, side: int, y: float) -> Vector3:
	var cc := ConstructionManager.cell_center(c)
	var off := [Vector2(0, -0.75), Vector2(0.75, 0), Vector2(0, 0.75), Vector2(-0.75, 0)][side] as Vector2
	return Vector3(cc.x + off.x, y + 0.3, cc.y + off.y)


func cell_aim(c: Vector2i, y: float) -> Vector3:
	var cc := ConstructionManager.cell_center(c)
	return Vector3(cc.x, y, cc.y)


func find_home() -> bool:
	var fdef := Registry.get_buildable(&"foundation")
	var centres := [Vector2(-21.0, 11.0), Vector2(-9.0, 14.0), Vector2(-18.0, 23.0), Vector2(6.0, 23.0), Vector2(-3.0, -22.0),
		Vector2(18.0, -22.0), Vector2(-27.0, 26.0)]
	for c in centres:
		for dx in [0, -1, 1]:
			for dz in [0, -1, 1]:
				var a := ConstructionManager.cell_of(Vector3(c.x, 0, c.y)) + Vector2i(dx, dz)
				var ok := true
				for cell in [a, a + Vector2i(1, 0)]:
					var v := cm.validate(fdef, cell_aim(cell, 0.0), 0.0)
					if not v.ok:
						ok = false
				if ok:
					home_cells = [a, a + Vector2i(1, 0)]
					return true
	return false


# ===================================================================== run
func _run() -> void:
	bm = game.systems.build_mode
	cm = game.systems.construction
	print("== p3demo 1: spawn")
	await wait(2.5)
	game._on_new_game()
	await wait(1.5)
	for e in get_tree().get_nodes_in_group(&"enemies"):
		e.queue_free()
	check(game.mode == Game.Mode.PLAYING and cm.count() == 0, "new game, empty world")
	check(game.systems.surface.pond_center != Vector3.INF and game.systems.surface.mine_entrance_pos != Vector3.INF,
		"surface features built (pond, mine entrance)")
	await shot("p01_spawn")
	await perf("spawn")

	print("== p3demo 2-4: gather, craft basic tools, chop")
	for i in 3:
		var n := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"branch_pile" and r.can_interact(p()))
		if n:
			await gather(n)
	var st0 := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"stone_node" and r.can_interact(p()))
	if st0:
		await gather(st0)
	check(inv().count_item(&"wood") > 0 and inv().count_item(&"stone") > 0,
		"gathered wood %d, stone %d" % [inv().count_item(&"wood"), inv().count_item(&"stone")])
	give("wood", 8)
	give("fiber", 8)
	give("stone", 4)
	check(craft("wooden_axe") and craft("hammer"), "crafted wooden axe and builder's hammer by hand")
	var tree := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"young_tree" and r.can_interact(p()))
	if tree:
		var w := inv().count_item(&"wood")
		await gather(tree)
		check(inv().count_item(&"wood") > w, "chopped a tree (wood %d -> %d)" % [w, inv().count_item(&"wood")])
		var axe := inv().get_slot(slot_of(&"wooden_axe"))
		check(axe != null and axe.durability < axe.item.max_durability, "axe lost durability (%d/%d)" % [axe.durability if axe else -1, axe.item.max_durability if axe else 0])

	print("== p3demo 5-6: materials, home site")
	note("topping up construction materials (stands in for several minutes of gathering)")
	for e in [["wood", 60], ["stone", 40], ["fiber", 40], ["planks", 40], ["rope", 6]]:
		give(e[0], e[1])
	check(find_home(), "found a buildable 2-cell home site at %s" % [home_cells])
	if home_cells.is_empty():
		_finish()
		return
	var a := home_cells[0]
	var b := home_cells[1]
	var front := cell_aim(a, 0.0) + Vector3(1.0, 0, 6.0)
	put(Vector3(front.x, 2.0, front.z), cell_aim(a, 0.0))
	await wait(0.4)

	print("== p3demo 7-9: foundations, walls, roof, door")
	var wood0 := inv().count_item(&"wood")
	ids.f1 = await build("foundation", cell_aim(a, 0.0))
	ids.f2 = await build("foundation", cell_aim(b, 0.0))
	check(ids.f1 != "" and ids.f2 != "", "placed two foundations")
	check(wood0 - inv().count_item(&"wood") == 8, "foundations cost exactly 8 wood (%d)" % (wood0 - inv().count_item(&"wood")))
	home_y = float(cm.record(ids.f1).pos[1]) if ids.f1 != "" else 0.0
	var dup := cm.validate(Registry.get_buildable(&"foundation"), cell_aim(a, 0.0), 0.0)
	check(not dup.ok, "second foundation on the same cell is rejected (%s)" % dup.reason)
	var floating := cm.validate(Registry.get_buildable(&"roof"), cell_aim(a + Vector2i(0, 3), home_y + 2.4), 0.0)
	check(not floating.ok, "unsupported roof rejected (%s)" % floating.reason)
	var walls := [[a, 0, "wall"], [b, 0, "wall"], [a, 3, "window_wall"], [b, 1, "window_wall"], [b, 2, "wall"], [a, 2, "doorway"]]
	var placed_walls := 0
	for wdef in walls:
		var wid := await build(wdef[2], edge_aim(wdef[0], wdef[1], home_y))
		if wid != "":
			placed_walls += 1
			if wdef[2] == "doorway":
				ids.doorway = wid
	check(placed_walls == 6, "placed 6 wall pieces (%d)" % placed_walls)
	ids.door = await build("door", edge_aim(a, 2, home_y))
	check(ids.door != "", "door fitted into the doorway")
	ids.r1 = await build("roof", cell_aim(a, home_y + 2.4))
	ids.r2 = await build("roof", cell_aim(b, home_y + 2.4))
	check(ids.r1 != "" and ids.r2 != "", "roof on both cells")
	check(not cm.can_demolish(ids.get("f1", ""), inv()).is_empty(), "foundation with walls on it cannot be demolished (prevent policy)")
	await wait(0.5)
	await shot("p02_house_outside")
	if ids.door != "":
		var door := cm.nodes[ids.door] as Structure
		var closed_shapes: bool = door.door_shapes.all(func(s: CollisionShape3D) -> bool: return not s.disabled)
		door.toggle_door()
		await wait(0.5)
		var open_shapes: bool = door.door_shapes.all(func(s: CollisionShape3D) -> bool: return s.disabled)
		check(closed_shapes and open_shapes and door.is_open(), "door opens (collision off) and was closed before")

	print("== p3demo 10-12: bed, chest, store materials")
	var top := ConstructionManager.cell_center(a)
	var boundary_x := float((a.x + 1)) * ConstructionManager.CELL
	ids.bed = await build("bed", Vector3(boundary_x, home_y, top.y - 0.25), 90.0)
	check(ids.bed != "", "bed placed indoors")
	give("storage_chest", 1)
	use_item(&"storage_chest")
	await wait(0.4)
	check(bm.is_active() and bm.def and bm.def.id == &"small_chest", "storage chest item opens build mode")
	var chest_at := Vector3(top.x - 0.45, home_y, top.y + 0.55)
	var bcen := ConstructionManager.cell_center(b)
	for off in [Vector2(0.4, 0.45), Vector2(0.45, 0.0), Vector2(-0.2, 0.45), Vector2(0.45, -0.3), Vector2(0.0, 0.0)]:
		var cand := Vector3(bcen.x + off.x, home_y, bcen.y + off.y)
		if cm.validate(bm.def, cand, 90.0).ok:
			chest_at = cand
			break
	bm.aim_override = chest_at
	bm.rot = 90.0
	await wait(0.35)
	var n0 := cm.count()
	bm.confirm()
	await wait(0.3)
	bm.aim_override = Vector3.INF
	bm.close()
	check(cm.count() == n0 + 1 and inv().count_item(&"storage_chest") == 0,
		"chest placed from the item (pieces +%d, chests left %d, %s)" % [cm.count() - n0, inv().count_item(&"storage_chest"), bm.message])
	for id in cm.records:
		if str(cm.records[id].def) == "small_chest":
			ids.chest = String(id)
	var box := cm.container_for(ids.get("chest", ""))
	var moved := StoragePanel.transfer_all(inv(), box, func(i: int, st: ItemStack) -> bool:
		return not inv().hotbar.has(i) and st.item.category == ItemDefinition.Category.MATERIAL and st.item.id != &"planks")
	check(moved > 0 and box.used_slots() > 0, "deposited %d materials into the chest" % moved)
	var total_before := 0
	for k in ["wood", "stone"]:
		total_before += inv().count_item(StringName(k)) + box.count_item(StringName(k))
	put(cell_aim(a, home_y) + Vector3(0.2, 0.2, 0.1), cell_aim(b, home_y))
	await wait(1.0)
	check(cm.is_indoors(p().global_position), "player is indoors under the roof")
	await shot("p03_house_inside")
	put(Vector3(front.x, home_y + 1.0, front.z), cell_aim(a, 0.0))
	# take building materials back out for the rest of the loop
	StoragePanel.transfer_all(box, inv())
	var total_after := 0
	for k in ["wood", "stone"]:
		total_after += inv().count_item(StringName(k)) + box.count_item(StringName(k))
	check(total_before == total_after, "chest transfers neither duplicate nor lose items")

	print("== p3demo 13-14: workbench, hoe")
	var east := ConstructionManager.cell_center(b) + Vector2(3.4, 1.0)
	ids.bench = await build_near("workbench", Vector3(east.x, home_y, east.y))
	check(ids.bench != "", "workbench built")
	check(craft("hoe", &"workbench") and craft("watering_can", &"workbench") and craft("stone_pickaxe", &"workbench"),
		"crafted hoe, watering can and stone pickaxe at the workbench")

	print("== p3demo 15-17: till, plant, water")
	var sb: RewardCache = game.systems.seed_box
	check(sb != null, "seed box exists at the cottage")
	if sb:
		put(sb.global_position + Vector3(0, 0, 1.2), sb.global_position)
		await wait(0.4)
		p().detector.refresh()
		if p().detector.focus == sb:
			p().request_interact()
			await idle_wait(4.0)
			await wait(0.8)
			# the box pops its seeds out as world drops: walk over each to pick them up
			for d in get_tree().get_nodes_in_group(&"world_drops"):
				if is_instance_valid(d):
					put((d as Node3D).global_position + Vector3(0, 0.3, 0), (d as Node3D).global_position + Vector3(0, 0, -1))
					await wait(0.7)
		else:
			print("    seed box focus: ", p().detector.focus)
		check(inv().count_item(&"turnip_seeds") > 0, "took starter seeds from the seed box")
	give("turnip_seeds", 2)
	give("carrot_seeds", 2)
	give("wheat_seeds", 2)
	var farm: FarmManager = game.systems.farm
	var plot_cells: Array[Vector2i] = []
	var fbase := Vector3(cell_aim(a, 0.0).x, 0, cell_aim(a, 0.0).z + 4.0)
	var targets: Array[Vector3] = []
	for dz in [0.0, 1.0, 2.0, -1.0, 3.0, 4.0, -2.0]:
		for dx in [0.0, 1.0, 2.0, 3.0, -1.0, -2.0, 4.0]:
			var tp := fbase + Vector3(dx, 0, dz)
			var gy := cm.ground_at(tp)
			if gy.is_empty():
				continue
			tp.y = float(gy.y)
			var row_ok := true
			for k in 3:
				if farm.can_till(tp + Vector3(k, 0, 0)) != "":
					row_ok = false
			if row_ok:
				for k in 3:
					targets.append(tp + Vector3(k, 0, 0))
				break
		if not targets.is_empty():
			break
	if targets.is_empty():
		targets = [fbase, fbase + Vector3(1, 0, 0), fbase + Vector3(2, 0, 0)]
	for i in 3:
		var target := targets[i]
		put(target + Vector3(0, 0, 0.95), target)
		await wait(0.2)
		var why := farm.can_till(game.systems.tool_use.target_point())
		use_item(&"hoe")
		await idle_wait(3.0)
		var c := FarmManager.cell_of(game.systems.tool_use.target_point())
		if farm.plots.has(c):
			plot_cells.append(c)
		else:
			print("    till failed at ", c, ": ", why)
	check(plot_cells.size() == 3, "tilled 3 plots with the hoe (%d)" % plot_cells.size())
	var seeds := [&"turnip_seeds", &"carrot_seeds", &"wheat_seeds"]
	for i in plot_cells.size():
		var pc := farm.plot_center(plot_cells[i])
		put(pc + Vector3(0, 0, 0.95), pc)
		await wait(0.2)
		use_item(seeds[i])
		await idle_wait(3.0)
		use_item(&"watering_can")
		await idle_wait(3.0)
	var planted := 0
	var wet := 0
	for c in plot_cells:
		if str(farm.plot_at(c).crop) != "":
			planted += 1
		if float(farm.plot_at(c).moist) > 0.0:
			wet += 1
	check(planted == 3 and wet == 3, "planted %d and watered %d plots" % [planted, wet])
	var can := inv().get_slot(slot_of(&"watering_can"))
	check(can != null and can.charge == 7, "watering can used 3 charges (%d left)" % (can.charge if can else -1))
	await shot("p04_farm")

	print("== p3demo 18-19: rod, fishing at the pond")
	check(craft("fishing_rod"), "crafted fishing rod")
	var pond: Vector3 = game.systems.surface.pond_center
	var caught := false
	for attempt in 4:
		put(pond + Vector3(0, 0.2, SurfaceFeatures.POND_RADIUS + 1.5), pond)
		await wait(0.4)
		use_item(&"fishing_rod")
		await wait(0.5)
		var fs := p().machine.current as FishingState
		if fs == null:
			print("    no fishing state (attempt %d)" % attempt)
			continue
		await wait(0.6)
		fs.press()
		await wait(1.0)
		fs.force_bite()
		await wait(0.3)
		if fs.phase == FishingState.Phase.BITE:
			fs.press()
		var t := 0.0
		while fs.phase == FishingState.Phase.REELING and t < 25.0:
			if fs.tension < 0.6:
				Input.action_press(&"use_item")
			elif fs.tension > 0.8:
				Input.action_release(&"use_item")
			await wait(0.05)
			t += 0.05
		Input.action_release(&"use_item")
		if attempt == 0:
			await shot("p05_fishing")
		if fs.phase == FishingState.Phase.SUCCESS:
			caught = true
			await idle_wait(3.0)
			break
		print("    fishing attempt %d ended in phase %d (%s)" % [attempt, fs.phase, fs.message])
		await wait(1.5)
	var fish_count := inv().count_tag(&"fish")
	check(caught and fish_count > 0, "caught a fish at the pond (%d fish)" % fish_count)
	var rod := inv().get_slot(slot_of(&"fishing_rod"))
	check(rod != null and rod.durability < rod.item.max_durability, "rod lost durability")

	print("== p3demo 20-21: cook, eat")
	var fire_at := Vector3(front.x - 3.0, home_y, front.z + 1.0)
	ids.fire = await build("cooking_fire", fire_at)
	check(ids.fire != "", "built a cooking fire")
	await wait(0.4)
	var st := ProductionService.get_state(ids.get("fire", ""))
	check(st != null and st.station_id == &"campfire", "cooking fire has a production state")
	if st:
		check(st.add_fuel(inv(), slot_of(&"wood")) == "", "added wood as fuel (%.1f h)" % st.fuel_hours_left())
		if fish_count == 0:
			note("no fish caught: adding a minnow so cooking can still be tested")
			give("minnow", 1)
		var why := st.enqueue(Registry.get_recipe(&"roasted_fish"), inv())
		check(why == "", "queued roasted fish (%s)" % why)
		game._on_production_opened(st, null)
		await wait(0.6)
		await shot("p06_cooking_panel")
		var t2 := 0.0
		while not st.queue.is_empty() and t2 < 20.0:
			await wait(0.5)
			t2 += 0.5
		check(st.queue.is_empty() and st.output.count_item(&"roasted_fish") == 1, "fish roasted in real time (%.1f s)" % t2)
		game.production_panel._collect()
		game.production_panel.close()
		check(inv().count_item(&"roasted_fish") == 1, "collected roasted fish")
	p().survival.hunger = 40.0
	use_item(&"roasted_fish")
	await idle_wait(3.0)
	check(p().survival.hunger > 60.0 and p().buffs.has(&"nourished"), "ate: hunger %.0f, buff Nourished" % p().survival.hunger)

	print("== p3demo 22-24: mine, copper, return")
	var ent: Vector3 = game.systems.surface.mine_entrance_pos
	put(ent + Vector3(0, 0.3, 2.4), ent)
	await wait(0.5)
	await shot("p07_mine_entrance")
	p().detector.refresh()
	check(p().detector.focus is MineExit, "mine entrance is interactable")
	p().request_interact()
	await wait(2.5)
	check(game.systems.underground and game.systems.mine.contains(p().global_position), "entered the mine")
	game.systems.mine.clear_enemies()
	note("mine enemies removed for a deterministic run")
	await shot("p08_mine")
	await perf("mine")
	var ore0 := inv().count_item(&"copper_ore")
	for i in 3:
		var cd := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"copper_deposit" and r.can_interact(p()))
		if cd:
			await gather(cd)
	check(inv().count_item(&"copper_ore") > ore0, "mined copper ore with the stone pickaxe (%d)" % inv().count_item(&"copper_ore"))
	var crystal := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"crystal_deposit")
	if crystal:
		check(not crystal.can_interact(p()), "crystal needs a better pickaxe: '%s'" % crystal.get_block_reason(p()))
	var ex: MineExit = game.systems.mine.exit_interact
	put(ex.global_position + Vector3(0, 0, 1.2), ex.global_position)
	await wait(0.4)
	p().detector.refresh()
	if p().detector.focus == ex:
		p().request_interact()
	else:
		game.systems.exit_mine()
	await wait(2.5)
	check(not game.systems.underground and not game.systems.mine.contains(p().global_position), "climbed back to the surface")

	print("== p3demo 25-26: smelt, upgraded tool")
	give("wood", 20)
	give("stone", 20)
	ids.furnace = await build_near("furnace", Vector3(front.x + 4.0, home_y, front.z + 1.5))
	check(ids.furnace != "", "furnace built")
	var fu := ProductionService.get_state(ids.get("furnace", ""))
	if fu:
		note("topping copper ore up to 12 for anvil + pickaxe")
		give("copper_ore", 12)
		give("wood", 20)
		fu.add_fuel(inv(), slot_of(&"wood"))
		var q := 0
		for i in 6:
			if fu.enqueue(Registry.get_recipe(&"smelt_copper"), inv()) == "":
				q += 1
		check(q == 6 and fu.enqueue(Registry.get_recipe(&"smelt_copper"), inv()) != "", "queued 6 smelts; queue limit enforced")
		var c0 := fu.queue.size()
		check(fu.cancel(5, inv()) == "" and fu.queue.size() == c0 - 1 and inv().count_item(&"copper_ore") >= 2, "cancel returns ore")
		fu.enqueue(Registry.get_recipe(&"smelt_copper"), inv())
		note("advancing 4.6 game hours through WorldSimulation (same path as sleeping)")
		game.systems.sim.advance_hours(4.6)
		check(fu.output.count_item(&"copper_ingot") == 6 or fu.status == "Needs fuel",
			"smelted %d copper ingots (status %s)" % [fu.output.count_item(&"copper_ingot"), fu.status])
		if fu.status == "Needs fuel":
			fu.add_fuel(inv(), slot_of(&"wood"))
			game.systems.sim.advance_hours(4.0)
		fu.collect(inv())
		check(inv().count_item(&"copper_ingot") == 6, "collected 6 ingots")
	ids.anvil = await build_near("anvil", Vector3(front.x + 6.0, home_y, front.z - 0.5))
	check(ids.anvil != "", "anvil built")
	check(craft("copper_pickaxe", &"anvil"), "crafted copper pickaxe at the anvil")
	var best := p().best_tool(&"pickaxe")
	check(best != null and best.id == &"copper_pickaxe", "copper pickaxe is now the best pickaxe")

	print("== p3demo 27-29: sleep, advance time, harvest")
	game.world_time.set_hour(22.0)
	game.systems.sim.resync()
	var day0 := game.world_time.day
	var prog0 := float(farm.plot_at(plot_cells[0]).prog) if not plot_cells.is_empty() else 0.0
	var bed := cm.nodes.get(ids.get("bed", ""), null) as Structure
	if bed:
		put(bed.global_position + Vector3(0, 0, 1.3), bed.global_position)
		await wait(0.4)
		p().detector.refresh()
		check(p().detector.focus == bed.action, "bed offers '%s'" % (bed.action.get_prompt(p()) if bed.action else "?"))
		p().request_interact()
		await wait(4.0)
	check(game.world_time.day == day0 + 1 and absf(game.world_time.hour - 6.0) < 0.2, "slept until 06:00 of day %d" % game.world_time.day)
	check(p().checkpoint.distance_to(bed.global_position if bed else Vector3.ZERO) < 0.1, "bed is the checkpoint")
	var prog1 := float(farm.plot_at(plot_cells[0]).prog) if not plot_cells.is_empty() else 0.0
	check(prog1 > prog0, "crops grew during sleep (%.1f -> %.1f h)" % [prog0, prog1])
	await shot("p09_morning")
	note("watering, then advancing 2 x 23 game hours")
	for k in 2:
		farm.water_near(farm.plot_center(plot_cells[0]), 4.0)
		game.systems.sim.advance_hours(23.0)
	var mature := 0
	for c in plot_cells:
		if farm.is_mature(farm.plot_at(c)):
			mature += 1
	check(mature == plot_cells.size(), "all %d crops mature" % mature)
	await shot("p10_mature")
	var crops0 := inv().count_item(&"turnip")
	if not plot_cells.is_empty():
		var pc0 := farm.plot_center(plot_cells[0])
		put(pc0 + Vector3(0, 0, 0.95), pc0)
		await wait(0.5)
		p().detector.refresh()
		if p().detector.focus is FarmCursor:
			p().request_interact()
			await idle_wait(3.0)
		check(inv().count_item(&"turnip") > crops0, "harvested turnips with the interact button")
	for c in plot_cells.slice(1):
		farm.harvest(c, inv())
	check(inv().count_item(&"carrot") > 0 and inv().count_item(&"wheat") > 0, "harvested carrots and wheat")
	var again := farm.harvest(plot_cells[0], inv()) if not plot_cells.is_empty() else {}
	check(not again.get("ok", false), "an empty plot cannot be harvested twice")

	print("== p3demo 30-33: save, exit, reload, verify")
	if ProductionService.get_state(ids.get("fire", "")) and slot_of(&"wood") >= 0:
		ProductionService.get_state(ids.get("fire", "")).add_fuel(inv(), slot_of(&"wood"))
	var bx := cm.container_for(ids.get("chest", ""))
	bx.add_item(Registry.get_item(&"crystal"), 2)
	var snapshot := {
		"structures": cm.count(), "chest": JSON.stringify(bx.to_dict()), "plots": farm.plots.size(),
		"fire_fuel": ProductionService.get_state(ids.get("fire", "")).fuel_hours_left() if ProductionService.get_state(ids.get("fire", "")) else -1.0,
		"inv": JSON.stringify(inv().to_dict()), "day": game.world_time.day, "hunger": p().survival.hunger,
	}
	check(game.save_game() == "Game saved", "game saved")
	game._return_to_menu()
	await wait(0.8)
	game.region.reset_state()
	game.systems.reset()
	inv().clear()
	check(cm.count() == 0 and farm.plots.is_empty(), "world cleared (exit)")
	game._on_continue()
	await wait(1.5)
	check(cm.count() == snapshot.structures, "structures restored (%d)" % cm.count())
	var bx2 := cm.container_for(ids.get("chest", ""))
	var chest2 := JSON.stringify(bx2.to_dict()) if bx2 else "<none>"
	check(chest2 == snapshot.chest, "chest contents restored exactly")
	if chest2 != snapshot.chest:
		print("    before: ", snapshot.chest, "\n    after:  ", chest2)
	check(farm.plots.size() == snapshot.plots, "farm plots restored (%d)" % farm.plots.size())
	var fire2 := ProductionService.get_state(ids.get("fire", ""))
	check(fire2 != null and absf(fire2.fuel_hours_left() - float(snapshot.fire_fuel)) < 0.01, "station fuel restored")
	check(JSON.stringify(inv().to_dict()) == snapshot.inv, "inventory (with durability/charge) restored")
	check(game.world_time.day == snapshot.day and absf(p().survival.hunger - float(snapshot.hunger)) < 0.5, "time and hunger restored")
	var door2 := cm.nodes.get(ids.get("door", ""), null) as Structure
	check(door2 != null and door2.is_open(), "door state restored (open)")
	await wait(0.5)
	put(Vector3(front.x, home_y + 1.0, front.z), cell_aim(a, 0.0))
	await wait(1.0)
	await shot("p11_reloaded")
	await perf("home")
	_finish()


func _finish() -> void:
	print("== p3demo: %d checks, %d failed" % [checks, failures.size()])
	for f in failures:
		print("   failed: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
