class_name SurfaceFeatures
extends Node3D
## Phase 3 additions to the overworld that the baked region scene does not contain:
##  * fishing zones along the river (query-only areas on the water layer)
##  * a small stone-rimmed spring pond (second fishing location, refill point)
##  * the entrance to the Old Mine
## Built at runtime from the surface map so the region bake stays unchanged.
## Positions are deterministic (same world -> same sites), so saves stay valid.

const SURFACE_PATH := "res://scenes/world/regions/verdant_wilds_data/ground_surface.res"
const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
## Candidate pond sites, tried in order (flat meadow spots away from landmarks).
const POND_CANDIDATES := [Vector2(-3.0, 11.0), Vector2(-6.0, 23.0), Vector2(-21.0, 11.0), Vector2(-15.0, -19.0)]
const POND_RADIUS := 2.6
## Mine entrance candidates (rocky ground in the north-west).
const MINE_CANDIDATES := [Vector2(-15.0, -22.0), Vector2(-24.0, -22.0), Vector2(-21.0, -22.0), Vector2(-24.0, -19.0),
	Vector2(-18.0, -25.0), Vector2(-24.0, -25.0), Vector2(-21.0, -25.0), Vector2(-15.0, -19.0)]

var river_zone: FishingZone
var pond_zone: FishingZone
var pond_center := Vector3.INF
var mine_entrance: MineExit
var mine_entrance_pos := Vector3.INF
var water_y := -0.55
var _river := PackedVector2Array()
var _half := 3.0
var _bridge_z := 1000.0


func build(avoid: Array) -> void:
	if ResourceLoader.exists(SURFACE_PATH):
		var img := load(SURFACE_PATH) as Image
		if img:
			_river = img.get_meta("river", PackedVector2Array())
			_half = float(img.get_meta("river_half", 3.0))
			water_y = float(img.get_meta("water_y", -0.55))
			_bridge_z = float(img.get_meta("bridge_z", 1000.0))
	_build_river_zone()
	_build_pond(avoid)
	var avoid2 := avoid.duplicate()
	if pond_center != Vector3.INF:
		avoid2.append([Vector2(pond_center.x, pond_center.z), POND_RADIUS + 1.0])
	_build_mine_entrance(avoid2)


func _ground(x: float, z: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -20, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit


func _terrain_only(x: float, z: float) -> Dictionary:
	var hit := _ground(x, z)
	if hit.is_empty() or (hit.collider as Node).name != "Terrain":
		return {}
	return hit


func _build_river_zone() -> void:
	var zdef := load("res://data/fishing_zones/river.tres") as FishingZoneDefinition
	river_zone = FishingZone.new()
	river_zone.name = "RiverFishing"
	river_zone.def = zdef
	river_zone.surface_y = water_y
	add_child(river_zone)
	if _river.size() < 2:
		return
	for i in _river.size() - 1:
		var a := _river[i]
		var b := _river[i + 1]
		var mid := (a + b) * 0.5
		var seg := b - a
		if absf(mid.y - _bridge_z) < 1.2:
			continue  # no fishing zone under the bridge deck
		var yaw := atan2(seg.x, seg.y)
		# 1.2 m deep slab whose top sits 0.1 m above the surface
		river_zone.add_box(Vector3(mid.x, water_y - 0.5, mid.y), Vector3(_half * 2.0, 1.2, seg.length() + 0.3), yaw)


func _flat_site(c: Vector2, r: float, avoid: Array) -> float:
	for a in avoid:
		if c.distance_to(a[0]) < float(a[1]) + r + 1.0:
			return INF
	if not _river.is_empty():
		for p in _river:
			if c.distance_to(p) < _half + r + 3.0:
				return INF
	var hs: Array[float] = []
	for k in 9:
		var off := Vector2.ZERO if k == 0 else Vector2.from_angle(k * TAU / 8.0) * (r + 0.6)
		var hit := _terrain_only(c.x + off.x, c.y + off.y)
		if hit.is_empty():
			return INF
		hs.append((hit.position as Vector3).y)
	var lo: float = hs.min()
	var hi: float = hs.max()
	if hi - lo > 0.5 or lo < water_y + 0.08:
		return INF
	# nothing solid (trees, rocks) in the way
	var sq := PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r + 0.4
	cyl.height = 2.0
	sq.shape = cyl
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, hi + 1.1, c.y))
	sq.collision_mask = 1
	for h in get_world_3d().direct_space_state.intersect_shape(sq, 4):
		if (h.collider as Node).name != "Terrain":
			return INF
	return hi


