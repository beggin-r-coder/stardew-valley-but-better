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
		get_viewport().get_texture().get_image().save_png("/tmp/grove_"+label+".png")
	print("view ",label)

var failures := 0

func check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	push_error(label)

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	game.world_time.set_hour(11.)
	var bench := "--bench" in OS.get_cmdline_user_args()
	if not bench: game.hud.root.hide()
	await frames(6)
	var f := game.frontier
	var trail := f.petals
	var home := game.player.position
	if bench:
		await capture("start",home)
		var start := Time.get_ticks_msec()
		await frames(12)
		print("ms/frame ",(Time.get_ticks_msec()-start)/12., " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		game.world_time.set_hour(8.85)
		game.hud._title_box.hide()
		game.hud._notes.hide()
		await capture("meadow",home)
		game.queue_free()
		await preload("res://tests/audio_cleanup.gd").drain(get_tree())
		get_tree().quit()
		return
	if shots:
		if not "--town" in OS.get_cmdline_user_args():
			await capture("home",home)
			f.ensure(Vector2i.ZERO)
			await capture("gate",f.geo.at(Vector2(0,65))+Vector3.UP*.15)
			f.ensure(Vector2i(-2,2))
			await capture("pond",f.geo.at(Vector2(-64,127))+Vector3.UP*.15)
			f.ensure(Vector2i(0,3))
			await capture("snow",f.geo.at(Vector2(0,147))+Vector3.UP*.15)
		game.systems.civ.enter_village(true)
		game.game_camera.set_zoom(0)
		await frames(6)
		await capture("town",game.systems.civ.village.origin+Vector3(17,.2,16))
		game.systems.civ.leave_village(true)
		game.game_camera.set_zoom(1)
		await frames(4)
		for i in 3: trail.collect(i,game.player.position)
		game.world_time.set_hour(16.5)
		await capture("mallow",game.region.content.ground(-2.8,6.7)+Vector3.UP*.12)
	else:
		var bugs := game.world.get_node("Butterflies") as Butterflies
		check(not bugs._bugs.is_empty(),"daytime butterflies")
		if not bugs._bugs.is_empty():
			for step in 120: bugs._process(.1)
			var perch: Vector3 = bugs._bugs[0].pos
			check(perch.distance_to(home+Vector3(.45,1.24,.12))<.2,"butterfly approaches idle hero")
			bugs.set_night(1.)
			check(bugs._bugs.is_empty() and bugs._still==0.,"visitor rests at night")
			bugs.set_night(0.)
		for event in [&"petals",&"dew",&"footstep"]:
			check(Sound._stream_for(event)!=null,"meadow sound "+str(event))
		for id in PixelProps.manifest():
			if not id.begins_with("tree_"): continue
			var mesh := PropBatch.Grove.mesh_for(id)
			var box := mesh.get_aabb()
			check(box.size.z>.45 and box.position.y<=0 and box.end.y>2,"volumetric "+id)
			check(PropBatch.Grove.mesh_for(id)==mesh,"cached "+id)
		for i in 3:
			var pos: Vector2 = trail.SITES[i]+Vector2(0,1.46)
			var floor_point := game.region.content.ground(pos.x,pos.y) if i==0 else f.geo.at(pos)
			if i>0: f.ensure(f.geo.cell(floor_point))
			game.systems._teleport(floor_point+Vector3.UP*.15)
			await frames(6)
			if i==1: game.player.request_dodge()
			await frames(51)
			check(trail.count()==i+1,"collect %d at %s"%[i,game.player.position])
			var xp := game.player.progression.xp
			trail.collect(i,game.player.position)
			check(game.player.progression.xp==xp,"no duplicate reward")
		check(trail.awake and game.player.windstep.pickup_radius>1.15,"companion unlock")
		check(game.save_game()=="Game saved","save")
		f.seen.clear()
		trail.refresh()
		check(not trail.awake,"fresh world")
		check(game.load_game()=="Welcome back" and trail.awake,"restore")
		await frames(4)
	print("Grove failures ",failures)
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit(failures)
