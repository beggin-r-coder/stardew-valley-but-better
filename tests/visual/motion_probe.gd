extends Node
## Measures how smooth the player looks on screen while walking and running.
## Every rendered frame it records where the (interpolated) player is drawn on
## screen. With a steady speed and a converged camera that point should barely
## move; frame-to-frame wobble is judder (camera and body out of step).
##   xvfb-run -a godot --path . res://tests/visual/motion_probe.tscn
## Prints: mean / p95 / max per-frame screen movement (px) per phase, and the
## camera's per-frame step sizes.

var game: Game
var _rec := false
var _pts: Array[Vector2] = []
var _cam_steps: Array[float] = []
var _last_cam := Vector3.INF


func _ready() -> void:
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred()


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _process(_d: float) -> void:
	if not _rec:
		return
	var cam := get_viewport().get_camera_3d()
	var p := game.player.get_global_transform_interpolated().origin
	_pts.append(cam.unproject_position(p))
	var c := game.game_camera.global_position
	if _last_cam != Vector3.INF:
		_cam_steps.append((c - _last_cam).length() / (game.game_camera._size / get_viewport().get_visible_rect().size.y))
	_last_cam = c


func _phase(label: String, actions: Array, settle: float, measure: float) -> void:
	for a in actions:
		Input.action_press(a)
	await wait(settle)
	_pts.clear()
	_cam_steps.clear()
	_last_cam = Vector3.INF
	_rec = true
	await wait(measure)
	_rec = false
	for a in actions:
		Input.action_release(a)
	var d: Array[float] = []
	for i in range(1, _pts.size()):
		d.append((_pts[i] - _pts[i - 1]).length())
	d.sort()
	var mean := 0.0
	for x in d:
		mean += x
	mean /= maxf(d.size(), 1)
	var cs := _cam_steps.duplicate()
	cs.sort()
	print("  %-6s frames=%d  player-on-screen wobble px: mean=%.2f p95=%.2f max=%.2f   camera step px: median=%.1f max=%.1f" % [
		label, _pts.size(), mean, d[int(d.size() * 0.95)] if d.size() > 0 else 0.0, d.back() if d.size() > 0 else 0.0,
		cs[cs.size() / 2] if cs.size() > 0 else 0.0, cs.back() if cs.size() > 0 else 0.0])


func _run() -> void:
	await wait(1.0)
	game._on_new_game()
	# Low keeps llvmpipe frame times sane; applied without saving so user settings survive
	var before := Settings.quality
	Settings._apply_preset_values(Settings.Quality.LOW)
	Settings.apply()
	await wait(1.5)
	print("== motion probe (fps %d, physics %d Hz, interpolation %s)" % [Engine.get_frames_per_second(),
		Engine.physics_ticks_per_second, get_tree().physics_interpolation])
	await _phase("walk", ["move_right"], 1.2, 2.0)
	await wait(0.6)
	await _phase("run", ["move_left", "sprint"], 1.2, 2.0)
	await wait(0.6)
	await _phase("diag", ["move_up", "move_right"], 1.2, 1.5)
	Settings._apply_preset_values(before)
	Settings.apply()
	print("== motion probe done")
	get_tree().quit()
