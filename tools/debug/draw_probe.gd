extends Node
## Draw-call breakdown at a location: measures the frame, then hides one group of
## nodes at a time and reports how many draw calls each group costs.
## Run: xvfb-run -a godot --path . res://tools/debug/draw_probe.tscn -- --at=Cottage

var game: Game


func _ready() -> void:
	var at := "Cottage"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			at = a.trim_prefix("--at=")
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred(at)


func _calls() -> int:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _run(at: String) -> void:
	await get_tree().create_timer(2.0).timeout
	game._on_new_game()
	game.teleport(at)
	game.world_time.set_hour(9.0)
	await get_tree().create_timer(2.0).timeout
	var total := await _calls()
	print("probe %s total draw calls: %d" % [at, total])
	var groups := {
		"butterflies": [game.world.get_node_or_null("Butterflies")],
		"enemies": get_tree().get_nodes_in_group(&"enemies"),
		"phase2_content": [game.region.content],
		"leaf_fall": [game.world.get_node_or_null("LeafFall")],
		"river_fx": [game.world.get_node_or_null("RiverFX")],
		"player": [game.player],
		"p3_surface(pond,mine_entrance)": [game.systems.surface],
		"p3_seed_box": [game.systems.seed_box],
		"p3_farm": [game.systems.farm],
		"p3_construction": [game.systems.construction],
		"p3_mine(underground)": [game.systems.mine],
		"p3_weather": [game.systems.weather],
		"hud_and_ui": [],
	}
	for g in groups:
		var nodes: Array = groups[g]
		var hidden: Array = []
		for n in nodes:
			if n is Node3D and (n as Node3D).visible:
				(n as Node3D).visible = false
				hidden.append(n)
		if hidden.is_empty():
			continue
		var c := await _calls()
		print("  %-32s %3d draw calls" % [g, total - c])
		for n in hidden:
			(n as Node3D).visible = true
	get_tree().quit()
