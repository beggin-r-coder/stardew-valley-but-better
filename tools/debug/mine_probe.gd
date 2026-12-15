extends Node
## Screenshots the Old Mine (lighting check) and prints its draw calls.
## Run: xvfb-run -a godot --path . res://tools/debug/mine_probe.tscn -- --out=/tmp/mine

var game: Game


func _ready() -> void:
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred()


func _run() -> void:
	var out := "user://mine_probe"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(2.0).timeout
	game._on_new_game()
	await get_tree().create_timer(1.5).timeout
	game.systems.enter_mine(true)
	game.systems.mine.clear_enemies()
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("mine.png"))
	print("mine draw calls: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
