class_name Frontier
extends Node3D
const Sanctuary := preload("res://scripts/world/sanctuary.gd")
## Terrain chunks own their ephemeral actors. Only changed nodes survive eviction.
static var IDS := Geography.BIOMES.map(func(b: Resource) -> String: return b.id)
static var NAMES := Geography.BIOMES.map(func(b: Resource) -> String: return b.post)
const NONE := Vector2i(9999,9999)
const SOUNDS := [
	preload("res://assets/audio/ambience/campfire_loop.wav"),
	preload("res://assets/audio/ambience/forest_loop.wav"),
	preload("res://assets/audio/ambience/river_loop.wav")
]
var world_id := ""
var created := 0
var world_name := "Southreach"
var level := 1
var markets := {}
var packed := {}
var trading_at := ""
var trading_id: StringName
var views_dirty := true
var cover_dirty := true
var exclusion := {}

var courier: Villager
var travellers := Travellers.new()
var game: Game
var geo: Geography
var live := {}
var jobs := {}
var pending := {}
var peak_stage_us := 0
var stage_count := 0
var stage_us := 0
var deltas := {}
var seen := {}
var stops := {}
var pin := NONE
var last := NONE
var current := -1
var cave: MineArea
var shaft := NONE
## True while the player is inside a sealed vault's arena (see enter_vault).
var vault := false
var boss_bar: BossBar
var caves := {}
var mat := ShaderMaterial.new()
var border := PackedFloat32Array()
var rim := PackedFloat32Array()
var peak_us := 0
var integrations := 0
var sum_us := 0
var petals := preload("res://scripts/frontier/petal_trail.gd").new()
var horizon := MeshInstance3D.new()
var skyline := ShaderMaterial.new()
var water_material := ShaderMaterial.new()
var coarse := Geography.coarse()
var switching := false
var radius := 2
var budget_us := 3500
## Streaming profile: stage name -> [count, total us, peak us]. Read by
## tests/smoke/stream_probe.gd; cheap enough to stay on.
var prof := {}
## Main-thread time Frontier._process spent last frame.
var frame_us := 0

class Work:
	var result: Dictionary
	var task: int
	var us := 0
	func bake(g: Geography, c: Vector2i) -> void:
		var t := Time.get_ticks_usec()
		result = g.generate(c)
		us = Time.get_ticks_usec()-t

const STAGES := ["stage_extra","populate","furnish","commit"]

## Mean main-thread cost of a streaming stage so far (0 before the first).
func expected_us(phase: int) -> int:
	var e: Array = prof.get(STAGES[clampi(phase,0,3)],[0,0,0])
	return e[1]/maxi(1,e[0])

func _prof(stage: String, start: int) -> void:
	var us := Time.get_ticks_usec()-start
	var e: Array = prof.get(stage,[0,0,0])
	e[0] += 1
	e[1] += us
	e[2] = maxi(e[2],us)
	prof[stage] = e

func setup(owner_game: Game) -> void:
	game = owner_game
	add_child(petals)
	petals.setup(self)
	add_child(travellers)
	travellers.setup(self)
	var quad := QuadMesh.new()
	quad.size = Vector2(178,90)
	horizon.mesh = quad
	skyline.shader = preload("res://assets/shaders/southreach_horizon.gdshader")
	horizon.material_override = skyline
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon.visible = false
	add_child(horizon)
	add_to_group(&"screen_grade")
	if game.day_night.world_environment:
		set_haze(game.day_night.world_environment.environment.background_color)
	Settings.changed.connect(quality)
	game.shop_panel.closed.connect(close_shop)
	game.systems.farm.local_rain = rain_at
	game.systems.farm.plots_changed.connect(invalidate_cover)
	game.systems.construction.changed.connect(invalidate_cover)
	quality()
	game.systems.construction.indoor_check = func(p: Vector3) -> bool:
		return (cave != null and cave.contains(p)) or game.systems.civ.village.is_interior(p)
	game.systems.construction.frontier_reserved = reserved
	water_material.shader = preload("res://assets/shaders/water.gdshader")
	water_material.set_shader_parameter("signed_depth",true)
	mat.shader = preload("res://assets/shaders/frontier.gdshader")
	for id in ["grass","dirt_path","riverbank","cliff_rock","forest_floor"]:
		mat.set_shader_parameter(id,load("res://assets/textures/terrain/%s.png"%id))
	var shape := game.region.get_node("Terrain/TerrainCollision").shape as HeightMapShape3D
	if shape:
		border = shape.map_data.slice(-shape.map_width)
	var walls := game.region.get_node("WorldBounds")
	walls.get_child(3).disabled = true
	# Keep the river and cliff edges enclosed on either side of the pass.
	for side in [-1,1]:
		wall(walls,Vector3(side*26,2,36),Vector3(36,18,6))
	rim = _rim_profile(game.region.get_node("Backdrop"))
	# Trim the old decorative southern hills from the backdrop.
	for child in game.region.get_node("Backdrop").get_children():
		if child is MultiMeshInstance3D and child.get_aabb().position.z >= 20:
			child.hide()
		if child is MeshInstance3D:
			var a: Array = child.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			# Remove whole triangles at the grid seam. Dragging their vertices
			# underground left a stretched curtain visible from high ground.
			var original: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for i in range(0, original.size(), 3):
				if v[original[i]].z > Geography.GATE or v[original[i+1]].z > Geography.GATE or v[original[i+2]].z > Geography.GATE:
					continue
				kept.append(original[i])
				kept.append(original[i+1])
				kept.append(original[i+2])
			a[Mesh.ARRAY_INDEX] = kept
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
			mesh.surface_set_material(0,child.mesh.surface_get_material(0))
			child.mesh = mesh
	var backdrop: Node3D = game.region.get_node("Backdrop")
	BackdropTrees.upgrade.call_deferred(backdrop)
	Settings.changed.connect(func() -> void: BackdropTrees.apply_quality(backdrop))
	var sign := PixelProp.new()
	sign.prop_id = "lantern_post"
	sign.emission = 1.2
	sign.position = Vector3(2,0.6,37)
	add_child(sign)
	restore({})
	_starting_trail.call_deferred()

