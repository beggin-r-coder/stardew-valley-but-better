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
	game.main_menu.world_name.text = "Juniper"
	game._on_new_game()
	var f := game.frontier
	var g := f.geo
	check(g.world_seed==47 and f.world_name=="Juniper","seed and name")
	check(not f.travel(Vector2i(0,3)),"undiscovered travel")
	var civ := game.systems.civ
	var survey := ""
	if not shots:
		civ.enter_village(true)
		await frames(3)
		check(civ.visited and civ.area=="village","Willowbrook")
		civ.wallet.add(300,"test")
		check(civ.guild.register(civ.wallet)=="","register")
		f.offer_survey(1)
		for contract in civ.guild.board():
			if contract.target=="frostpeak": survey = contract.id
		check(survey!="" and civ.guild.accept(survey)=="","accept survey")
		civ.leave_village(true)
		await frames(3)
		check(civ.area=="","return to clearing")
	for value in [47,1,9281]:
		var gen := Geography.new(value,512)
		var found := {}
		for y in 16:
			for x in range(-11,5): found[gen.biome(gen.center(Vector2i(x,y)))] = true
		check(found.size()==7,"missing biome")
		check(gen.biome(gen.center(Vector2i.ZERO))==0,"Greenwatch woodland")
		check(gen.biome(gen.center(Vector2i(0,3)))==2,"Rimehold snow")
		for y in range(102,174,4):
			for x in range(-56,57,8):
				check(gen.biome(Vector2(x,Geography.GATE+y))==2,"continuous Frostpeak interior")
		for width in [512,1024,2048]:
			var terrain := Geography.new(value,width)
			var posts := {}
			for x in range(5-width/32,5):
				for y in width/32:
					var tile := Vector2i(x,y)
					var mid := terrain.center(tile)
					check(terrain.cell(terrain.at(mid))==tile and terrain.valid(tile),"coordinates")
					if f.is_stop(tile):
						posts[terrain.biome(mid)] = true
						check(not terrain.basin(tile) and terrain.height(mid.x,mid.y)>0,"dry settlement")
					if f.is_shaft(tile) and y<8:
						check(Geography.connected(terrain.cavern(tile)),"cavern connectivity")
			check(posts.size()==7,"settlement distribution")
			var lake := Vector2i(-2,2)
			check(terrain.basin(lake) and terrain.at(terrain.center(lake)).y< -0.3,"lake")
			for z in range(54,38+width,96):
				check(terrain.height(terrain.river(z),z)>-0.22,"bridge")
		check(not Geography.new(value,512,PackedFloat32Array(),1).basin(Vector2i(-2,2)),"legacy terrain")
		var right := gen.generate(Vector2i.RIGHT)
		var left := gen.generate(Vector2i.ZERO)
		check(right==gen.generate(Vector2i.RIGHT),"order")
		check(right.cover.size()==right.points.size(),"one local climate per planting")
		for j in 33:
			check(left.mesh[Mesh.ARRAY_COLOR][j*33+32]==right.mesh[Mesh.ARRAY_COLOR][j*33],"continuous colour")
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
	if "--walk" in OS.get_cmdline_user_args():
		await walk_stress(f)
		game.queue_free()
		await preload("res://tests/audio_cleanup.gd").drain(get_tree())
		get_tree().quit(errors)
		return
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
				if not shots:
					var old := civ.merchants.stock_of(&"smithy",&"stone_pickaxe")
					var bought := civ.buy(&"garrick",&"smithy",&"stone_pickaxe",1)
					check(bought.ok and civ.market().stock_of(&"smithy",&"stone_pickaxe")==old-1,"purchase")
					check(civ.merchants.stock_of(&"smithy",&"stone_pickaxe")==old,"independent markets")
					check(civ.guild.is_ready(civ.guild.find(survey),game.player.inventory),"reach objective")
					check(not civ.claim_contract(survey).is_empty(),"claim")
				game.shop_panel.close()
			else: check(false,"outpost")
		if i==5 and not shots:
			check(not f.live.has(Vector2i.ZERO) and not cm.nodes.has(chest_id),"home unloaded")
			game.systems.sim.advance_hours(4.0)
			check(float(farm.plot_at(plot).get("prog",0))>0,"offscreen crop")
			check(ProductionService.get_state("probe")!=null and ProductionService.get_state("probe").output.used_slots()>0,"offscreen production")
	print("stops ",f.stops," border ",f.border.size())
	f.enter(Vector2i(0,4))
	await frames(6)
	check(game.systems.underground and f.cave.contains(game.player.position),"cave")
	if not shots:
		for deposit in f.cave.deposits:
			if deposit.data.id==&"crystal_deposit": deposit._on_completed(game.player)
		check(game.player.inventory.count_item(&"crystal")>0,"cave yield")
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
		if n is RewardCache:
			n.begin(game.player)
			n.complete(game.player)
			check(n.opened and not n.can_interact(game.player),"one-time cache")
		if n is ResourceNode: n.harvests_left = 0
	f.pin = Vector2i(0,4)
	var saved := game.build_save_data()
	check(SaveService.save(saved,"phase5_probe")==SaveService.Status.OK,"save")
	var result := SaveService.load_save("phase5_probe")
	check(result[0]==SaveService.Status.OK,"verified save")
	check(not result[1].frontier.packed.is_empty(),"region manifest")
	game.apply_save_data(result[1])
	await frames(6)
	if not shots:
		check(cm.records.has(chest_id) and cm.container_for(chest_id).count_item(&"wood")==3,"construction storage restore")
		check(float(farm.plot_at(plot).get("prog",0))>0,"crop restore")
		check(ProductionService.get_state("probe")!=null and ProductionService.get_state("probe").output.used_slots()>0,"production restore")
	check(f.world_name=="Juniper","world metadata")
	check(f.pin==Vector2i(0,4) and f.seen.has("-1,1"),"map")
	check(f.deltas.has("relic_-1,1"),"saved relic")
	for n in f.live[treasure].get_children():
		if n is RewardCache: check(n.opened,"relic reset")
	game._open_civ_panel(game.journal_panel,"Atlas")
	await frames(3)
	var atlas := game.journal_panel._body.get_child(0) as TrailMap
	check(atlas!=null,"atlas opens")
	if atlas:
		atlas.magnify(2)
		atlas.center_player()
		check(atlas.zoom==2 and atlas.pan.x>0,"atlas zoom and centering")
	await shot("atlas")
	game.journal_panel.close()
	check(f.travel(Vector2i.ZERO),"travel")
	await frames(4)
	check(g.cell(game.player.position)==Vector2i.ZERO,"landing")
	if shots:
		var lake := Vector2i(-2,2)
		f.ensure(lake)
		game.systems._teleport(g.at(g.center(lake)+Vector2(0,9))+Vector3.UP*0.2)
		await frames(18)
		check(not game.hud._prompt.visible or not game.hud._prompt_label.text.contains("Caverns"),"stale prompt")
		await shot("lake")
	if not shots:
		check(cm.nodes.has(chest_id),"physical chest restored")
		check(f.travel(Vector2i(0,3)),"post travel")
		await frames(5)
		check(f.markets.has("0,3") and float(f.markets["0,3"].smithy.stock.stone_pickaxe)<2,"persistent trade")
		for i in 3:
			f.enter(Vector2i(0,4))
			await frames(2)
			f.leave()
			await frames(2)
		var slot := "region_backup_probe"
		SaveService.delete_save(slot)
		check(SaveService.save(saved,slot)==SaveService.Status.OK,"backup baseline")
		var other := saved.duplicate(true)
		other.frontier.changes["wild_3,6_1"] = {"h":0}
		check(SaveService.save(other,slot)==SaveService.Status.OK,"backup second generation")
		var path := SaveService.path_for(slot)
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var damaged := FileAccess.open(path+".regions/"+str(meta.frontier.regions["0,0"]),FileAccess.WRITE)
		damaged.store_string("damaged")
		damaged.close()
		check(SaveService.load_save(slot)[0]==SaveService.Status.RECOVERED_FROM_BACKUP,"region backup recovery")
		SaveService.delete_save(slot)
		var start := Time.get_ticks_msec()
		var jumps := 256 if "--stress" in OS.get_cmdline_user_args() else 64
		var previous := Settings.quality
		var memory := []
		var samples := []
		for i in jumps:
			var before := Time.get_ticks_usec()
			if i%32==0:
				memory.append(OS.get_static_memory_usage())
				Settings.set_quality((i/32)%4)
			var c := Vector2i(-(i%10),i%15)
			f.ensure(c)
			game.systems._teleport(g.at(g.center(c))+Vector3.UP*0.2)
			await frames(2)
			check(f.live.size()<=(2*f.radius+1)**2 and f.jobs.size()<=2,"stress limit")
			samples.append(Time.get_ticks_usec()-before)
		Settings.set_quality(previous)
		samples.sort()
		print("Jump us median ",samples[jumps/2]," p95 ",samples[int(jumps*0.95)]," peak ",samples[-1]," memory ",memory)
		print("Stage us mean ",f.stage_us/float(f.stage_count)," peak ",f.peak_stage_us)
		print("integrations ",f.integrations," mean us ",float(f.sum_us)/f.integrations)
		print(jumps," jumps ms ",Time.get_ticks_msec()-start," peak integration us ",f.peak_us," static bytes ",OS.get_static_memory_usage())
	print("FRONTIER errors ",errors)
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit(errors)

# Ordinary input and physics with accelerated walking speed to cover a long route.
func walk_stress(f: Frontier) -> void:
	var player := game.player
	player.movement.walk_speed = 18
	Settings.set_quality(Settings.Quality.LOW)
	var last := f.geo.cell(player.position)
	var crossed := 0
	var forward := true
	var since := 0
	Input.action_press("move_down")
	var start := Time.get_ticks_msec()
	while crossed<200:
		await get_tree().physics_frame
		var c := f.geo.cell(player.position)
		since+=1
		if player.position.y< -2 or since>500 or player.is_dead():
			check(false,"road interrupted at "+str(player.position))
			break
		if c==last: continue
		check(f.distance(last,c)==1 and f.geo.valid(c),"continuous boundary")
		crossed+=1
		since = 0
		last = c
		if crossed%25==0: print("walk ",crossed," memory ",OS.get_static_memory_usage())
		if (forward and c.y>=13) or (not forward and c.y<=1):
			Input.action_release("move_down" if forward else "move_up")
			forward = not forward
			Input.action_press("move_down" if forward else "move_up")
	Input.action_release("move_down")
	Input.action_release("move_up")
	print("continuous crossings ",crossed," errors ",errors," elapsed ms ",Time.get_ticks_msec()-start)
