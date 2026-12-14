extends Node
## Visual check for interactive grass: finds the densest meadow near spawn,
## then captures the grass swaying, parting while the player walks through it,
## and springing back afterwards. Also prints frame stats there.
##   xvfb-run -a godot --path . res://tests/visual/grass_capture.tscn -- --out=/tmp/grass

var game: Game
var out_dir := "user://grass_capture"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred()


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name)


func _run() -> void:
	await wait(1.0)
	game._on_new_game()
	await wait(1.0)
	var p := game.player
	var trail := p.get_node("GrassTrail") as GrassTrail
	game.world_time.set_hour(10.5)
	# densest grass within 14 m of spawn, away from the river
	var spawn := p.global_position
	var best := spawn
	var bd := -1.0
	for z in range(-28, 29):
		for x in range(-28, 29):
			var q := spawn + Vector3(x * 0.5, 0, z * 0.5)
			var d := 0.0
			for o in [Vector3.ZERO, Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1), Vector3(3, 0, 0)]:
				d += trail.density_at(q + o)
			if d > bd:
				bd = d
				best = q
	print("  meadow at ", best, " density ", bd)
	p.global_position = best + Vector3(-2.5, 1.0, 0)
	game.game_camera.set_zoom(2)
	game.game_camera.snap_to_target()
	await wait(1.5)
	await shot("g01_wind_a")
	await wait(0.7)
	await shot("g02_wind_b")
	print("  stats fps=%d draw_calls=%d objects=%d" % [Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	Input.action_press("move_right")
	await wait(0.55)
	await shot("g03_walking_in")
	await wait(0.45)
	await shot("g04_walking_through")
	Input.action_release("move_right")
	await wait(0.12)
	await shot("g05_stopped")
	await wait(0.35)
	await shot("g06_spring_back")
	await wait(1.4)
	await shot("g07_settled")
	# controlled comparison: wind frozen, same frame with/without the player in the grass
	var rs := RenderingServer
	p.set_physics_process(false)
	trail.set_physics_process(false)
	rs.global_shader_parameter_set(&"wind_time_scale", 0.0)
	for g in GrassTrail.GLOBALS:
		rs.global_shader_parameter_set(g, Vector4(0, 0, 100, 0))
	var feet := p.global_position
	rs.global_shader_parameter_set(&"player_position", feet + Vector3(50, 0, 50))
	await wait(0.3)
	await shot("c1_no_player")
	rs.global_shader_parameter_set(&"player_position", feet)
	await wait(0.3)
	await shot("c2_player_in_grass")
	# a footprint just left behind, at several ages: scatter then settle
	rs.global_shader_parameter_set(&"player_position", feet + Vector3(50, 0, 50))
	for age in [0.05, 0.2, 0.35, 0.6, 1.2]:
		rs.global_shader_parameter_set(&"grass_trail_0", Vector4(feet.x, feet.z, age, 1.0))
		await wait(0.2)
		await shot("c3_footprint_%03d" % int(age * 100))
	get_tree().quit(0)