# Height along z=GATE every metre from Geography.RIM_X0: the clearing's last
# heightmap row where it exists, the backdrop hills' gate row beside it.
func _rim_profile(backdrop: Node) -> PackedFloat32Array:
	var samples := {}
	for child in backdrop.get_children():
		if not child is MeshInstance3D: continue
		var v: PackedVector3Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in v:
			if absf(p.z-Geography.GATE) < 0.05: samples[p.x] = p.y
	var xs := samples.keys()
	xs.sort()
	var out := PackedFloat32Array()
	if xs.size() < 2 or border.is_empty(): return out
	var j := 0
	for i in 161:
		var x := float(Geography.RIM_X0+i)
		if x >= -40 and x <= 44:
			out.append(border[roundi((x+40)*2)]*0.5)
			continue
		while j < xs.size()-2 and float(xs[j+1]) < x: j += 1
		var a: float = xs[j]
		var b: float = xs[j+1]
		out.append(lerpf(samples[a],samples[b],clampf((x-a)/maxf(b-a,0.001),0,1)))
	return out

func _starting_trail() -> void:
	var land := game.region.content
	if not land.built: await land.ready_built
	_plant_meadow(land)
	petals.install(self,0,land.ground(petals.SITES[0].x,petals.SITES[0].y))
	var stone := preload("res://scripts/frontier/waystone.gd").new()
	stone.position = land.ground(-2.7,1.1)
	add_child(stone)
	for pos in [Vector2(-.16,7.05),Vector2(.6,19),Vector2(0,31)]:
		var wisp := preload("res://scripts/frontier/road_wisp.gd").new()
		wisp.setup(game.player,land.ground(pos.x,pos.y))
		wisp.add_to_group(&"clearing_wisps")
		add_child(wisp)

# Place drifts of wildflowers on grass, leaving paths and water open.
# Four batched meshes, with the same exclusion mask as wild vegetation.
func _plant_meadow(land: RegionContent) -> void:
	var fx := game.player.get_node("GroundFX") as GroundFX
	var rng := RandomNumberGenerator.new()
	rng.seed = 7102
	var flowers := {}
	var ids := ["flowers_white","flowers_yellow","flowers_purple","flower_pink"]
	for i in 96:
		var center := Vector2(rng.randf_range(-11,11),rng.randf_range(-9,12))
		var id: String = ids[i%ids.size()]
		for j in rng.randi_range(2,5):
			var p := center+Vector2(rng.randfn(0,.57),rng.randfn(0,.34))
			var mask := fx.sample(Vector3(p.x,0,p.y))
			if mask.r>.17 or mask.b>.1 or mask.a>.1 or mask.g>.5: continue
			var point := land.ground(p.x,p.y)
			if point.y>.85 or point.y<-.2: continue
			if not flowers.has(id): flowers[id] = []
			flowers[id].append([point,rng.randf_range(.78,1.34)])
	# Frame the fork outside the walkable tracks. Like the other cover,
	# these decorative trees yield to a building or plot on their tile.
	var oaks := [[land.ground(-8.4,4.15),.78],[land.ground(6.65,7.0),.82]]
	PropBatch.commit(self,{"tree_oak_round":oaks},flowers,0)
	mask_cover(self)

func wall(parent: Node, p: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = p
	parent.add_child(cs)

func key(c: Vector2i) -> String:
	return "%d,%d" % [c.x,c.y]

## The landmark type id at a cell key ("" if none), for the collection log.
func landmark_kind(cell_key: String) -> String:
	var c := parse(cell_key)
	if c == NONE or not geo.valid(c): return ""
	var i := geo.landmark(c)
	return String(Geography.LANDMARKS[i].id) if i >= 0 else ""


func parse(s: String) -> Vector2i:
	var pair := s.split(",")
	return Vector2i(int(pair[0]),int(pair[1])) if pair.size()==2 else NONE

func capture(root: Node) -> void:
	for n in root.get_children():
		if n is EncounterZone:
			var id: String = "zone_"+n.zone_id.trim_prefix("wild_")
			var cooldowns: Dictionary = n.cooldown_state(game.systems.sim)
			if cooldowns.until.is_empty(): deltas.erase(id)
			else: deltas[id]=cooldowns
		if n is ResourceNode or n is RewardCache:
			if (n is ResourceNode and n.harvests_left < n.data.max_harvests) or (n is RewardCache and n.opened):
				deltas[n.persistent_id] = n.get_save_state()
			else:
				deltas.erase(n.persistent_id)

func invalidate_cover() -> void:
	cover_dirty = true

func refresh_cover() -> void:
	cover_dirty = false
	var next := {}
	var manager := game.systems.construction
	for id in manager.records:
		var rec: Dictionary = manager.records[id]
		var def := manager.def_of(rec)
		if not def: continue
		var box := manager._record_aabb(rec,def).grow(0.35)
		if box.end.z<Geography.GATE and (box.position.z>13 or box.end.z< -11): continue
		for x in range(floori(box.position.x),ceili(box.end.x)):
			for z in range(floori(box.position.z),ceili(box.end.z)):
				next[Vector2i(x,z)] = true
	for tile in game.systems.farm.plots:
		if tile.y>=Geography.GATE or abs(tile.y)<=13: next[tile] = true
	if next==exclusion: return
	exclusion = next
	mask_cover(self)
	for root in live.values(): mask_cover(root)

func mask_cover(root: Node) -> void:
	for view in root.get_children():
		if not view.has_meta("locations"): continue
		var locations: Array = view.get_meta("locations")
		for i in locations.size():
			var point: Vector3 = locations[i][0]
			var sc := float(locations[i][1])
			if exclusion.has(FarmManager.cell_of(point)): point.y-=100
			view.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(sc,sc,sc if view.has_meta("grove") else 1.)),point))

func rain_at(c: Vector2i) -> bool:
	var weather := game.systems.weather
	if not geo or c.y<Geography.GATE: return weather.raining_surface()
	var climate := geo.biome(geo.center(geo.cell(Vector3(c.x,0,c.y))))
	return Geography.BIOMES[climate].forecast[weather.kind] in [WeatherSystem.Kind.LIGHT_RAIN,WeatherSystem.Kind.HEAVY_RAIN]

