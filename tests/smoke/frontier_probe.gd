extends Node
## Run with an isolated XDG_DATA_HOME. Pass -- --shots to capture gameplay.
var game: Game
var errors := 0
var shots := false

func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)

func _ready() -> void:
	shots = "--shots" in OS.get_cmdline_user_args()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func shot(id: String) -> void:
	if not shots: return
	await frames(3)
	print(id, " player ",game.player.position," camera ",game.game_camera.position," bounds ",game.game_camera.bounds)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/"+id+".png")

func run() -> void:
	await frames(6)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	var f := game.frontier
	var g := f.geo
	check(g.world_seed==47,"seed")
	for value in [47,1,9281]:
		var gen := Geography.new(value,512)
		var found := {}
		for y in 16:
			for x in range(-11,5): found[gen.biome(gen.center(Vector2i(x,y)))] = true
		check(found.size()==7,"missing biome")
		var right := gen.generate(Vector2i.RIGHT)
		var left := gen.generate(Vector2i.ZERO)
		check(right==gen.generate(Vector2i.RIGHT),"order")
		for j in 33:
			check(left.mesh[Mesh.ARRAY_VERTEX][j*33+32]==right.mesh[Mesh.ARRAY_VERTEX][j*33],"edge")
	await frames(5 if shots else 12)
	await shot("home")
	if not shots:
		game.systems._teleport(game.region.content.ground(0,30)+Vector3.UP*0.2)
		Input.action_press("move_down")
		Input.action_press("sprint")
		for i in 430:
			await get_tree().physics_frame
			if game.player.position.z>51: break
		Input.action_release("sprint")
		Input.action_release("move_down")
		print("pass walk ",game.player.position)
		check(game.player.position.z>51 and game.player.position.y>-2,"south walk")
	var plot := Vector2i.ZERO
	var chest_id := ""
	var farm := game.systems.farm
	var cm := game.systems.construction
	for i in range(0,6):
		var c := Vector2i(0,i)
		f.ensure(c)
		game.systems._teleport(g.at(g.center(c))+Vector3.UP*0.1)
		await frames(3 if shots else 10)
		check(game.player.position.y>g.height(0,g.center(c).y)-0.5,"floor")
		check(f.live.size()<=25,"limit")
		if i==0 and not shots:
			var inv := game.player.inventory
			inv.add_item(Registry.get_item(&"turnip_seeds"),1)
			inv.add_item(Registry.get_item(&"wood"),10)
			cm.free_build = true
			for x in range(-12,13):
				var site := g.at(Vector2(x+0.5,64.5))
				if plot==Vector2i.ZERO and farm.till(site)=="":
					plot = FarmManager.cell_of(site)
					check(farm.plant(plot,Registry.get_item(&"turnip_seeds"),inv)=="","plant")
					farm.water(plot)
				elif chest_id=="":
					var chest := cm.place(Registry.get_buildable(&"small_chest"),site,0,inv)
					if chest.ok:
						chest_id = chest.id
						cm.container_for(chest_id).add_item(Registry.get_item(&"wood"),3)
				if chest_id!="" and plot!=Vector2i.ZERO: break
			cm.free_build = false
			check(chest_id!="" and plot!=Vector2i.ZERO,"farm and chest sites")
			var saw := ProductionService.ensure("probe", &"sawmill")
			check(saw.enqueue(Registry.get_recipe(&"saw_planks"),inv)=="","queue")
		if shots and i==3:
			await frames(14)
		if i==3:
			await shot("post")
			var broker := f.live[c].get_node("NPC_garrick") as Villager
			if broker:
				broker.talk.complete(game.player)
				check(game.shop_panel.visible and game.shop_panel.merchant==&"smithy","broker")
				game.shop_panel.close()
			else: check(false,"outpost")
		if i==5 and not shots:
			check(not f.live.has(Vector2i.ZERO),"home unloaded")
			game.systems.sim.advance_hours(4.0)
			check(float(farm.plot_at(plot).get("prog",0))>0,"offscreen crop")
			check(ProductionService.get_state("probe")!=null and ProductionService.get_state("probe").output.used_slots()>0,"offscreen production")
	print("stops ",f.stops," border ",f.border.size())
	f.enter(Vector2i(0,4))
	await frames(6)
	check(game.systems.underground and f.cave.contains(game.player.position),"cave")
	await shot("cavern")
	if shots:
		game.systems._teleport(f.cave.origin+Vector3(11,0.2,7))
		await shot("cavern2")
	var data: Dictionary = JSON.parse_string(JSON.stringify(game.build_save_data()))
	game.apply_save_data(data)
	await frames(6)
	check(f.cave!=null and f.shaft==Vector2i(0,4),"cave restore")
	f.leave()
	await frames(5)
	check(not game.systems.underground and g.cell(game.player.position)==Vector2i(0,4),"exit")
	var treasure := Vector2i(-1,1)
	f.ensure(treasure)
	game.systems._teleport(g.at(g.center(treasure))+Vector3.UP*0.2)
	await frames(3)
	for n in f.live[treasure].get_children():
		if n is RewardCache: n.opened = true
		if n is ResourceNode: n.harvests_left = 0
	f.pin = Vector2i(0,4)
	var saved := game.build_save_data()
	check(SaveService.save(saved,"phase5_probe")==SaveService.Status.OK,"save")
	var result := SaveService.load_save("phase5_probe")
	game.apply_save_data(result[1])
	await frames(6)
	if not shots:
		check(cm.records.has(chest_id) and cm.container_for(chest_id).count_item(&"wood")==3,"construction storage restore")
		check(float(farm.plot_at(plot).get("prog",0))>0,"crop restore")
		check(ProductionService.get_state("probe")!=null and ProductionService.get_state("probe").output.used_slots()>0,"production restore")
	check(f.pin==Vector2i(0,4) and f.seen.has("-1,1"),"map")
	check(f.deltas.has("relic_-1,1"),"saved relic")
	for n in f.live[treasure].get_children():
		if n is RewardCache: check(n.opened,"relic reset")
	game._open_civ_panel(game.journal_panel,"Atlas")
	await frames(3)
	await shot("atlas")
	game.journal_panel.close()
	check(f.travel(Vector2i.ZERO),"travel")
	await frames(4)
	check(g.cell(game.player.position)==Vector2i.ZERO,"landing")
	if not shots:
		var start := Time.get_ticks_msec()
		for i in 64:
			var c := Vector2i(-(i%10),i%15)
			f.ensure(c)
			game.systems._teleport(g.at(g.center(c))+Vector3.UP*0.2)
			await frames(2)
			check(f.live.size()<=25,"stress limit")
		print("integrations ",f.integrations," mean us ",float(f.sum_us)/f.integrations)
		print("64 jumps ms ",Time.get_ticks_msec()-start," peak integration us ",f.peak_us," static bytes ",OS.get_static_memory_usage())
	print("FRONTIER errors ",errors)
	game.queue_free()
	await frames(3)
	get_tree().quit(errors)
