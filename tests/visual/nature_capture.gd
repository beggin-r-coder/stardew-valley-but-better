extends Node
## Visual check for trees, ground textures and environment particles:
## dust on the dirt path (walk vs run), splashes and ripples in the river
## shallows, and a wind gust shedding leaves from nearby trees.
##   xvfb-run -a godot --path . res://tests/visual/nature_capture.tscn -- --out=/tmp/nature

var game: Game
var out_dir := "user://nature_capture"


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


## Nearest spot (spiral search on a 0.5 m grid) where `pred` holds for the
## position and for `ahead` metres to its right (the direction we will walk).
func find(from: Vector3, pred: Callable, ahead := 2.5) -> Vector3:
	for r in range(0, 70):
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				var q := from + Vector3(x * 0.5, 0, z * 0.5)
				var ok := true
				var s := 0.0
				while s <= ahead:
					if not pred.call(q + Vector3(s, 0, 0)):
						ok = false
						break
					s += 0.5
				if ok:
					return q
	return Vector3.INF


## Waits for the next walk/run contact frame (footfall), then a beat for the effect to grow.
func after_footfall(p: Player, beat := 0.1) -> void:
	for i in 30:
		var r: Array = await p.anim.frame_changed
		if int(r[1]) in [0, 4]:
			break
	await wait(beat)


func list_emitters() -> String:
	var out := []
	for c in get_tree().current_scene.get_children():
		if c is CPUParticles3D:
			var m := c.material_override as ShaderMaterial
			var t: Texture2D = m.get_shader_parameter("tex") if m else null
			out.append("%s@%s" % [t.resource_path.get_file().get_basename() if t else "?", c.global_position.snappedf(0.01)])
	return ", ".join(out)


func count_emitters() -> int:
	var n := 0
	for c in get_tree().current_scene.get_children():
		if c is CPUParticles3D:
			n += 1
	return n


func teleport(p: Player, at: Vector3) -> void:
	p.global_position = at + Vector3(0, 1.2, 0)
	p.velocity = Vector3.ZERO
	game.game_camera.snap_to_target()
	await wait(0.8)


func _run() -> void:
	await wait(1.0)
	game._on_new_game()
	await wait(1.0)
	var p := game.player
	var fx := p.get_node("GroundFX") as GroundFX
	var wind := game.world.get_node("Wind") as WindSystem
	game.world_time.set_hour(10.0)
	game.game_camera.set_zoom(2)
	var spawn := p.global_position
	# --- dust on the dirt path
	var on_path := find(spawn, func(q: Vector3) -> bool: return fx.sample(q).r > 0.7, 3.0)
	print("  path at ", on_path)
	if on_path != Vector3.INF:
		await teleport(p, on_path)
		Input.action_press("move_right")
		await wait(0.5)
		await shot("n01_path_walk")
		Input.action_press("sprint")
		await wait(0.3)
		await after_footfall(p, 0.15)
		await shot("n02_path_run")
		print("  live emitters: ", count_emitters(), " surface ", fx.surface_at(p.global_position), " anim ", p.anim.current)
		await wait(0.2)
		await shot("n03_path_run_b")
		Input.action_release("sprint")
		Input.action_release("move_right")
	# --- river shallows
	var bridge_z := -2.0
	var wet := find(spawn + Vector3(0, 0, 14), func(q: Vector3) -> bool: return fx.sample(q).a > 0.9 and fx.sample(q + Vector3(-0.8, 0, 0)).a > 0.9 and fx.sample(q + Vector3(0.8, 0, 0)).a > 0.9 and fx.sample(q + Vector3(0, 0, 0.8)).a > 0.9 and absf(q.z - bridge_z) > 5.0, 0.0)
	if wet != Vector3.INF:
		print("  wet cells along z: ", range(0, 8).map(func(i: int) -> float: return snappedf(fx.sample(wet + Vector3(0, 0, i * 0.5)).a, 0.1)))
	print("  shallows at ", wet)
	if wet != Vector3.INF:
		await teleport(p, wet)
		print("  surface there: ", fx.surface_at(p.global_position), " y=", p.global_position.y)
		await wait(1.4)
		await shot("n04_water_idle")
		# render check of the step splash itself (footfall triggering is covered by the wading run below)
		fx._splash(p.global_position, true, 1.0)
		await wait(0.12)
		await shot("n04b_splash")
		await wait(0.15)
		await shot("n04c_splash_late")

		var steps := [0]
		var on_step := func(a: StringName, f: int) -> void:
			if f in [0, 4]:
				steps[0] += 1
		p.anim.frame_changed.connect(on_step)
		Input.action_press("move_up")
		await wait(0.3)
		await after_footfall(p)
		print("  footfalls while wading: ", steps[0], " anim ", p.anim.current, " y ", p.global_position.y)
		await shot("n05_water_wade")
		print("  wading: pos ", p.global_position, " vel ", p.velocity, " surface ", fx.surface_at(p.global_position), " emitters ", count_emitters())
		Input.action_press("sprint")
		await wait(0.3)
		await after_footfall(p, 0.12)
		await shot("n06_water_run")
		print("  water emitters: ", list_emitters(), " player ", p.global_position.snappedf(0.01))
		Input.action_release("sprint")
		Input.action_release("move_up")
	# --- a wind gust in the woods: leaves shed, crowns lean, streaks
	var woods := find(spawn + Vector3(-14, 0, 0), func(q: Vector3) -> bool: return fx.sample(q).g > 0.6, 0.0)
	print("  woods at ", woods)
	if woods != Vector3.INF:
		game.game_camera.set_zoom(1)
		await teleport(p, woods)
		await wait(1.0)
		await shot("n07_woods_calm")
		wind.trigger_gust()
		await wait(1.6)
		await shot("n08_woods_gust")
		var lf := game.world.get_node("LeafFall") as LeafFall
		print("  gust=%.2f trees=%d base_emitting=%s points=%d flurry=%s" % [WindSystem.gust, lf._trees.size(), lf._base.emitting, lf._base.emission_points.size(), lf._flurry.emitting])
		await wait(0.8)
		await shot("n09_woods_gust_b")
		print("  stats fps=%d draw_calls=%d" % [Performance.get_monitor(Performance.TIME_FPS),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit(0)