func snapshot() -> Dictionary:
	capture_shop()
	for root in live.values(): capture(root)
	if cave and not vault: caves[key(shaft)] = cave.collect_state()
	return {"uid":world_id,"created":created,"survival":Settings.survival_mode,"packed":packed.duplicate(),"name":world_name,"level":level,"markets":markets.duplicate(true),"version":geo.version,"seed":geo.world_seed,"width":geo.width,"seen":seen.duplicate(),
		"stops":stops.duplicate(),"pin":key(pin),"changes":deltas.duplicate(true),"caves":caves.duplicate(true),"shaft":key(shaft),"vault":vault,"travel":travellers.to_dict()}

func drain() -> void:
	for w in jobs.values(): WorkerThreadPool.wait_for_task_completion(w.task)
	jobs.clear()
	PropBatch.Grove.drain()

func _exit_tree() -> void:
	drain()

func restore(d: Dictionary) -> void:
	close_shop()
	for wisp in get_tree().get_nodes_in_group(&"clearing_wisps"):
		wisp.cooldown = 0.
	views_dirty = true
	drain()
	if courier:
		courier.free()
		courier = null
	for root in live.values(): root.free()
	live.clear()
	pending.clear()
	if cave:
		cave.free()
		cave = null
	if boss_bar:
		boss_bar.queue_free()
		boss_bar = null
	for e in get_tree().get_nodes_in_group(&"vault_enemies"): e.free()
	vault = false
	shaft = NONE
	var width := int(d.get("width",512))
	if width not in [512,1024,2048]: width = 512
	geo = Geography.new(int(d.get("seed",1729)),width,border,int(d.get("version",1)))
	geo.rim = rim
	world_id = d.get("uid","")
	if world_id.is_empty(): world_id = Crypto.new().generate_random_bytes(16).hex_encode()
	created = int(d.get("created",Time.get_unix_time_from_system()))
	world_name = d.get("name","Southreach")
	if world_name.is_empty(): world_name = "Southreach"
	if d.has("survival"): Settings.survival_mode = clampi(int(d.survival),0,3)
	level = clampi(int(d.get("level",1)),0,2)
	packed = d.get("packed",{}).duplicate()
	markets = d.get("markets",{}).duplicate(true)
	seen = d.get("seen",{}).duplicate()
	petals.refresh()
	stops = d.get("stops",{}).duplicate()
	pin = parse(d.get("pin",""))
	deltas = d.get("changes",{}).duplicate(true)
	caves = d.get("caves",{}).duplicate(true)
	travellers.load_dict(d.get("travel",{}))
	current = -1
	last = NONE
	var bounds := Rect2(144-width,-36,width,width+74)
	var sys := game.systems
	sys.surface_bounds = bounds
	sys.construction.bounds = bounds
	sys.farm.bounds = bounds
	sys.weather.set_climate(-1)
	(game.player.get_node("GroundFX") as GroundFX).frontier = geo
	game.hud._region.text = game.region.display_name
	if not sys.underground and sys.civ.area == "": game.game_camera.bounds = bounds
	var entry := parse(d.get("shaft",""))
	if geo.valid(entry) and game.player.position.y < -20:
		if bool(d.get("vault",false)): enter_vault(entry,true)
		else: enter(entry,true)
	else:
		ensure(geo.cell(game.player.position))

func ensure(c: Vector2i) -> void:
	while pending.has(c): advance_stage(c)
	if geo.valid(c) and not live.has(c):
		if jobs.has(c):
			WorkerThreadPool.wait_for_task_completion(jobs[c].task)
			integrate(c,jobs[c].result)
			jobs.erase(c)
		else:
			integrate(c,geo.generate(c))

func set_haze(color: Color) -> void:
	skyline.set_shader_parameter("haze",color)

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(delta)
	frame_us = Time.get_ticks_usec()-t0

