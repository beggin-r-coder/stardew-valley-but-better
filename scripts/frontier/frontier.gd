class_name Frontier
extends Node3D
## Terrain chunks own their ephemeral actors. Only changed nodes survive eviction.
const NAMES := ["Greenwatch","Honeybell","Rimehold","Ember Rest","Reedhaven","Saltwind","Moonwell"]
const IDS := ["verdant_pass","golden_meadows","frostpeak","sunscar","mistfen","silvercoast","astral_grove"]
const NONE := Vector2i(9999,9999)
const SOUNDS := [
	preload("res://assets/audio/ambience/campfire_loop.wav"),
	preload("res://assets/audio/ambience/forest_loop.wav"),
	preload("res://assets/audio/ambience/river_loop.wav")
]
var courier: Villager
var game: Game
var geo: Geography
var live := {}
var jobs := {}
var deltas := {}
var seen := {}
var stops := {}
var pin := NONE
var last := NONE
var current := -1
var cave: MineArea
var shaft := NONE
var caves := {}
var mat := ShaderMaterial.new()
var border := PackedFloat32Array()
var peak_us := 0
var integrations := 0
var sum_us := 0
var radius := 2
var budget_us := 3500

class Work:
	var result: Dictionary
	var task: int
	func bake(g: Geography, c: Vector2i) -> void:
		result = g.generate(c)

func setup(owner_game: Game) -> void:
	game = owner_game
	Settings.changed.connect(quality)
	quality()
	game.systems.construction.indoor_check = func(p: Vector3) -> bool:
		return (cave != null and cave.contains(p)) or game.systems.civ.village.is_interior(p)
	game.systems.construction.frontier_reserved = reserved
	mat.shader = preload("res://assets/shaders/frontier.gdshader")
	for id in ["grass","dirt_path","riverbank"]:
		mat.set_shader_parameter(id,load("res://assets/textures/terrain/%s.png"%id))
	var shape := game.region.get_node("Terrain/TerrainCollision").shape as HeightMapShape3D
	if shape:
		border = shape.map_data.slice(-shape.map_width)
	var walls := game.region.get_node("WorldBounds")
	walls.get_child(3).disabled = true
	# Keep the river and cliff edges enclosed on either side of the pass.
	for side in [-1,1]:
		wall(walls,Vector3(side*26,2,36),Vector3(36,18,6))
	# Trim the old decorative southern hills from the backdrop.
	for child in game.region.get_node("Backdrop").get_children():
		if child is MultiMeshInstance3D and child.get_aabb().position.z >= 20:
			child.hide()
		if child is MeshInstance3D:
			var a: Array = child.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i in v.size():
				if v[i].z>38: v[i].y = -20
			a[Mesh.ARRAY_VERTEX] = v
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
			mesh.surface_set_material(0,child.mesh.surface_get_material(0))
			child.mesh = mesh
	var sign := PixelProp.new()
	sign.prop_id = "lantern_post"
	sign.emission = 1.2
	sign.position = Vector3(2,0.6,37)
	add_child(sign)
	restore({})

func wall(parent: Node, p: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = p
	parent.add_child(cs)

func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x,c.y]

func parse(s: String) -> Vector2i:
	var pair := s.split(",")
	return Vector2i(int(pair[0]),int(pair[1])) if pair.size()==2 else NONE

func capture(root: Node) -> void:
	for n in root.get_children():
		if n is ResourceNode or n is RewardCache:
			if (n is ResourceNode and n.harvests_left < n.data.max_harvests) or (n is RewardCache and n.opened):
				deltas[n.persistent_id] = n.get_save_state()
			else:
				deltas.erase(n.persistent_id)

func snapshot() -> Dictionary:
	for root in live.values(): capture(root)
	if cave: caves[key(shaft)] = cave.collect_state()
	return {"version":Geography.VERSION,"seed":geo.world_seed,"width":geo.width,"seen":seen.duplicate(),
		"stops":stops.duplicate(),"pin":key(pin),"changes":deltas.duplicate(true),"caves":caves.duplicate(true),"shaft":key(shaft)}

func drain() -> void:
	for w in jobs.values(): WorkerThreadPool.wait_for_task_completion(w.task)
	jobs.clear()

func _exit_tree() -> void:
	drain()