func _build_pond(avoid: Array) -> void:
	var site := Vector2.INF
	var top := 0.0
	for c in POND_CANDIDATES:
		var h := _flat_site(c, POND_RADIUS, avoid)
		if h != INF:
			site = c
			top = h
			break
	if site == Vector2.INF:
		push_warning("SurfaceFeatures: no flat pond site found")
		return
	var root := Node3D.new()
	root.name = "SpringPond"
	add_child(root)
	root.global_position = Vector3(site.x, top, site.y)
	pond_center = root.global_position
	var surface := 0.3
	# stone rim: 16 blocks around the edge, with collision (wade-proof)
	var rim_mat := BuildMaterials.material("stone_bricks")
	var body := StaticBody3D.new()
	body.collision_layer = 1
	root.add_child(body)
	var n := 16
	var rim_parts: Array = []
	var rim_box := BuildMaterials.box(Vector3(0.55, 0.5, 1.15))
	for i in n:
		var a := TAU * i / n
		var p := Vector3(cos(a), 0, sin(a)) * (POND_RADIUS + 0.25)
		rim_parts.append([rim_box, Transform3D(Basis(Vector3.UP, -a), p + Vector3(0, 0.1, 0))])
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.55, 0.8, 1.15)
		cs.shape = bs
		cs.position = p + Vector3(0, 0.25, 0)
		cs.rotation.y = -a
		body.add_child(cs)
	_add_merged(root, rim_parts, rim_mat, "Rim")
	# inner blocker so nobody walks on the water
	var inner := CollisionShape3D.new()
	var ic := CylinderShape3D.new()
	ic.radius = POND_RADIUS
	ic.height = 0.8
	inner.shape = ic
	inner.position.y = 0.25
	body.add_child(inner)
	# water disc using the river shader (vertex colour: r = distance to shore, g = depth)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	var seg := 20
	for ri in rings:
		for si in seg:
			var r0 := POND_RADIUS * ri / rings
			var r1 := POND_RADIUS * (ri + 1) / rings
			var a0 := TAU * si / seg
			var a1 := TAU * (si + 1) / seg
			var pts := [[r0, a0], [r1, a0], [r1, a1], [r0, a1]]
			for idx in [0, 1, 2, 0, 2, 3]:
				var pr: Array = pts[idx]
				var rr: float = pr[0]
				var aa: float = pr[1]
				var v := Vector3(cos(aa) * rr, surface, sin(aa) * rr)
				var t := 1.0 - rr / POND_RADIUS
				st.set_color(Color(t, clampf(t * 1.4, 0.0, 1.0), 0))
				st.set_uv(Vector2(v.z * 0.12, v.x * 0.12 + 0.5))
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	var wmi := MeshInstance3D.new()
	wmi.name = "Water"
	wmi.mesh = st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = WATER_SHADER
	wm.set_shader_parameter(&"flow_speed", 0.05)
	wmi.material_override = wm
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wmi)
	pond_zone = FishingZone.new()
	pond_zone.name = "PondFishing"
	pond_zone.def = load("res://data/fishing_zones/pond.tres") as FishingZoneDefinition
	root.add_child(pond_zone)
	pond_zone.surface_y = top + surface
	var zs := CollisionShape3D.new()
	var zc := CylinderShape3D.new()
	zc.radius = POND_RADIUS
	zc.height = 1.2
	zs.shape = zc
	zs.position.y = surface - 0.5
	pond_zone.add_child(zs)


func _build_mine_entrance(avoid: Array) -> void:
	var site := Vector2.INF
	var h := 0.0
	for c in MINE_CANDIDATES:
		var hh := _flat_site(c, 1.6, avoid)
		if hh != INF:
			site = c
			h = hh
			break
	if site == Vector2.INF:
		# no clear site: take the candidate farthest from everything we must avoid
		var best := -INF
		for c in MINE_CANDIDATES:
			var clear := INF
			for a in avoid:
				clear = minf(clear, c.distance_to(a[0]) - float(a[1]))
			if clear > best:
				best = clear
				site = c
		push_warning("SurfaceFeatures: no clear mine site, using %s" % site)
		var g := _ground(site.x, site.y)
		h = (g.position as Vector3).y if not g.is_empty() else 0.0
	var root := Node3D.new()
	root.name = "MineEntrance"
	add_child(root)
	root.global_position = Vector3(site.x, h, site.y)
	mine_entrance_pos = root.global_position
	# timber-framed arch into a rock mound (real geometry, pixel textures)
	var rock := BuildMaterials.material("cave_rock")
	var beam := BuildMaterials.material("timber_beam")
	var body := StaticBody3D.new()
	body.collision_layer = 1
	root.add_child(body)
	var pieces := [
		[Vector3(3.6, 2.6, 1.8), Vector3(0, 0, -0.6), rock],
		[Vector3(1.0, 1.9, 1.6), Vector3(-1.7, 0, 0.5), rock],
		[Vector3(1.0, 1.9, 1.6), Vector3(1.7, 0, 0.5), rock],
		[Vector3(0.22, 1.9, 0.22), Vector3(-0.95, 0, 1.25), beam],
		[Vector3(0.22, 1.9, 0.22), Vector3(0.95, 0, 1.25), beam],
		[Vector3(2.3, 0.24, 0.28), Vector3(0, 1.9, 1.25), beam],
	]
	var rock_parts: Array = []
	var beam_parts: Array = []
	for pc in pieces:
		var size: Vector3 = pc[0]
		var at: Vector3 = pc[1] + Vector3(0, size.y * 0.5, 0)
		var part := [BuildMaterials.box(size), Transform3D(Basis.IDENTITY, at)]
		if pc[2] == rock:
			rock_parts.append(part)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = size
			cs.shape = bs
			cs.position = at
			body.add_child(cs)
		else:
			beam_parts.append(part)
	_add_merged(root, rock_parts, rock, "Rock")
	_add_merged(root, beam_parts, beam, "Timber")
	# dark mouth
	var mouth := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.7, 1.85)
	mouth.mesh = qm
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.02, 0.02, 0.03)
	mouth.material_override = dark
	mouth.position = Vector3(0, 0.93, 0.32)
	root.add_child(mouth)
	mine_entrance = MineExit.new()
	mine_entrance.name = "Entrance"
	mine_entrance.surface = true
	mine_entrance.position = Vector3(0, 0.6, 1.3)
	root.add_child(mine_entrance)


## One MeshInstance (one draw call) for many static boxes sharing a material.
func _add_merged(root: Node3D, parts: Array, mat: Material, label: String) -> void:
	if parts.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pt in parts:
		st.append_from(pt[0] as Mesh, 0, pt[1] as Transform3D)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)


## Where the player appears when climbing out of the mine.
func mine_return_point() -> Vector3:
	return mine_entrance_pos + Vector3(0, 0.4, 2.6)