func _tick(delta: float) -> void:
	var p := game.player.position
	var surface := not game.systems.underground and game.systems.civ.area == ""
	horizon.visible = surface and p.z >= Geography.GATE
	if horizon.visible: horizon.position = Vector3(p.x,0,p.z-94.)
	if game.mode != Game.Mode.PLAYING or not surface: return
	var c := geo.cell(p)
	if c != last:
		last = c
		var b := geo.biome(geo.center(c)) if geo.valid(c) else -1
		if b != current:
			current = b
			game.systems.weather.set_climate(b)
			game.hud._region.text = Geography.BIOMES[b].display_name if b>=0 else game.region.display_name
			if b>=0:
				game.hud.show_title(Geography.BIOMES[b].display_name,"Follow the winged wisps for a burst of speed" if c==Vector2i.ZERO else "Southreach")
				GameEvents.entered(IDS[b])
				if not seen.has(IDS[b]):
					seen[IDS[b]] = true
					GameEvents.discovered(IDS[b])
					game.player.progression.add_once_xp(35,IDS[b],"exploration")
		if geo.valid(c):
			seen[key(c)] = geo.biome(geo.center(c))
			if is_stop(c) and not stops.has(key(c)):
				stops[key(c)] = seen[key(c)]
				discover("post",c,NAMES[b]+" • Travel unlocked")
			if is_shaft(c): discover("shaft",c,NAMES[b]+" Caverns")
			if geo.basin(c): discover("lake",c,"Mirrorwater Tarn")
		for old in live.keys():
			if distance(old,c)>radius:
				capture(live[old])
				live[old].queue_free()
				live.erase(old)
				pending.erase(old)
				views_dirty = true
	if geo.valid(c) and (not live.has(c) or pending.has(c)):
		# The player outran the streamer: this load blocks the frame.
		var ts := Time.get_ticks_usec()
		ensure(c)
		_prof("sync_ensure",ts)
	if live.has(c) and live[c].has_meta("relic") and not seen.has("relic_"+key(c)):
		if Vector2(p.x,p.z).distance_to(geo.center(c)+Vector2(5,-3))<6:
			var entry: Resource = Geography.LANDMARKS[live[c].get_meta("relic")]
			discover("relic",c,entry.label+" • "+entry.hint)
			GameEvents.discovered(StringName("landmark_"+String(entry.id)))
	if cover_dirty: refresh_cover()
	if views_dirty:
		game.systems.construction.stream_views(geo,live)
		views_dirty = false
	var start := Time.get_ticks_usec()
	for k in pending.keys():
		# Always one stage per frame; another only if its usual cost fits.
		var spent := Time.get_ticks_usec()-start
		if spent>0 and spent+expected_us(pending[k].phase)>budget_us: break
		advance_stage(k,false)
		if Time.get_ticks_usec()-start>=budget_us: break
	for k in jobs.keys():
		if Time.get_ticks_usec()-start>=budget_us: break
		var w: Work = jobs[k]
		if WorkerThreadPool.is_task_completed(w.task):
			WorkerThreadPool.wait_for_task_completion(w.task)
			jobs.erase(k)
			var e: Array = prof.get("bake_thread",[0,0,0])
			prof["bake_thread"] = [e[0]+1,e[1]+w.us,maxi(e[2],w.us)]
			if distance(k,c)<=radius and not live.has(k):
				var ti := Time.get_ticks_usec()
				integrate(k,w.result,true)
				_prof("integrate",ti)
			if Time.get_ticks_usec()-start >= budget_us: break
	for r in radius+1:
		if jobs.size()>=2 or pending.size()>=3: break
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if jobs.size()>=2 or pending.size()>=3: break
				var k := c+Vector2i(x,y)
				if not geo.valid(k) or live.has(k) or jobs.has(k): continue
				var w := Work.new()
				jobs[k] = w
				if OS.has_feature("web"):
					w.bake(geo,k)
					integrate(k,w.result,true)
					jobs.erase(k)
					return
				w.task = WorkerThreadPool.add_task(w.bake.bind(geo,k))
	update_caravan(delta)
	travellers.update(delta)
	for guide in get_tree().get_nodes_in_group("trail_guides"):
		var base: Vector2 = guide.get_meta("base")
		var hour := game.world_time.hour
		var patrol := hour>=7 and hour<20
		var t := sin(hour*PI)
		guide.position = geo.at(base+Vector2(-3,1+2*t) if patrol else base+Vector2(-4,-3))
		guide.face_now(Vector3.BACK if cos(hour*PI)>0 else Vector3.FORWARD)
		guide.set_anim(&"walk" if patrol else &"sit",0.5)
		guide.marker.visible = guide.position.distance_to(p)<10
		guide.tick_visual(delta)
	for v in get_tree().get_nodes_in_group("road_traders"):
		var open := game.world_time.hour>=6 and game.world_time.hour<21
		v.talk.available = open
		v.talk.busy_reason = "Trading hours 06–21"
		v.set_anim(&"idle" if open else &"sit")
		v.marker.visible = v.global_position.distance_to(p)<12
		v.marker.text = v.get_meta("post") if open else "Closed • 06–21"
		v.tick_visual(delta)

func discover(kind: String,c: Vector2i,text: String) -> void:
	var id := kind+"_"+key(c)
	if seen.has(id): return
	seen[id] = text
	GameEvents.discovered(id)
	game.player.progression.add_once_xp(12,id,"exploration")
	game.hud.notify(text)

func offer_survey(b: int) -> void:
	var civ := game.systems.civ
	var guild := civ.guild
	var target := (b+1)%IDS.size()
	var tag := "survey_%d"%b
	if int(seen.get(tag,-1))==guild.board_index: return
	for contract in guild.contracts:
		if contract.target==IDS[target]: return
	for family in CivData.contracts:
		if family.kind!=&"explore": continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([geo.world_seed,tag,guild.board_index])
		var spec := {"target":IDS[target],"label":Geography.BIOMES[target].display_name,"gold_each":[38,57],"points":21}
		guild.contracts.append(guild.make_contract(family,spec,rng,civ.now()))
		seen[tag] = guild.board_index
		guild.changed.emit()
		break

func distance(a: Vector2i,b: Vector2i) -> int:
	return maxi(absi(a.x-b.x),absi(a.y-b.y))

func is_stop(c: Vector2i) -> bool:
	var step := 3 if geo.version==1 else int(geo.rules.post_stride)
	return c.x%step==0 and c.y%step==0

func is_shaft(c: Vector2i) -> bool:
	return c.x%3==0 and c.y%3==1

func hydrate(id: String) -> void:
	var region := SaveService.region_for(id)
	if not packed.has(region): return
	var part: Dictionary = JSON.parse_string(packed[region])
	packed.erase(region)
	deltas.merge(part.changes)
	caves.merge(part.caves)
	markets.merge(part.markets)

func integrate(c: Vector2i,d: Dictionary,staged := false) -> void:
	var start := Time.get_ticks_usec()
	hydrate(key(c))
	var root := Node3D.new()
	add_child(root)
	live[c] = root
	views_dirty = true
	var body := StaticBody3D.new()
	body.name = "Terrain"
	root.add_child(body)
	var t := Time.get_ticks_usec()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,d.mesh,[],{0.055:coarse} if d.water.is_empty() else {})
	_prof("terrain_mesh",t)
	t = Time.get_ticks_usec()
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.lod_bias = 0.6 if radius==1 else 1.4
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
	_prof("collision",t)
	t = Time.get_ticks_usec()
	var p := geo.center(c)
	for dir in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if geo.valid(c+dir): continue
		var loc := p+Vector2(dir)*16
		if c==Vector2i.ZERO and dir==Vector2i.UP:
			for side in [-1,1]: wall(body,Vector3(side*12,3,38),Vector3(8,30,1))
		else:
			wall(body,Vector3(loc.x,3,loc.y),Vector3(1,30,32) if dir.x else Vector3(32,30,1))
	# Land and its matching water must become visible in the same frame.
	if not d.water.is_empty(): watercourse(root,d.water,geo.basin(c))
	_prof("walls_water",t)
	pending[c] = {"data":d,"phase":0,"cost":measure_stage(start)}
	if not staged:
		while pending.has(c): advance_stage(c)

func measure_stage(start: int) -> int:
	var elapsed := Time.get_ticks_usec()-start
	peak_stage_us = maxi(peak_stage_us,elapsed)
	stage_count+=1
	stage_us+=elapsed
	return elapsed