func restore(d: Dictionary) -> void:
	drain()
	if courier:
		courier.free()
		courier = null
	for root in live.values(): root.free()
	live.clear()
	if cave:
		cave.free()
		cave = null
	shaft = NONE
	var width := int(d.get("width",512))
	if width not in [512,1024,2048]: width = 512
	geo = Geography.new(int(d.get("seed",1729)),width,border)
	seen = d.get("seen",{}).duplicate()
	stops = d.get("stops",{}).duplicate()
	pin = parse(d.get("pin",""))
	deltas = d.get("changes",{}).duplicate(true)
	caves = d.get("caves",{}).duplicate(true)
	current = -1
	last = NONE
	var bounds := Rect2(144-width,-36,width,width+74)
	var sys := game.systems
	sys.surface_bounds = bounds
	sys.construction.bounds = bounds
	sys.farm.bounds = bounds
	sys.weather.set_climate(-1)
	game.hud._region.text = game.region.display_name
	if not sys.underground and sys.civ.area == "": game.game_camera.bounds = bounds
	var entry := parse(d.get("shaft",""))
	if geo.valid(entry) and game.player.position.y < -20:
		enter(entry,true)
	else:
		ensure(geo.cell(game.player.position))

func ensure(c: Vector2i) -> void:
	if geo.valid(c) and not live.has(c):
		if jobs.has(c):
			WorkerThreadPool.wait_for_task_completion(jobs[c].task)
			integrate(c,jobs[c].result)
			jobs.erase(c)
		else:
			integrate(c,geo.generate(c))

func _process(delta: float) -> void:
	if game.mode != Game.Mode.PLAYING or game.systems.underground or game.systems.civ.area != "": return
	var p := game.player.position
	var c := geo.cell(p)
	if c != last:
		last = c
		var b := geo.biome(geo.center(c)) if geo.valid(c) else -1
		if b != current:
			current = b
			game.systems.weather.set_climate(b)
			game.hud._region.text = Geography.BIOMES[b][0] if b>=0 else game.region.display_name
			if b>=0:
				game.hud.show_title(Geography.BIOMES[b][0],"Southreach • open the Atlas in your journal")
				GameEvents.entered(IDS[b])
				if not seen.has(IDS[b]):
					seen[IDS[b]] = true
					GameEvents.discovered(IDS[b])
					game.player.progression.add_once_xp(35,IDS[b],"exploration")
		if geo.valid(c):
			seen[key(c)] = geo.biome(geo.center(c))
			if is_stop(c): stops[key(c)] = seen[key(c)]
		for old in live.keys():
			if distance(old,c)>radius:
				capture(live[old])
				live[old].queue_free()
				live.erase(old)
	ensure(c)
	var start := Time.get_ticks_usec()
	for k in jobs.keys():
		var w: Work = jobs[k]
		if WorkerThreadPool.is_task_completed(w.task):
			WorkerThreadPool.wait_for_task_completion(w.task)
			jobs.erase(k)
			if distance(k,c)<=radius and not live.has(k): integrate(k,w.result)
			if Time.get_ticks_usec()-start >= budget_us: break
	for r in radius+1:
		if jobs.size()>=2: break
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if jobs.size()>=2: break
				var k := c+Vector2i(x,y)
				if not geo.valid(k) or live.has(k) or jobs.has(k): continue
				var w := Work.new()
				jobs[k] = w
				if OS.has_feature("web"):
					w.bake(geo,k)
					integrate(k,w.result)
					jobs.erase(k)
					return
				w.task = WorkerThreadPool.add_task(w.bake.bind(geo,k))
	update_caravan(delta)
	for v in get_tree().get_nodes_in_group("road_traders"):
		var open := game.world_time.hour>=6 and game.world_time.hour<21
		v.talk.available = open
		v.talk.busy_reason = "Trading hours 06–21"
		v.set_anim(&"idle" if open else &"sit")
		v.marker.visible = v.global_position.distance_to(p)<12
		v.marker.text = v.get_meta("post") if open else "Closed • 06–21"
		v.tick_visual(delta)

func distance(a: Vector2i,b: Vector2i) -> int:
	return maxi(absi(a.x-b.x),absi(a.y-b.y))

func is_stop(c: Vector2i) -> bool:
	return c.x%3==0 and c.y%3==0

func is_shaft(c: Vector2i) -> bool:
	return c.x%3==0 and c.y%3==1

