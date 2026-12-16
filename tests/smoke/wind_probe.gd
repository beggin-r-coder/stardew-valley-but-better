extends Node
## Run with disposable XDG_DATA_HOME. Add -- --shots for in-engine captures.
var game: Game
var shots := false

func _ready() -> void:
	shots = "--shots" in OS.get_cmdline_user_args()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func capture(label: String, point: Vector3) -> void:
	game.systems._teleport(point)
	await frames(4)
	game.game_camera.snap_to_target()
	await frames(2)
	if shots:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/wind_"+label+".png")
	print("view ",label)

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	game.world_time.set_hour(12)
	var f := game.frontier
	var g := f.geo
	if not shots:
		check_river()
		await exercise()
		print("Wind probe failures ",failures)
		await finish()
		return
	game.hud.root.hide()
	await frames(6)
	await capture("glade",game.player.position)
	for pt in [Vector2(0,67),Vector2(g.river(85)-4,85),Vector2(-64,127),Vector2(0,147)]:
		var c := g.cell(g.at(pt))
		for adj in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
			if g.valid(c+adj): f.ensure(c+adj)
		await capture(str(int(pt.y)),g.at(pt)+Vector3.UP*.15)
	game.hud.root.show()
	f.ensure(Vector2i.ZERO)
	game.systems._teleport(g.at(Vector2(0,60.3))+Vector3.UP*.12)
	await frames(5)
	Input.action_press("move_down")
	Input.action_press("sprint")
	await frames(14)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/wind_run.png")
	Input.action_release("move_down")
	Input.action_release("sprint")
	await finish()

func finish() -> void:
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit(failures)

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func exercise() -> void:
	var hero := game.player
	var f := game.frontier
	await frames(6)
	Input.action_press("move_down")
	await frames(23)
	Input.action_release("move_down")
	check(hero.windstep.chain==1,"first wisp accessible from spawn")
	# Separate the roll carry test from pick-ups by starting between wisps.
	f.ensure(Vector2i.DOWN)
	game.systems._teleport(f.geo.at(Vector2(0,68))+Vector3.UP*.12)
	await frames(6)
	Input.action_press("move_down")
	hero.request_dodge()
	await frames(14)
	check(hero.windstep.chain==0 and hero.windstep.remaining>0,"roll carry without pickup")
	Input.action_release("move_down")
	hero.stats.restore_stamina(100.)

	f.ensure(Vector2i.ZERO)
	f.ensure(Vector2i.DOWN)
	game.systems._teleport(f.geo.at(Vector2(0,58))+Vector3.UP*.12)
	await frames(6)
	Input.action_press("move_down")
	Input.action_press("sprint")
	hero.request_dodge()
	await frames(14)
	print("roll ",hero.position," ",hero.machine.current_name," chain ",hero.windstep.chain)
	check(hero.position.z>61.,"complete roll")
	check(hero.windstep.remaining>0 and not hero.stats.invulnerable,"carry without invulnerability")
	await frames(5)
	check(hero.windstep.chain==1 and hero.stats.stamina>80,"first wisp restores stamina once")
	check(hero.movement.horizontal_speed()>hero.movement.run_speed,"windstep speed")
	await frames(69)
	print("run ",hero.position," chain ",hero.windstep.chain)
	check(hero.windstep.chain==2,"second wisp extends chain")
	Input.action_release("sprint")
	Input.action_release("move_down")
	await frames(6)
	check(hero.movement.horizontal_speed()<.1,"stop while boosted")
	await frames(103)
	check(hero.windstep.chain==0 and hero.windstep.bonus()==0,"expire")
	hero.request_dodge()
	await frames(15)
	check(hero.windstep.remaining==0,"stationary roll does not launch")
	var fx := hero.get_node("GroundFX") as GroundFX
	var river := Vector2(f.geo.river(85.),85.)
	var wet := f.geo.at(river)
	f.ensure(f.geo.cell(wet))
	game.systems._teleport(wet+Vector3.UP*.1)
	await frames(5)
	check(fx.surface_at(wet)==&"water","frontier splashes")
	check(FishingZone.at(hero.get_world_3d(),wet)!=null,"water is fishable")
	check(fx.surface_at(f.geo.at(Vector2(0,65)))==&"path","road footsteps")

func check_river() -> void:
	var g := game.frontier.geo
	var crossed := false
	for y in 5:
		for x in [1,2]:
			var data := g.generate(Vector2i(x,y))
			var level := float(g.rules.sea_level)
			var area := 0
			for j in 32:
				for i in 32:
					var k := j*33+i
					var h: PackedFloat32Array = data.heights
					if minf(minf(h[k],h[k+1]),minf(h[k+33],h[k+34])) < level:
						area += 1
			if area==0: continue
			if x==2: crossed = true
			check(not data.water.is_empty() and data.water.mesh[Mesh.ARRAY_INDEX].size()==area*6,"all wet squares have water")
			for point in data.water.mesh[Mesh.ARRAY_VERTEX]:
				check(is_equal_approx(point.y,level),"uniform water level")
	check(crossed,"meander reaches adjacent cell")
