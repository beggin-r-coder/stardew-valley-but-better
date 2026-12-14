extends Node
## Visual check for the low perspective camera: views at every zoom level and at
## the four edges of the walkable map, where the backdrop ring must fill the
## distance (no void, no world edge), plus an evening view.
##   xvfb-run -a godot --path . res://tests/visual/view_capture.tscn -- --out=/tmp/views
## Optional tuning overrides: --pitch=26 --fov=30 --lead=1.0

var game: Game
var out_dir := "user://view_capture"
var overrides := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--") and "=" in a:
			var kv := a.trim_prefix("--").split("=")
			overrides[kv[0]] = float(kv[1])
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
	var cam := get_viewport().get_camera_3d()
	print("  shot %s cam=%s draws=%d" % [name, cam.global_position.snappedf(0.1),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func go(at: Vector2) -> void:
	var p := game.player
	var y := 8.0
	var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(at.x, 30, at.y), Vector3(at.x, -10, at.y)))
	if hit:
		y = hit.position.y
	p.global_position = Vector3(at.x, y + 0.3, at.y)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	game.game_camera.snap_to_target()
	await wait(0.7)


func _run() -> void:
	await wait(1.0)
	game._on_new_game()
	await wait(1.0)
	var gc := game.game_camera
	if overrides.has("pitch"):
		gc.pitch_deg = overrides.pitch
	if overrides.has("fov"):
		gc.fov_deg = overrides.fov
		gc.cam.fov = overrides.fov
	if overrides.has("lead"):
		gc.frame_lead = overrides.lead
	game.world_time.set_hour(10.0)
	var spawn := game.player.global_position
	for z in 3:
		gc.set_zoom(z)
		await go(Vector2(spawn.x, spawn.z))
		await wait(0.6)
		await shot("v0%d_spawn_zoom%d" % [z, z])
	gc.set_zoom(0)  # widest: the most land (and the most backdrop) in view
	var b: Rect2 = gc.bounds
	var spots := {
		"north": Vector2(b.get_center().x, b.position.y + 1.0),
		"west": Vector2(b.position.x + 1.0, -4.0),
		"east": Vector2(b.end.x - 1.0, -8.0),
		"south": Vector2(4.0, b.end.y - 1.0),
		"northeast": Vector2(b.end.x - 2.0, b.position.y + 2.0),
	}
	var i := 3
	for k in spots:
		await go(spots[k])
		await wait(0.5)
		await shot("v%02d_edge_%s" % [i, k])
		i += 1
	gc.set_zoom(1)
	await go(Vector2(spawn.x, spawn.z))
	game.world_time.set_hour(18.6)
	await wait(1.0)
	await shot("v%02d_evening" % i)
	get_tree().quit()