func integrate(c: Vector2i,d: Dictionary) -> void:
	var start := Time.get_ticks_usec()
	var root := Node3D.new()
	add_child(root)
	live[c] = root
	var body := StaticBody3D.new()
	body.name = "Terrain"
	root.add_child(body)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,d.mesh)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	body.add_child(view)
	var collision := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = 33
	shape.map_depth = 33
	shape.map_data = d.heights
	collision.shape = shape
	collision.position = Vector3(geo.center(c).x,0,geo.center(c).y)
	body.add_child(collision)
	var p := geo.center(c)
	for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if geo.valid(c+dir): continue
		var loc := p+Vector2(dir)*16
		if c==Vector2i.ZERO and dir==Vector2i.UP:
			for side in [-1,1]: wall(body,Vector3(side*12,3,38),Vector3(8,30,1))
		else:
			wall(body,Vector3(loc.x,3,loc.y),Vector3(1,30,32) if dir.x else Vector3(32,30,1))
	if c==Vector2i(1,0): waterfall(root)
	if c.x==1 or p.x==Geography.EAST-geo.width+16:
		watercourse(root,p,c.x!=1)
	populate(root,c,d)
	var elapsed := Time.get_ticks_usec()-start
	peak_us = maxi(peak_us,elapsed)
	integrations += 1
	sum_us += elapsed


func populate(root: Node3D,c: Vector2i,d: Dictionary) -> void:
	var p := geo.center(c)
	var b: Array = Geography.BIOMES[d.biome]
	var trees := {}
	var flowers := {}
	var nodes: Array[Vector2] = []
	for i in d.points.size():
		var pt: Vector2 = d.points[i]
		if nodes.size()<4:
			var close := false
			for other in nodes:
				if other.distance_to(pt)<3: close = true
			if close: continue
			nodes.append(pt)
			var res := ResourceNode.new()
			var id: String = b[4] if nodes.size()<3 else ["branch_pile","fiber_grass","stone_node","herb_plant"][(i+d.roll)%4]
			res.data = load("res://data/world/resource_nodes/%s.tres"%id)
			res.persistent_id = "wild_%s_%d"%[key(c),nodes.size()]
			res.position = geo.at(pt)
			root.add_child(res)
			if deltas.has(res.persistent_id): res.apply_save_state(deltas[res.persistent_id])
			continue
		var canopy: bool = i < b[7]+4
		var dict := trees if canopy else flowers
		var id: String = b[2] if canopy else (b[3] if i%4==0 or d.biome==3 else "grass_lush")
		if not dict.has(id): dict[id] = []
		dict[id].append([geo.at(pt),0.72+0.12*(i%5)])
	PropBatch.commit(root,trees,flowers,d.biome)
	if is_stop(c):
		preload("res://scripts/frontier/wayhouse.gd").new().build(root,geo.at(p+Vector2(4.6,-4)),d.biome)
		ambience(root,"campfire",geo.at(p+Vector2(-3,2)))
		for prop in [["tent",-5,-4],["crate",6,-2],["barrel",-4,-2],["lantern_post",2,2],["campfire",-3,2],["signpost",-2,0]]:
			place(root,prop[0],p+Vector2(prop[1],prop[2]))
		var trader := Villager.new()
		trader.setup(CivData.npcs[b[6]])
		trader.position = geo.at(p+Vector2(3,-1))
		root.add_child(trader)
		trader.add_to_group("road_traders")
		trader.set_shown(true)
		trader.face_now(Vector3.BACK)
		trader.marker.font_size = 19
		trader.set_meta("post",NAMES[d.biome]+" • Trade")
		trader.set_marker(trader.get_meta("post"))
		trader.talk.display_name = NAMES[d.biome]+" broker"
		trader.talk.talk_requested.connect(func(v: Villager) -> void:
			open_shop(v,NAMES[d.biome]+" Trading Post"))
		return
	if d.biome in [0,4,6] and c.x%2==0 and c.y%2==0:
		ambience(root,"forest",geo.at(p))
	if is_shaft(c):
		var door := MineExit.new()
		door.surface = true
		door.position = geo.at(p+Vector2(-4,0))
		root.add_child(door)
		door.display_name = NAMES[d.biome]+" Caverns"
		door.used.connect(func(_ex: MineExit) -> void: enter.call_deferred(c))
		for offset in [-5,-3]: place(root,"ruin_pillar",p+Vector2(offset,-1))
		place(root,"crystal_deposit",p+Vector2(-4,-1))
	if d.roll<3 or c==Vector2i(-1,1):
		place(root,["forest_shrine","tent","ruin_pillar_broken"][d.roll%3],p+Vector2(5,-5))
		var cache := RewardCache.new()
		cache.persistent_id = "relic_"+key(c)
		cache.title = NAMES[d.biome]+" Reliquary"
		cache.position = geo.at(p+Vector2(5,-3))
		cache.loot = LootTable.new()
		var e := LootEntry.new()
		e.item = Registry.get_item(&"healing_potion" if d.roll%2 else &"iron_ore")
		e.min_quantity = 2
		e.max_quantity = 4
		e.guaranteed = true
		cache.loot.entries.append(e)
		root.add_child(cache)
		if deltas.has(cache.persistent_id): cache.apply_save_state(deltas[cache.persistent_id])
	if d.roll%2==0 or is_shaft(c):
		var zone := EncounterZone.new()
		zone.set_meta("frontier",true)
		zone.enemy = load("res://data/enemies/%s.tres"%b[5])
		zone.zone_id = "wild_"+key(c)
		zone.position = geo.at(p+Vector2(7,6))
		zone.difficulty = 1+minf(1.5,p.length()/340)
		root.add_child(zone)