## wait=false (streaming) leaves a cell pending while its tree meshes are
## still baking on a worker; synchronous loads finish them in place.
func advance_stage(c: Vector2i, wait := true) -> void:
	var work: Dictionary = pending[c]
	if work.phase==3 and not wait and not PropBatch.trees_ready(work.data.batches): return
	var start := Time.get_ticks_usec()
	var root: Node3D = live[c]
	var p := geo.center(c)
	match work.phase:
		0:
			if c==Vector2i(1,0): waterfall(root)
		1:
			populate(root,c,work.data)
			PropBatch.request_trees(work.data.batches)
		2: furnish(root,c,work.data)
		3:
			for climate in work.data.batches:
				var batch: Dictionary = work.data.batches[climate]
				PropBatch.commit(root,batch.trees,batch.flowers,climate)
			if not exclusion.is_empty(): mask_cover(root)
	_prof(STAGES[work.phase],start)
	work.cost += measure_stage(start)
	work.phase += 1
	if work.phase==4:
		peak_us = maxi(peak_us,work.cost)
		integrations += 1
		sum_us += work.cost
		pending.erase(c)


# Cluster companion plants in patches instead of repeating one sprite per cell.
## Trees of the authored clearing, reused near the gate (see populate).
const WOODLAND := ["tree_pine_tall","tree_oak_round","tree_pine_small","tree_oak_big","tree_autumn","tree_cypress","tree_oak_tall","tree_pine_tall"]
const WOODLAND_REACH := 46.0
const GROUNDCOVER := [
	["grass_clover", "fern", "flowers_white", "flowers_purple"],
	["grass_wide", "grass_tall", "flowers_yellow", "flowers_red"],
	["grass_short", "pebbles", "grass_stones", "grass_wisp"],
	["grass_stones", "pebbles", "grass_short", "boulder_b"],
	["grass_clover", "fern", "flower_pink", "mushrooms"],
	["grass_fan", "pebbles", "flowers_white", "grass_wisp"],
	["fern", "grass_tall", "flowers_purple", "flower_pink"]
]

func populate(root: Node3D,c: Vector2i,d: Dictionary) -> void:
	var p := geo.center(c)
	var b: Resource = Geography.BIOMES[d.biome]
	if is_stop(c):
		var stone := preload("res://scripts/frontier/waystone.gd").new()
		stone.position = geo.at(p+Vector2(-2.45,7.75))
		root.add_child(stone)
	for i in range(1,petals.SITES.size()):
		var at := geo.at(petals.SITES[i])
		if geo.cell(at)==c: petals.install(root,i,at)
	# Half-cell spacing keeps the next wisp within a sprint's reach.
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		if (c.y if axis == Vector2.RIGHT else c.x)%3 != 0: continue
		for offset in [-8,8]:
			var at := geo.at(p+axis*offset)
			if at.y < 0.: continue
			var wisp := preload("res://scripts/frontier/road_wisp.gd").new()
			wisp.setup(game.player,at)
			root.add_child(wisp)
	var wildlife := preload("res://scripts/frontier/fauna.gd").new()
	wildlife.geo = geo
	wildlife.eye = game.player
	root.add_child(wildlife)
	if geo.basin(c):
		wildlife.spawn(5,p)
		wildlife.spawn(5,p+Vector2(2,1))
	elif c.x==1:
		wildlife.spawn(5,Vector2(geo.river(p.y+10),p.y+10))
	elif d.points.size()>=2:
		wildlife.spawn(b.wildlife.x,d.points[-1])
		wildlife.spawn(b.wildlife.y,d.points[-2])
	var batches := {}
	var nodes: Array[Vector2] = []
	var total := 4 if geo.version==1 else int(geo.rules.resource_sites)
	for i in d.points.size():
		var pt: Vector2 = d.points[i]
		if nodes.size()<total:
			if geo.version>=2 and d.ground[i].y<0: continue
			var close := false
			for other in nodes:
				if other.distance_to(pt)<3: close = true
			if close: continue
			nodes.append(pt)
			var res := ResourceNode.new()
			var id: String = b.harvest if nodes.size()<3 else ["branch_pile","fiber_grass","stone_node","herb_plant"][(i+d.roll)%4]
			res.data = load("res://data/world/resource_nodes/%s.tres"%id)
			res.persistent_id = "wild_%s_%d"%[key(c),nodes.size()]
			res.position = d.ground[i]
			root.add_child(res)
			if deltas.has(res.persistent_id): res.apply_save_state(deltas[res.persistent_id])
			continue
		if d.ground[i].y <= geo.rules.sea_level: continue
		var climate := int(d.cover[i])
		var flora: Resource = Geography.BIOMES[climate]
		var canopy: bool = i < flora.density+4
		var id: String = flora.canopy if canopy else flora.understory
		var scale: float = 0.72 + 0.12*(i%5)
		# The clearing's woodland spills over the gate and thins out with
		# distance, so the frontier starts as a continuation of the same wood.
		var near := 1.0-smoothstep(0.0,WOODLAND_REACH,pt.y-Geography.GATE)
		var woodland := false
		if near > 0.0:
			var roll := float(posmod(hash([geo.world_seed,c,i,"woodland"]),1000))*0.001
			if roll < near*near*0.32:
				canopy = true
			if canopy and roll < near*0.85:
				woodland = true
				id = WOODLAND[posmod(hash([c,i,"kind"]),WOODLAND.size())]
				scale = 0.7 + 0.1*(i%5)
		if not batches.has(climate): batches[climate] = {"trees":{},"flowers":{}}
		var dict: Dictionary = batches[climate].trees if canopy else batches[climate].flowers
		if not canopy:
			var patch := sin(pt.x*.84+sin(pt.y)) + cos(pt.y*1.15+pt.x*.31)
			if d.ground[i].y < .04:
				id = "reeds" if i%3==0 else "pebbles"
			elif i%4 != 0:
				var style: int = (2 if patch>.65 else 0) + i%2
				id = GROUNDCOVER[climate][style]
				if climate == 3: scale *= .53
		elif not woodland and i%3 == 0 and climate in [0,1,6]:
			id = "tree_oak_wide" if i%2 else "tree_branchy"
		if not dict.has(id): dict[id] = []
		dict[id].append([d.ground[i],scale])
	d.batches = batches

