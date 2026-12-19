extends Node
## End-to-end smoke test: boots the real game scene, plays a short scripted session
## (new game -> gather -> craft -> place -> save -> load) and captures screenshots.
## Run (needs a display; use xvfb-run on Linux CI):
##   godot --path . res://tests/smoke/smoke_runner.tscn -- --out=/tmp/shots
## Exits with code 0 when every check passes, 1 otherwise.

var game: Game
var out_dir := "user://smoke"
var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	# isolate from the player's real save
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures.append(what)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name)


func perf(label: String) -> void:
	await wait(0.6)
	print("  perf %-14s fps=%d draw_calls=%d objects=%d prims=%d nodes=%d" % [label,
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


func nearest_node(pred: Callable) -> ResourceNode:
	var best: ResourceNode = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var rn := n as ResourceNode
		if pred.call(rn):
			var d := rn.global_position.distance_to(game.player.global_position)
			if d < bd:
				bd = d
				best = rn
	return best


func gather(rn: ResourceNode) -> bool:
	var p := game.player
	# approach from whichever side gives this node the interaction focus
	var focused := false
	for k in 8:
		var a := k * TAU / 8.0
		p.global_position = rn.global_position + Vector3(cos(a), 0, sin(a)) * 1.0 + Vector3.UP * 0.3
		await wait(0.25)
		p.face_point(rn.global_position)
		p.detector.refresh()
		if p.detector.focus == rn:
			focused = true
			break
	if not focused:
		print("    (focus was %s)" % [p.detector.focus])
		return false
	p.request_interact()
	# strike-based nodes take several swings: wait until the player is done
	await wait(0.5)
	var t := 0.0
	while p.is_busy() and t < 15.0:
		await wait(0.25)
		t += 0.25
	await wait(0.4)
	return true


func _run() -> void:
	print("== smoke: menu")
	await wait(2.5)
	check(game.mode == Game.Mode.MENU, "starts in main menu over live world")
	await shot("01_main_menu")
	await perf("menu")

	print("== smoke: new game")
	game._on_new_game()
	await wait(1.5)
	check(game.mode == Game.Mode.PLAYING, "new game enters PLAYING")
	await shot("02_spawn_morning")
	await perf("spawn")

	print("== smoke: movement")
	var p := game.player
	var start := p.global_position
	Input.action_press("move_right")
	await wait(1.0)
	Input.action_release("move_right")
	check(p.global_position.distance_to(start) > 1.5, "player walks with move action (%.2f m)" % p.global_position.distance_to(start))
	Input.action_press("move_down")
	Input.action_press("sprint")
	await wait(0.4)
	await shot("03_running")
	await wait(0.4)
	Input.action_release("move_down")
	Input.action_release("sprint")
	await wait(0.3)

	print("== smoke: gathering")
	var inv := p.inventory
	var branch := nearest_node(func(n: ResourceNode) -> bool: return n.data.id == &"branch_pile" and n.can_interact(p))
	check(branch != null, "found a branch pile")
	if branch:
		var before := inv.count_item(&"wood")
		check(await gather(branch), "interaction focus on branch pile")
		await shot("04_gathered")
		check(inv.count_item(&"wood") > before, "gathering grants wood (%d -> %d)" % [before, inv.count_item(&"wood")])
	var stone := nearest_node(func(n: ResourceNode) -> bool: return n.data.id == &"stone_node" and n.can_interact(p))
	if stone:
		var sb := inv.count_item(&"stone")
		await gather(stone)
		if inv.count_item(&"stone") == sb:
			# The swing can start a frame late after the teleport; one more try,
			# logged so a real regression still shows up as a failure.
			print("    (stone gather retried: state %s)" % p.machine.current_name)
			await gather(stone)
		check(inv.count_item(&"stone") > sb, "gathering grants stone")
	var log_node := nearest_node(func(n: ResourceNode) -> bool: return n.data.id == &"log_large")
	if log_node:
		check(not log_node.can_interact(p), "large log blocked without axe: '%s'" % log_node.get_block_reason(p))

	print("== smoke: crafting")
	game.debug_give_resources()
	game.teleport("Cottage")
	await wait(0.8)
	var r_axe: CraftingRecipe = null
	for r in Registry.recipes_for_station(&"workbench"):
		if r.id == &"wooden_axe":
			r_axe = r
	game._open_panel(game.crafting_panel, &"workbench")
	await wait(0.6)
	await shot("05_crafting_panel")
	var res := CraftingService.craft(r_axe, inv, &"workbench")
	check(res == CraftingService.Result.OK and inv.count_item(&"wooden_axe") == 1, "craft axe at workbench")
	game.crafting_panel.close()
	await wait(0.3)
	if log_node:
		check(log_node.can_interact(p), "large log unlocked with axe")
	game._open_panel(game.inventory_panel)
	await wait(0.6)
	await shot("06_inventory_panel")
	game.inventory_panel.close()
	await wait(0.3)

	print("== smoke: placement")
	game.teleport("Spawn")
	await wait(0.6)
	inv.add_item(Registry.get_item(&"campfire_kit"), 1)
	var slot := -1
	for i in inv.capacity:
		if not inv.is_slot_empty(i) and inv.get_slot(i).item.id == &"campfire_kit":
			slot = i
	inv.assign_hotbar(0, slot)
	inv.select_hotbar(0)
	# Phase 3: placeable items open build mode (ghost preview); confirming places it
	var placed_before: int = game.systems.construction.count()
	p.use_selected_item()
	await wait(0.6)
	check(game.systems.build_mode.is_active(), "campfire kit opens build mode")
	game.systems.build_mode.confirm()
	await wait(0.5)
	var placed_after: int = game.systems.construction.count()
	check(placed_after == placed_before + 1 and inv.count_item(&"campfire_kit") == 0, "campfire kit places a campfire")
	game.systems.build_mode.close()

	print("== smoke: save / load")
	var inv_before := JSON.stringify(inv.to_dict())
	var pos_before := p.global_position
	check(game.save_game() == "Game saved", "save game")
	inv.clear()
	p.global_position += Vector3(5, 0, 5)
	var msg := game.load_game()
	await wait(0.3)
	check(JSON.stringify(inv.to_dict()) == inv_before, "inventory restored on load (%s)" % msg)
	check(p.global_position.distance_to(pos_before) < 0.5, "position restored on load")
	check(game.systems.construction.count() == placed_after, "placed campfire restored")
	if branch:
		var st: Dictionary = game.build_save_data()["regions"]["verdant_wilds"]["nodes"]
		check(st.has(branch.persistent_id), "gathered node state is part of the save")

	print("== smoke: day / night + locations")
	game.teleport("AbandonedCamp")
	game.world_time.set_hour(19.2)
	await wait(1.2)
	await shot("07_camp_sunset")
	game.world_time.set_hour(23.0)
	await wait(1.2)
	await shot("08_camp_night")
	await perf("camp_night")
	game.world_time.set_hour(13.0)
	game.teleport("Bridge")
	await wait(1.2)
	await shot("09_bridge_noon")
	game.teleport("Ruins")
	await wait(1.2)
	await shot("10_ruins")
	game.teleport("Cottage")
	game.world_time.set_hour(9.0)
	await wait(1.2)
	await shot("11_cottage")
	await perf("cottage")
	game.teleport("RidgeLookout")
	game.world_time.set_hour(17.5)
	await wait(1.2)
	await shot("12_lookout")

	print("== smoke: pause + quality presets")
	game._pause()
	await wait(0.5)
	check(get_tree().paused, "pause menu pauses tree")
	await shot("13_pause")
	game._open_settings("pause")
	await wait(0.5)
	await shot("13b_settings")
	game.settings_panel.close()
	await wait(0.4)
	game._resume()
	for q in [0, 3]:
		Settings.set_quality(q)
		await wait(0.8)
		await perf("q_" + Settings.QUALITY_NAMES[q])
	Settings.set_quality(2)
	Settings.set_value("force_touch_controls", true)
	game.teleport("Spawn")
	await wait(0.8)
	await shot("14_touch_controls")
	# virtual joystick: finger down on the left half, drag right
	var t0 := p.global_position
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = Vector2(200, 520)
	down.pressed = true
	Input.parse_input_event(down)
	await wait(0.05)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(290, 520)
	Input.parse_input_event(drag)
	await wait(0.8)
	print("    joystick: state=%s vec=%s" % [p.machine.current_name, game.touch._joy_vec])
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = drag.position
	up.pressed = false
	Input.parse_input_event(up)
	await wait(0.2)
	check(p.global_position.x - t0.x > 1.0, "touch joystick moves player (%.2f m)" % (p.global_position.x - t0.x))
	check(not Input.is_action_pressed("move_right"), "joystick release clears movement")
	# touch interact button reads the nearby signpost
	game.teleport("Spawn")
	await wait(0.4)
	var sign_node: ReadableSign = null
	for r in get_tree().get_nodes_in_group(&"readables"):
		if sign_node == null or r.global_position.distance_to(p.global_position) < sign_node.global_position.distance_to(p.global_position):
			sign_node = r
	p.global_position = sign_node.global_position + Vector3(0, 0.3, 1.0)
	await wait(0.3)
	p.face_point(sign_node.global_position)
	p.detector.refresh()
	var btn := InputEventScreenTouch.new()
	btn.index = 1
	btn.position = game.touch.button_pos("interact")
	btn.pressed = true
	Input.parse_input_event(btn)
	await wait(0.1)
	btn = btn.duplicate()
	btn.pressed = false
	Input.parse_input_event(btn)
	await wait(1.0)
	check(game.hud.is_dialog_open(), "touch interact button reads signpost")
	await shot("15_sign_dialog")
	var close := InputEventAction.new()
	close.action = &"interact"
	close.pressed = true
	Input.parse_input_event(close)
	await wait(0.5)
	check(not game.hud.is_dialog_open() and p.input_enabled, "dialog closes and control returns")
	Settings.set_value("force_touch_controls", false)

	SaveService.delete_save()
	print("== smoke: %d checks, %d failed" % [checks, failures.size()])
	for f in failures:
		print("   - ", f)
	get_tree().quit(1 if failures.size() > 0 else 0)