func place(root: Node,id: String,p: Vector2) -> void:
	var prop := PixelProp.new()
	prop.prop_id = id
	prop.emission = 1.5 if id in ["crystal_deposit","lantern_post","campfire"] else 0.0
	prop.position = geo.at(p)
	root.add_child(prop)

func enter(c: Vector2i,loading := false) -> void:
	if cave: return
	shaft = c
	var b := geo.biome(geo.center(c))
	cave = MineArea.new()
	cave.origin = Vector3(-180,-30,-180)
	cave.prefix = "cavern_"+key(c)
	cave.foe = Geography.BIOMES[b][5]
	# Carve extra passages, never close a required route.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([geo.world_seed,c])
	for z in range(2,cave.layout.size()-1):
		var row: String = cave.layout[z]
		for x in range(1,row.length()-1):
			if row[x]=="#" and rng.randf()<0.32: row[x]="."
		cave.layout[z] = row.replace("c","I" if b==2 else "C")
	add_child(cave)
	cave.apply_state(caves.get(key(c),{}))
	cave.exit_interact.used.connect(func(_ex: MineExit) -> void: leave.call_deferred())
	game.systems.set_underground(true)
	game.game_camera.bounds = cave.bounds
	game.hud._region.text = NAMES[b]+" Caverns"
	if not loading: game.systems._teleport(cave.spawn_point)
	cave.spawn_enemies(game.world)
	game.hud.show_title(NAMES[b]+" Caverns","Return to the ladder to leave")

func leave() -> void:
	if not cave: return
	caves[key(shaft)] = cave.collect_state()
	cave.clear_enemies()
	cave.queue_free()
	cave = null
	game.systems.set_underground(false)
	current = -1
	ensure(shaft)
	game.systems._teleport(geo.at(geo.center(shaft)+Vector2(-4,1.7))+Vector3.UP*0.3)
	shaft = NONE
	last = NONE

func travel(c: Vector2i) -> bool:
	if game.player.threat_nearby(9.0) or game.systems.underground or game.systems.civ.area!="" or game.player.is_busy() or game.player.is_dead(): return false
	var dest := game.region.get_spawn_transform().origin
	if c!=NONE:
		if not stops.has(key(c)) or not geo.valid(c): return false
		ensure(c)
		dest = geo.at(geo.center(c))+Vector3.UP*0.3
	game.systems._teleport(dest)
	last = NONE
	return true


func watercourse(root: Node,p: Vector2,coast: bool) -> void:
	ambience(root,"river",Vector3(p.x-10 if coast else geo.river(p.y),0,p.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zone := FishingZone.new()
	zone.def = preload("res://data/fishing_zones/river.tres")
	zone.surface_y = -0.22
	root.add_child(zone)
	var span := 16 if coast else 10
	for j in 33:
		var z := p.y-16+j
		var x := p.x-16 if coast else geo.river(z)-5
		for i in span+1:
			var depth := clampf((-0.22-geo.height(x+i,z))*1.9,0,1)
			st.set_color(Color(0,depth,0))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(z,i))
			st.add_vertex(Vector3(x+i,-0.22,z))
			if i<span and j<32:
				var k: int = j*(span+1)+i
				for offset in [0,1,span+1,1,span+2,span+1]: st.add_index(k+offset)
		if j%2==1 and geo.height(x+span*0.5,z)<-0.22:
			zone.add_box(Vector3(x+span*0.5,-0.68,z),Vector3(span-1,1.1,2.1))
	var water := MeshInstance3D.new()
	water.mesh = st.commit()
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://assets/shaders/water.gdshader")
	water.material_override = shader
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)