## Structures, people and encounters: a stage of its own after populate, so
## a trading post or landmark cell never lands in one frame with its wood.
func furnish(root: Node3D,c: Vector2i,d: Dictionary) -> void:
	var p := geo.center(c)
	var b: Resource = Geography.BIOMES[d.biome]
	if is_stop(c):
		preload("res://scripts/frontier/wayhouse.gd").new().build(root,geo.at(p+Vector2(4.6,-4)),d.biome)
		ambience(root,"campfire",geo.at(p+Vector2(-3,2)))
		for prop in [["tent",-5,-4],["crate",6,-2],["barrel",-4,-2],["lantern_post",2,2],["campfire",-3,2],["signpost",-2,0]]:
			place(root,prop[0],p+Vector2(prop[1],prop[2]))
		var trader := Villager.new()
		trader.setup(CivData.npcs[b.broker])
		trader.position = geo.at(p+Vector2(3,-1))
		root.add_child(trader)
		trader.add_to_group("road_traders")
		trader.set_shown(true)
		trader.face_now(Vector3.BACK)
		trader.marker.font_size = 19
		trader.set_meta("post",NAMES[d.biome]+" • Trade")
		trader.set_marker(trader.get_meta("post"))
		var steward := Villager.new()
		steward.setup(CivData.npcs[&"rook" if d.biome in [2,3,6] else &"sera"])
		root.add_child(steward)
		steward.position = geo.at(p+Vector2(-3,1))
		steward.set_shown(true)
		steward.set_solid(false)
		steward.set_marker("Guild")
		steward.marker.font_size = 16
		steward.talk.display_name = "Guild • Regional contracts"
		steward.add_to_group("trail_guides")
		steward.set_meta("base",p)
		steward.talk.talk_requested.connect(func(_v: Villager) -> void:
			offer_survey(d.biome)
			game._open_civ_panel(game.board_panel,"contracts"))
		trader.talk.display_name = NAMES[d.biome]+" broker"
		trader.talk.talk_requested.connect(func(v: Villager) -> void:
			open_shop(v,NAMES[d.biome]+" Trading Post"))
		return
	if c.x%2==0 and c.y%2==0 and b.ambience!="campfire":
		ambience(root,b.ambience,geo.at(p))
	if is_shaft(c):
		var door := MineExit.new()
		door.surface = true
		door.position = geo.at(p+Vector2(-4,0))
		root.add_child(door)
		door.display_name = NAMES[d.biome]+" Caverns"
		door.used.connect(func(_ex: MineExit) -> void: enter.call_deferred(c))
		Sanctuary.new().build(root,geo.at(p+Vector2(-4,-1)),"arch")
		place(root,"crystal_deposit",p+Vector2(-4,-1))
	var guarded := false
	if d.poi>=0:
		var entry: Resource = Geography.LANDMARKS[d.poi]
		var anchor := p+Vector2(5,-5)
		guarded = entry.guarded
		if entry.id=="monument":
			for side in [-1,1]:
				Sanctuary.new().build(root,geo.at(anchor+Vector2(side*1.38,0)),"watcher")
			place(root,"crystal_deposit",anchor)
		elif entry.id=="ruin":
			Sanctuary.new().build(root,geo.at(anchor),"arch")
			Sanctuary.new().build(root,geo.at(anchor+Vector2(-2.65,.9)),"broken")
		else:
			for i in entry.props.size():
				place(root,entry.props[i],anchor+[Vector2.ZERO,Vector2(-1.3,-0.4),Vector2(1.3,-0.4)][i])
		root.set_meta("relic",d.poi)
		var cache := RewardCache.new()
		cache.persistent_id = "relic_"+key(c)
		cache.title = entry.label
		cache.xp = entry.xp
		cache.position = geo.at(p+Vector2(5,-3))
		cache.loot = LootTable.new()
		var e := LootEntry.new()
		e.item = Registry.get_item(StringName(entry.loot))
		e.min_quantity = 1
		e.max_quantity = 1 if entry.unique else 3
		e.guaranteed = true
		cache.loot.entries.append(e)
		root.add_child(cache)
		if deltas.has(cache.persistent_id): cache.apply_save_state(deltas[cache.persistent_id])
		if entry.id == "seal": _vault_door(root,c)
	if not geo.basin(c) and (d.hostile or guarded or is_shaft(c)):
		var zone := EncounterZone.new()
		zone.set_meta("frontier",true)
		zone.set_meta("population_seed",hash([geo.world_seed,c,"population"]))
		zone.restore_cooldowns(deltas.get("zone_"+key(c),{}),game.systems.sim)
		zone.enemy = load("res://data/enemies/%s.tres"%b.enemy)
		zone.zone_id = "wild_"+key(c)
		zone.position = geo.at(p+Vector2(7,6))
		zone.difficulty = b.danger*(1+minf(1.5,p.length()/340))*[0.65,1.0,1.35][level]
		root.add_child(zone)

func place(root: Node,id: String,p: Vector2) -> void:
	if id in ["ruin_pillar","ruin_pillar_broken","forest_shrine"]:
		var kind := "watcher" if id=="forest_shrine" else ("pillar" if id=="ruin_pillar" else "broken")
		Sanctuary.new().build(root,geo.at(p),kind)
		return
	var prop := PixelProp.new()
	prop.prop_id = id
	prop.emission = 1.5 if id in ["crystal_deposit","lantern_post","campfire"] else 0.0
	prop.position = geo.at(p)
	root.add_child(prop)

