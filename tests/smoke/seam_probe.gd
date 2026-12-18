extends Node
## Captures the boundary between the authored clearing and the generated frontier.
## Run with a display and a disposable XDG_DATA_HOME:
##   godot --rendering-method gl_compatibility --resolution 1280x720 res://tests/smoke/seam_probe.tscn -- --out=DIR
var game: Game
var out := "/tmp"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	game.world_time.set_hour(11)
	var f := game.frontier
	var g := f.geo
	game.hud.root.hide()
	var spots := {"seam_mid": Vector2(0, 31), "seam_west": Vector2(-28, 33), "seam_east": Vector2(30, 33), "seam_corner": Vector2(-44, 40), "seam_south": Vector2(4, 46)}
	for label in spots:
		var pt: Vector2 = spots[label]
		var c := g.cell(Vector3(pt.x, 0, maxf(pt.y, 40.0)))
		for dx in [-1, 0, 1]:
			for dz in [0, 1]:
				if g.valid(c + Vector2i(dx, dz)): f.ensure(c + Vector2i(dx, dz))
		var y := 2.5 if pt.y < 38 else g.height(pt.x, pt.y)
		game.systems._teleport(Vector3(pt.x, y + 0.3, pt.y))
		await frames(20)
		game.game_camera.snap_to_target()
		await frames(4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/" + label + ".png")
		print("shot ", label)
	# Two high views over the pass, one on each side of the river.
	for pt in [Vector2(0, 40), Vector2(-52, 42)]:
		game.systems._teleport(Vector3(pt.x, g.height(pt.x, pt.y) + 0.3, pt.y))
		game.game_camera.pitch_deg = 58.0
		game.game_camera.set_zoom(2)
		await frames(24)
		game.game_camera.snap_to_target()
		await frames(4)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/seam_top_%d.png" % int(pt.x))
		print("shot top ", pt)
	game.queue_free()
	await frames(2)
	get_tree().quit()