func reserved(p: Vector3) -> bool:
	if p.z<Geography.GATE: return p.z>33 and absf(p.x)<8
	var c := geo.cell(p)
	var pt := Vector2(p.x,p.z)
	if geo.lane(p.x)<2 or geo.lane(p.z-54)<2 or absf(p.x-geo.river(p.z))<5: return true
	return pt.distance_to(geo.center(c))<8 and (is_stop(c) or is_shaft(c))

func ambience(parent: Node, sound: String, p: Vector3) -> void:
	var emitter := AmbientEmitter.new()
	emitter.stream_path = SOUNDS[["campfire","forest","river"].find(sound)].resource_path
	emitter.position = p
	emitter.max_distance = 38.0
	emitter.volume_db = -8
	parent.add_child(emitter)

func quality() -> void:
	radius = 1 if Settings.quality==Settings.Quality.LOW else 2
	budget_us = 2000 if radius==1 else 3500
	last = NONE

# One supply run per day. Its position is a function of saved world time,
# so unloaded routes need neither per-tick updates nor a second save clock.
static func route(hour: float) -> Dictionary:
	var outward := hour<15
	var start := 7.0 if outward else 15.0
	var a := 54.0 if outward else 150.0
	var b := 150.0 if outward else 54.0
	var t := clampf((hour-start)/4.0,0,1)
	return {"origin":a,"destination":b,"depart":start,"duration":4.0,
		"z":lerpf(a,b,t),"moving":t>0 and t<1,"arrived":t>=1}

func update_caravan(delta: float) -> void:
	var trip := route(game.world_time.hour)
	var at := geo.at(Vector2(-1.1,trip.z))
	if at.distance_to(game.player.position)>28 or not live.has(geo.cell(at)):
		if courier:
			courier.queue_free()
			courier = null
		return
	if not courier:
		courier = Villager.new()
		courier.setup(CivData.npcs[&"mira"])
		add_child(courier)
		courier.set_shown(true)
		courier.set_solid(false)
		courier.marker.font_size = 17
		courier.set_marker("Supply caravan")
		courier.talk.display_name = "Guild provisioner"
		courier.talk.talk_requested.connect(func(v: Villager) -> void: open_shop(v,"Southreach Caravan"))
		place(courier,"crate",Vector2.ZERO)
		courier.get_child(-1).position = Vector3(-0.5,0.2,-0.25)
	courier.position = at
	courier.face_now(Vector3.BACK if trip.destination>trip.origin else Vector3.FORWARD)
	courier.set_anim(&"walk" if trip.moving else &"idle",0.6)
	courier.tick_visual(delta)

func open_shop(v: Villager,title: String) -> void:
	game._open_civ_panel(game.shop_panel,[v.def.id,"buy"])
	game.shop_panel._title.text = title

func waterfall(root: Node3D) -> void:
	var p := Vector3(geo.river(49),-0.25,49)
	var stone := StaticBody3D.new()
	root.add_child(stone)
	for i in range(-3,4):
		var h := 3.0+absf(i)*0.4
		var at := p+Vector3(i,h/2,-0.6)
		var size := Vector3(1.1,h,2.0)
		var cliff := MeshInstance3D.new()
		cliff.mesh = BuildMaterials.box(size)
		cliff.material_override = BuildMaterials.material("cave_rock")
		cliff.position = at
		root.add_child(cliff)
		wall(stone,at,size)
	var curtain := MeshInstance3D.new()
	var face := QuadMesh.new()
	face.size = Vector2(3.2,3.35)
	curtain.mesh = face
	curtain.position = p+Vector3(0,1.65,0.55)
	var flow := ShaderMaterial.new()
	flow.shader = preload("res://assets/shaders/cascade.gdshader")
	curtain.material_override = flow
	root.add_child(curtain)
	var spray := CPUParticles3D.new()
	spray.position = p+Vector3(0,0.2,0.85)
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(1.55,0.1,0.2)
	spray.mesh = Effects.quad(0.12)
	spray.material_override = Effects.material("dust",0.65)
	spray.direction = Vector3.UP
	spray.initial_velocity_min = 1.8
	spray.initial_velocity_max = 3.1
	spray.amount = maxi(1,int(48*Settings.particle_quality))
	spray.lifetime = 0.6
	root.add_child(spray)