func enter(c: Vector2i,loading := false) -> void:
	if cave: return
	shaft = c
	hydrate(key(c))
	var b := geo.biome(geo.center(c))
	cave = MineArea.new()
	cave.origin = Vector3(-180,-30,-180)
	cave.prefix = "cavern_"+key(c)
	cave.challenge = [0.7,1.1,1.45][level]
	cave.foe = Geography.BIOMES[b].enemy
	cave.tint = CAVE_TINTS[b]
	# Carve extra passages, never close a required route.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([geo.world_seed,c])
	for z in range(2,cave.layout.size()-1):
		var row: String = cave.layout[z]
		for x in range(1,row.length()-1):
			if row[x]=="#" and rng.randf()<0.32: row[x]="."
		cave.layout[z] = row.replace("c","I" if b==2 else "C")
	if geo.version>=2:
		var rooms := geo.cavern(c)
		if Geography.connected(rooms): cave.layout = rooms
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
	if not vault: caves[key(shaft)] = cave.collect_state()
	for e in get_tree().get_nodes_in_group(&"vault_enemies"): e.queue_free()
	if boss_bar:
		boss_bar.queue_free()
		boss_bar = null
	var was_vault := vault
	vault = false
	cave.clear_enemies()
	cave.queue_free()
	cave = null
	game.systems.set_underground(false)
	current = -1
	ensure(shaft)
	var out := geo.center(shaft)+(VAULT_DOOR+Vector2(0,-1.6) if was_vault else Vector2(-4,1.7))
	game.systems._teleport(geo.at(out)+Vector3.UP*0.3)
	shaft = NONE
	last = NONE

# ------------------------------------------------------------------ sealed vaults
## Offset of the vault door from the cell centre (beside the seal's pillars).
const VAULT_DOOR := Vector2(5,-7.5)
const VAULT_PRICE := 3
const CAVE_TINTS := [Color(1,1,1),Color(1.08,1.0,0.82),Color(0.82,0.92,1.12),Color(1.15,0.92,0.72),Color(0.8,0.95,0.78),Color(0.85,0.97,1.05),Color(0.9,0.8,1.12)]
const VAULT_ORIGIN := Vector3(-260,-30,-260)
const VAULT_REWARDS := {"spirit_charm":1,"iron_ingot":4,"crystal":3}

func vault_state(c: Vector2i) -> Dictionary:
	return deltas.get("vault_"+key(c),{})

func _vault_door(root: Node3D,c: Vector2i) -> void:
	var door := CivInteractable.new()
	door.name = "VaultDoor"
	door.radius = 1.4
	door.position = geo.at(geo.center(c)+VAULT_DOOR)
	root.add_child(door)
	# A low stone doorway sunk into the slope, with a rune light that turns
	# from violet (sealed) to gold (open).
	var gate := Node3D.new()
	gate.name = "VaultGate"
	gate.position = door.position+Vector3(0,0,-0.9)
	root.add_child(gate)
	var stone := BuildMaterials.material("cave_rock").duplicate() as ShaderMaterial
	stone.set_shader_parameter(&"tint",Color(0.82,0.76,0.95))
	for part in [[Vector3(-1.05,0.8,0),Vector3(0.5,1.6,0.6)],[Vector3(1.05,0.8,0),Vector3(0.5,1.6,0.6)],[Vector3(0,1.78,0),Vector3(2.7,0.42,0.7)],[Vector3(0,0.04,0.35),Vector3(2.0,0.1,1.0)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = BuildMaterials.box(part[1])
		mi.material_override = stone
		mi.position = part[0]
		gate.add_child(mi)
	var dark := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6,1.58)
	dark.mesh = quad
	var void_mat := StandardMaterial3D.new()
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	void_mat.albedo_color = Color(0.03,0.02,0.05)
	dark.material_override = void_mat
	dark.position = Vector3(0,0.79,-0.05)
	gate.add_child(dark)
	var rune := OmniLight3D.new()
	rune.name = "Rune"
	rune.omni_range = 4.5
	rune.light_energy = 1.3
	rune.position = Vector3(0,1.2,0.6)
	gate.add_child(rune)
	_label_door(door,c)
	door.activated.connect(func(_n: CivInteractable) -> void: use_vault(c,door))

func _label_door(door: CivInteractable,c: Vector2i) -> void:
	var st := vault_state(c)
	door.display_name = "Sealed vault"
	door.prompt_verb = "Descend into" if st.get("open",false) else "Offer %d Spirit Essence to" % VAULT_PRICE
	if st.get("beaten",false): door.display_name = "Quiet vault"
	var rune := door.get_parent().get_node_or_null("VaultGate/Rune") as OmniLight3D
	if rune: rune.light_color = Color(1.0,0.78,0.4) if st.get("open",false) else Color(0.72,0.45,1.0)

## Opens the seal with an offering, or descends once it is open.
func use_vault(c: Vector2i,door: CivInteractable = null) -> bool:
	var st := vault_state(c).duplicate()
	var inv := game.player.inventory
	if not st.get("open",false):
		var have := inv.count_item(&"spirit_essence")
		if have < VAULT_PRICE:
			game.player.notify_text("The seal hungers for %d Spirit Essence (you carry %d)." % [VAULT_PRICE,have],true)
			Sound.play(&"ui_error")
			return false
		inv.remove_item(&"spirit_essence",VAULT_PRICE)
		st["open"] = true
		deltas["vault_"+key(c)] = st
		Sound.play(&"discovery")
		CombatFeel.ring(game.player.global_position+Vector3(0,0.4,0),0.6)
		CombatFeel.shake(Vector3.ZERO,0.35)
		game.player.notify_text("The seal breaks. Stairs lead down into the dark.")
		if door: _label_door(door,c)
		return true
	enter_vault(c)
	return true

## Builds the vault arena: a pillared hall where a charging warden can be
## baited into stone. The boss returns until it is beaten once.
func enter_vault(c: Vector2i,loading := false) -> void:
	if cave: return
	shaft = c
	vault = true
	hydrate(key(c))
	var b := geo.biome(geo.center(c))
	cave = MineArea.new()
	cave.origin = VAULT_ORIGIN
	cave.prefix = "vault_"+key(c)
	cave.challenge = [0.75,1.0,1.3][level]
	cave.layout = vault_layout()
	cave.tint = Color(0.9,0.86,1.0)
	add_child(cave)
	if not loading: GameEvents.discovered(&"vault")
	# A pale shaft of light over the hall, so the fight reads in the dark.
	# One light only: mobile renderers cap lights per mesh, and the hall's
	# floor strips already see its torches and the player's lantern.
	for spot in [Vector2i(12,9)]:
		var glow := OmniLight3D.new()
		glow.light_color = Color(0.78,0.7,1.0)
		glow.light_energy = 3.2
		glow.omni_range = 14.0
		glow.omni_attenuation = 0.6
		glow.position = MineArea.cell_center(spot.x,spot.y)+Vector3(0,2.6,0)
		cave.add_child(glow)
	cave.exit_interact.used.connect(func(_ex: MineExit) -> void: leave.call_deferred())
	game.systems.set_underground(true)
	game.game_camera.bounds = cave.bounds
	game.hud._region.text = NAMES[b]+" Vault"
	if not loading: game.systems._teleport(cave.spawn_point)
	if vault_state(c).get("beaten",false):
		game.hud.show_title(NAMES[b]+" Vault","The hall is quiet now")
		return
	var def := load("res://data/enemies/vault_warden.tres") as EnemyDefinition
	var boss: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[def.archetype].new()
	var at := VAULT_ORIGIN+MineArea.cell_center(12,10)+Vector3(0,0.4,0)
	boss.setup(def,at,30.0,cave.challenge)
	boss.force_direct = true
	boss.name = "VaultWarden"
	boss.add_to_group(&"vault_enemies")
	game.world.add_child(boss)
	boss.global_position = at
	boss.defeated.connect(func(_e: Enemy) -> void: _vault_won(c))
	boss_bar = BossBar.new()
	add_child(boss_bar)
	boss_bar.track(boss)
	game.hud.show_title("Vault Warden","Bait its charge into the pillars")

func _vault_won(c: Vector2i) -> void:
	var st := vault_state(c).duplicate()
	if st.get("beaten",false): return
	st["beaten"] = true
	st["open"] = true
	deltas["vault_"+key(c)] = st
	var got := []
	for id in VAULT_REWARDS:
		var item := Registry.get_item(StringName(id))
		if item == null: continue
		var left := game.player.inventory.add_item(item,VAULT_REWARDS[id])
		if left > 0 and cave: WorldDrop.spawn(game.world,item,left,game.player.global_position,RandomNumberGenerator.new())
		got.append("%d %s" % [VAULT_REWARDS[id],item.display_name])
	game.player.progression.add_once_xp(150,"vault_"+key(c),"discovery")
	Sound.play(&"level_up")
	game.hud.show_title("Vault Warden defeated",", ".join(got))

static func vault_layout() -> Array:
	var rows := []
	for z in 19:
		var row := ""
		for x in 25:
			row += "#" if x==0 or z==0 or x==24 or z==18 else "."
		rows.append(row)
	# Stone pillars: a charge that meets one stuns the warden.
	for p in [Vector2i(6,6),Vector2i(18,6),Vector2i(6,13),Vector2i(18,13),Vector2i(12,4),Vector2i(12,15)]:
		for dz in 2:
			for dx in 2:
				var row: String = rows[p.y+dz]
				row[p.x+dx] = "#"
				rows[p.y+dz] = row
	# Four corner torches: with the hall light, the warden's glow and the
	# lantern that stays within the 8 lights a mobile renderer allows per mesh.
	for p in [Vector2i(3,2),Vector2i(21,2),Vector2i(3,16),Vector2i(21,16)]:
		var row: String = rows[p.y]
		row[p.x] = "T"
		rows[p.y] = row
	var first: String = rows[1]
	first[1] = "S"
	rows[1] = first
	return rows

func travel(c: Vector2i) -> bool:
	if switching or game.player.is_in_combat_action() or game.player.threat_nearby(9.0) or game.systems.underground or game.systems.civ.area!="" or game.player.is_busy() or game.player.is_dead(): return false
	var dest := game.region.get_spawn_transform().origin
	if c!=NONE:
		if not stops.has(key(c)) or not is_stop(c) or not geo.valid(c): return false
		ensure(c)
		dest = geo.at(geo.center(c))+Vector3.UP*0.3
	switching = true
	get_tree().physics_frame.connect(func() -> void: switching = false,CONNECT_ONE_SHOT)
	game.systems._teleport(dest)
	last = NONE
	return true


func watercourse(root: Node3D, data: Dictionary, pond: bool) -> void:
	var zone := FishingZone.new()
	zone.def = preload("res://data/fishing_zones/pond.tres") if pond else preload("res://data/fishing_zones/river.tres")
	zone.surface_y = float(geo.rules.sea_level)
	root.add_child(zone)
	for strip in data.strips:
		zone.add_box(Vector3(strip.x,zone.surface_y-.46,strip.y),Vector3(strip.z,1.1,1.01))
	if not data.strips.is_empty():
		var mid: Vector3 = data.strips[data.strips.size()/2]
		ambience(root,"river",Vector3(mid.x,zone.surface_y,mid.y))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data.mesh)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water)

func reserved(p: Vector3) -> bool:
	if p.z<Geography.GATE: return p.z>33 and absf(p.x)<8
	var c := geo.cell(p)
	var pt := Vector2(p.x,p.z)
	if live.has(c) and live[c].has_meta("relic"):
		var landmark: Resource = Geography.LANDMARKS[live[c].get_meta("relic")]
		if pt.distance_to(geo.center(c)+Vector2(5,-5))<landmark.radius: return true
	if geo.basin(c) and geo.lake_distance(pt,c)<9: return true
	if not geo.valid(c) or geo.height(p.x,p.z)<0: return true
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

func capture_shop() -> void:
	var market := game.systems.civ.local_market
	if market and trading_at!="":
		markets[trading_at] = market.to_dict()

func close_shop() -> void:
	capture_shop()
	game.systems.civ.local_market = null
	trading_at = ""

func open_shop(v: Villager,title: String) -> void:
	var civ := game.systems.civ
	trading_at = "caravan" if v==courier else key(geo.cell(v.global_position))
	hydrate(trading_at)
	trading_id = v.def.merchant_id
	var service := MerchantService.new()
	service.cfg = CivData.economy
	service.load_dict(markets.get(trading_at,{}),civ.now())
	for id in service.state.keys():
		if id!=trading_id: service.state.erase(id)
	service.simulate(0,civ.now())
	civ.local_market = service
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
