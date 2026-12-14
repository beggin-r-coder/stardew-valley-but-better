extends Node
## Builds res://scenes/world/regions/verdant_wilds.tscn - the handcrafted Phase 1
## starting region - from the layout described below.
##
## Run:  godot --headless --path . res://tools/build/build_region.tscn
##
## The output is a normal, editable Godot scene: every prop, resource node, sign
## and structure is a node you can move in the editor afterwards. Re-running the
## builder regenerates the scene from this layout (so treat this file as the
## "source" of the region, or stop running it once you start hand-editing).
##
## Units: metres. +X = east (screen right), +Z = south (towards the camera).

const OUT_SCENE := "res://scenes/world/regions/verdant_wilds.tscn"
const OUT_DIR := "res://scenes/world/regions/verdant_wilds_data/"
const PROP_SCENE := preload("res://scenes/world/vegetation/pixel_prop.tscn")
const RES_SCENE := preload("res://scenes/world/resources/resource_node.tscn")
const CAMPFIRE_SCENE := preload("res://scenes/world/structures/campfire.tscn")
const TERRAIN_SHADER := preload("res://assets/shaders/terrain.gdshader")
const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
const STRUCT_SHADER := preload("res://assets/shaders/structure.gdshader")
const SPRITE_SHADER := preload("res://assets/shaders/pixel_sprite.gdshader")
const GRASS_SHADER := preload("res://assets/shaders/grass_sprite.gdshader")
const DECOR_PAD := 8  # texels of bend room each side of a grass sprite

const X0 := -40.0
const X1 := 44.0
const Z0 := -38.0
const Z1 := 38.0
const STEP := 0.5
# backdrop ring around the playable map (seen by the low perspective camera)
const RX0 := -78.0
const RX1 := 82.0
const RZ0 := -92.0
const RZ1 := 54.0
const RSTEP := 1.0
const WATER_Y := -0.55
## how far into the river (m from the bank line) the player can wade on the shallow shelf
const WADE_DEPTH := 1.4
const RIVER_HALF := 3.0
const BRIDGE_Z := -2.0
const PLATEAU_C := Vector2(-23.0, -21.0)
const PLATEAU_R := Vector2(15.0, 11.0)
const PLATEAU_H := 3.4

var nx: int
var nz: int
var heights: PackedFloat32Array
var root: WorldRegion
var rng := RandomNumberGenerator.new()
var paths: Array = []      # Array[PackedVector2Array]
var keepouts: Array = []   # [Vector2 center, radius]
var _terrain_arrays: Array = []
var _terrain_mat: ShaderMaterial
var _terrain_mi: MeshInstance3D
var placed: Array = []     # [Vector2, radius] for spacing
var _mats := {}
var _node_counter := {}


func _ready() -> void:
	rng.seed = 20261213
	_define_paths()
	_define_keepouts()
	root = WorldRegion.new()
	root.name = "VerdantWilds"
	root.region_id = &"verdant_wilds"
	root.display_name = "The Verdant Wilds"
	root.camera_bounds = Rect2(X0 + 8, Z0 + 7, (X1 - X0) - 16, (Z1 - Z0) - 13)
	add_child(root)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_terrain()
	_build_water()
	_build_bounds()
	_build_bridge()
	_build_cottage()
	_build_camp()
	_build_ruins()
	_build_landmarks()
	_place_resources()
	_place_forest()
	_place_decor()
	_build_backdrop()
	_bake_surface()
	_build_audio()
	_build_markers()
	_finalize_terrain()
	_batch_vegetation()
	_merge_structures()
	_set_owner_recursive(root, root)
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err == OK:
		err = ResourceSaver.save(ps, OUT_SCENE)
	print("build_region: saved %s (err=%s) nodes=%d" % [OUT_SCENE, err, _count(root)])
	get_tree().quit(0 if err == OK else 1)


func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c


func _set_owner_recursive(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		# runtime-generated visuals (PixelProp sprites etc.) are rebuilt on load: skip
		if c.has_meta("generated"):
			continue
		c.owner = owner_node
		if c.scene_file_path == "":
			_set_owner_recursive(c, owner_node)


# =====================================================================  layout
func _define_paths() -> void:
	paths = [
		PackedVector2Array([Vector2(0, 4), Vector2(4, 1.5), Vector2(8, -1.2), Vector2(11.8, BRIDGE_Z), Vector2(16, -1.6), Vector2(20, 1.5), Vector2(23.5, 5.0), Vector2(25.5, 6.8)]),
		PackedVector2Array([Vector2(0, 4), Vector2(-5, 8.5), Vector2(-11, 13), Vector2(-17, 16)]),
		PackedVector2Array([Vector2(0, 4), Vector2(-3, -2), Vector2(-6.5, -7.5), Vector2(-9.5, -10.5), Vector2(-13.5, -14.5), Vector2(-18, -19), Vector2(-23, -24.5)]),
		PackedVector2Array([Vector2(23.5, 5.0), Vector2(27, -3), Vector2(26.5, -12), Vector2(27, -19.5)]),
		PackedVector2Array([Vector2(27, -19.5), Vector2(32, -15), Vector2(37, -9), Vector2(44, -6.5)]),
		PackedVector2Array([Vector2(0, 4), Vector2(1, 10), Vector2(-1, 18), Vector2(2, 28)]),
	]


func _define_keepouts() -> void:
	keepouts = [
		[Vector2(0, 3.5), 6.5],        # spawn clearing
		[Vector2(-17, 16), 5.0],       # abandoned camp
		[Vector2(25.5, 9.5), 6.8],     # cottage + shelter
		[Vector2(28, -21), 7.0],       # ruins
		[Vector2(-23, -24.5), 4.0],    # lookout
		[Vector2(39, -8), 4.0],        # gate
		[Vector2(11.8, BRIDGE_Z), 5.5],
	]


func river_x(z: float) -> float:
	return 13.0 + 4.0 * sin(z * 0.075) + 1.5 * sin(z * 0.21 + 0.4)


func river_dist(x: float, z: float) -> float:
	# horizontal distance corrected by the local slope of the centreline
	var dx := x - river_x(z)
	var slope := (river_x(z + 0.5) - river_x(z - 0.5))
	return absf(dx) / sqrt(1.0 + slope * slope)


func path_dist(p: Vector2) -> float:
	var best := INF
	for poly in paths:
		for i in poly.size() - 1:
			best = minf(best, _seg_dist(p, poly[i], poly[i + 1]))
	return best


func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func plateau_factor(x: float, z: float) -> float:
	var d := Vector2((x - PLATEAU_C.x) / PLATEAU_R.x, (z - PLATEAU_C.y) / PLATEAU_R.y).length()
	var wob := 0.05 * sin(atan2(z - PLATEAU_C.y, x - PLATEAU_C.x) * 5.0) + 0.03 * sin(x * 0.7)
	return clampf((1.0 - d + wob) / 0.07, 0.0, 1.0)


func noise2(x: float, z: float) -> float:
	return sin(x * 0.31 + sin(z * 0.17) * 2.0) * cos(z * 0.27 + x * 0.05) * 0.5 + 0.5


func height_fn(x: float, z: float) -> float:
	var h := 0.22 * sin(x * 0.11) + 0.18 * cos(z * 0.13 + 1.0) + 0.14 * sin((x + z) * 0.07)
	# framing hills along the map border
	# (only a low rise along the south edge: the camera looks north from there)
	var edge := maxf(maxf(smoothstep(X0 + 9.0, X0, x), smoothstep(X1 - 6.0, X1, x)),
		maxf(smoothstep(Z0 + 8.0, Z0, z), smoothstep(Z1 - 6.0, Z1, z) * 0.18))
	h += edge * (2.6 + 1.4 * noise2(x, z))
	# north-west plateau with cliffs
	var pf := plateau_factor(x, z)
	h = lerpf(h, PLATEAU_H + 0.25 * noise2(x * 2.0, z * 2.0), pf)
	# ramp up to the plateau (walkable slope)
	var a := Vector2(-8.5, -9.5)
	var b := Vector2(-15.5, -16.5)
	var p := Vector2(x, z)
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var rd := p.distance_to(a + ab * t)
	var ramp_h := lerpf(0.1, PLATEAU_H, smoothstep(0.0, 1.0, t))
	var rm := 1.0 - smoothstep(1.8, 3.2, rd)
	h = lerpf(h, ramp_h, rm)
	# rocky rise near the ruins + canyon walls along the mysterious path
	var gate_path := _seg_dist(p, Vector2(32, -15), Vector2(44, -6.5))
	if x > 30.0:
		h += (1.0 - smoothstep(2.2, 4.0, gate_path)) * 0.0 + smoothstep(3.0, 5.5, gate_path) * smoothstep(30.0, 36.0, x) * 3.2
	# micro relief: soft mounds and hollows so the sun models the ground,
	# flattened on paths and around buildings so props sit cleanly
	var relief := (noise2(x * 1.35 + 7.0, z * 1.25 - 3.0) - 0.5) * 0.5 + (noise2(x * 2.9 - 1.0, z * 3.1 + 5.0) - 0.5) * 0.16
	var flat := smoothstep(1.2, 3.0, path_dist(p))
	for k in keepouts:
		flat = minf(flat, smoothstep(k[1] * 0.75, k[1] + 1.5, p.distance_to(k[0])))
	h += relief * flat * (1.0 - pf * 0.6)
	# river channel
	var rdist := river_dist(x, z)
	# deep middle -> ankle-deep shelf along both banks (wadeable) -> grassy bank
	var shelf := smoothstep(RIVER_HALF - 2.1, RIVER_HALF - 1.3, rdist)
	var bed := lerpf(-1.35, WATER_Y - 0.17, shelf)
	var bank := smoothstep(RIVER_HALF - 0.15, RIVER_HALF + 1.1, rdist)
	h = lerpf(bed, h, bank)
	return h


func height_at(x: float, z: float) -> float:
	# bilinear sample of the baked grid = exactly the rendered/collision surface
	var fx := clampf((x - X0) / STEP, 0.0, nx - 1.001)
	var fz := clampf((z - Z0) / STEP, 0.0, nz - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * nx + ix]
	var h10 := heights[iz * nx + ix + 1]
	var h01 := heights[(iz + 1) * nx + ix]
	var h11 := heights[(iz + 1) * nx + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


## Ground height anywhere: the baked playable grid inside, the backdrop outside.
func world_height(x: float, z: float) -> float:
	if x >= X0 and x <= X1 and z >= Z0 and z <= Z1:
		return height_at(x, z)
	return backdrop_height(x, z)


## Distance outside the playable rectangle (south side counts little: the camera
## looks north, so the land behind it stays low and never blocks the view).
func outside_dist(x: float, z: float) -> float:
	var dx := maxf(X0 - x, x - X1)
	var dz := maxf(Z0 - z, (z - Z1) * 0.15)
	return Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length()


## Backdrop land: the map's own height function continued (so the river valley and
## border hills carry on), rising into wooded ridges with distance.
func backdrop_height(x: float, z: float) -> float:
	var d := outside_dist(x, z)
	var h := height_fn(x, z)
	var ridge := smoothstep(0.0, 30.0, d) * (5.5 + 5.0 * noise2(x * 0.23 + 4.0, z * 0.19 - 2.0)) + d * 0.05
	ridge += (noise2(x * 0.7 + 1.0, z * 0.8) - 0.5) * 1.2 * smoothstep(0.0, 8.0, d)
	# the river leaves the map through a valley
	ridge *= smoothstep(RIVER_HALF + 1.0, RIVER_HALF + 24.0, river_dist(x, z))
	return h + ridge


func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 0.5, z) - height_at(x - 0.5, z)
	var dz := height_at(x, z + 0.5) - height_at(x, z - 0.5)
	return Vector2(dx, dz).length()


# =====================================================================  terrain
func _build_terrain() -> void:
	nx = int((X1 - X0) / STEP) + 1
	nz = int((Z1 - Z0) / STEP) + 1
	heights.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			heights[iz * nx + ix] = height_fn(X0 + ix * STEP, Z0 + iz * STEP)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(nx * nz)
	normals.resize(nx * nz)
	colors.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := X0 + ix * STEP
			var z := Z0 + iz * STEP
			var i := iz * nx + ix
			verts[i] = Vector3(x, heights[i], z)
			var hl := heights[iz * nx + maxi(ix - 1, 0)]
			var hr := heights[iz * nx + mini(ix + 1, nx - 1)]
			var hd := heights[maxi(iz - 1, 0) * nx + ix]
			var hu := heights[mini(iz + 1, nz - 1) * nx + ix]
			normals[i] = Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			colors[i] = _splat(x, z)
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	_terrain_arrays = arrays
	var mesh := ArrayMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	for pair in [["grass_tex", "grass"], ["lush_tex", "grass_lush"], ["forest_tex", "forest_floor"],
			["dirt_tex", "dirt_path"], ["sand_tex", "riverbank"], ["rock_tex", "cliff_rock"]]:
		mat.set_shader_parameter(pair[0], load("res://assets/textures/terrain/%s.png" % pair[1]))
	_terrain_mat = mat

	var terrain := StaticBody3D.new()
	terrain.name = "Terrain"
	terrain.collision_layer = 1
	root.add_child(terrain)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	_terrain_mi = mi
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(mi)
	# HeightMapShape3D: unit sample spacing, so heights are stored /STEP and the
	# collider is uniformly scaled by STEP (non-uniform shape scaling is unsupported)
	var shape := HeightMapShape3D.new()
	shape.map_width = nx
	shape.map_depth = nz
	var data := PackedFloat32Array()
	data.resize(nx * nz)
	for i in nx * nz:
		data[i] = heights[i] / STEP
	shape.map_data = data
	ResourceSaver.save(shape, OUT_DIR + "terrain_shape.res", ResourceSaver.FLAG_COMPRESS)
	var cs := CollisionShape3D.new()
	cs.name = "TerrainCollision"
	cs.shape = load(OUT_DIR + "terrain_shape.res")
	cs.scale = Vector3.ONE * STEP
	cs.position = Vector3((X0 + X1) * 0.5, 0.0, (Z0 + Z1) * 0.5)
	terrain.add_child(cs)


## Bakes ambient occlusion into the terrain (UV.x) from everything placed in the
## region, so trees, rocks, resource nodes and buildings feel grounded, plus a
## cavity term that darkens hollows, cliff feet and river banks.
func _finalize_terrain() -> void:
	var ao := PackedFloat32Array()
	ao.resize(nx * nz)
	ao.fill(0.0)
	var occ: Array = []   # [Vector2 centre, Vector2 half-extents, strength, falloff]
	for n in root.find_children("*", "PixelProp", true, false):
		var pp := n as PixelProp
		var sz := PixelProps.size_m(pp.prop_id)
		var r := clampf(sz.x * 0.36, 0.25, 2.2)
		var k := clampf(sz.y / 5.0, 0.18, 0.62)
		var gp := pp.global_position
		occ.append([Vector2(gp.x, gp.z), Vector2(r, r * 0.8), k, r * 0.9 + 0.3])
	for n in root.find_children("*", "ResourceNode", true, false):
		var gp: Vector3 = (n as Node3D).global_position
		occ.append([Vector2(gp.x, gp.z), Vector2(0.55, 0.45), 0.32, 0.6])
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.mesh is BoxMesh) or mi == _terrain_mi:
			continue
		var bb := mi.global_transform * mi.mesh.get_aabb()
		var c := bb.get_center()
		if bb.position.y - height_at(c.x, c.z) > 0.7:
			continue   # raised parts (bridge deck, roofs) only get sun shadows
		occ.append([Vector2(c.x, c.z), Vector2(bb.size.x, bb.size.z) * 0.5, 0.55, 0.9])
	for o in occ:
		var c: Vector2 = o[0]
		var he: Vector2 = o[1]
		var k: float = o[2]
		var fo: float = o[3]
		var ix0 := maxi(int((c.x - he.x - fo - X0) / STEP), 0)
		var ix1 := mini(int((c.x + he.x + fo - X0) / STEP) + 1, nx - 1)
		var iz0 := maxi(int((c.y - he.y - fo - Z0) / STEP), 0)
		var iz1 := mini(int((c.y + he.y + fo - Z0) / STEP) + 1, nz - 1)
		for iz in range(iz0, iz1 + 1):
			for ix in range(ix0, ix1 + 1):
				var d := Vector2(absf(X0 + ix * STEP - c.x) - he.x, absf(Z0 + iz * STEP - c.y) - he.y)
				var dist := Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()
				var w := 1.0 - smoothstep(0.0, fo, dist)
				ao[iz * nx + ix] += k * w * w
	# cavity: vertices lower than their surroundings are darker
	for iz in range(2, nz - 2):
		for ix in range(2, nx - 2):
			var i := iz * nx + ix
			var avg := 0.0
			for o2 in [[-2, 0], [2, 0], [0, -2], [0, 2], [-1, -1], [1, 1], [-1, 1], [1, -1]]:
				avg += heights[(iz + o2[1]) * nx + ix + o2[0]]
			avg /= 8.0
			ao[i] += clampf((avg - heights[i]) * 0.9, 0.0, 0.45)
	var uvs := PackedVector2Array()
	uvs.resize(nx * nz)
	for i in nx * nz:
		uvs[i] = Vector2(clampf(1.0 - ao[i], 0.25, 1.0), 0.0)
	_terrain_arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _terrain_arrays)
	mesh.surface_set_material(0, _terrain_mat)
	ResourceSaver.save(mesh, OUT_DIR + "terrain_mesh.res", ResourceSaver.FLAG_COMPRESS)
	_terrain_mi.mesh = load(OUT_DIR + "terrain_mesh.res")


func _splat(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var c := Color(0, 0, 0, 0)
	var pd := path_dist(p)
	c.r = 1.0 - smoothstep(0.7, 1.35, pd)
	var rd := river_dist(x, z)
	c.b = (1.0 - smoothstep(RIVER_HALF + 1.0, RIVER_HALF + 2.2, rd))
	var forest := _forest_mask(x, z)
	c.g = smoothstep(0.45, 0.7, forest) * (1.0 - c.b)
	var lush := 1.0 - smoothstep(4.0, 9.0, p.distance_to(Vector2(0, 3.5)))
	lush = maxf(lush, 1.0 - smoothstep(3.0, 7.0, p.distance_to(Vector2(22, 12))))
	lush = maxf(lush, smoothstep(0.62, 0.8, noise2(x * 0.6 + 3.0, z * 0.6)) * (1.0 - c.g))
	c.a = lush
	if plateau_factor(x, z) > 0.98:
		c.g = maxf(c.g, 0.0)
	return c


func _forest_mask(x: float, z: float) -> float:
	var m := noise2(x * 0.55, z * 0.55) * 0.55
	m += smoothstep(-17.0, -27.0, x) * 0.5          # western woods
	m += smoothstep(22.0, 30.0, z) * 0.45           # southern woods
	m += smoothstep(-26.0, -32.0, z) * 0.5          # northern woods
	m += smoothstep(34.0, 40.0, x) * 0.35
	return clampf(m, 0.0, 1.0)


# =====================================================================  water
func _build_water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := RIVER_HALF + 0.9
	var across := 24
	var z := RZ0
	var rows: Array = []
	while z <= RZ1:
		var row: Array = []
		var cx := river_x(z)
		for k in across + 1:
			var u := float(k) / across * 2.0 - 1.0
			var wx := cx + u * half
			# true water depth over the terrain (0 at the shoreline .. 1 at 1.2 m) for
			# shoreline foam and depth bands in water.gdshader
			var depth := clampf((WATER_Y - world_height(wx, z)) / 1.2, 0.0, 1.0)
			row.append([Vector3(wx, WATER_Y, z), 1.0 - absf(u), z * 0.12, (u + 1.0) * 0.5, depth])
		rows.append(row)
		z += 1.0
	for r in rows.size() - 1:
		for k in across:
			var q := [rows[r][k], rows[r][k + 1], rows[r + 1][k], rows[r + 1][k + 1]]
			for vi in [0, 1, 2, 1, 3, 2]:
				var v: Array = q[vi]
				st.set_color(Color(v[1], v[4], 0))
				st.set_uv(Vector2(v[2], v[3]))
				st.set_normal(Vector3.UP)
				st.add_vertex(v[0])
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mesh.surface_set_material(0, mat)
	ResourceSaver.save(mesh, OUT_DIR + "river_mesh.res", ResourceSaver.FLAG_COMPRESS)
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = load(OUT_DIR + "river_mesh.res")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# invisible bank colliders (the river is crossed by the bridge)
	var walls := StaticBody3D.new()
	walls.name = "RiverBanks"
	walls.collision_layer = 1
	root.add_child(walls)
	z = Z0
	while z < Z1:
		var zc := z + 0.5
		if absf(zc - BRIDGE_Z) > 1.25:
			for side in [-1.0, 1.0]:
				var cx: float = river_x(zc) + side * (RIVER_HALF - WADE_DEPTH)
				var dx := river_x(z + 1.0) - river_x(z)
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(0.3, 3.0, sqrt(1.0 + dx * dx) + 0.08)
				cs.shape = box
				cs.position = Vector3(cx, 0.5, zc)
				cs.rotation.y = atan2(dx, 1.0)
				walls.add_child(cs)
		z += 1.0


# =====================================================================  structures
func _struct_mat(tex: String, size := 96.0, occl := false, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s|%s|%s" % [tex, occl, tint]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = STRUCT_SHADER
	m.set_shader_parameter("albedo_tex", load("res://assets/textures/structures/%s.png" % tex))
	m.set_shader_parameter("tex_size", size)
	m.set_shader_parameter("occlusion_fade", 1.0 if occl else 0.0)
	m.set_shader_parameter("tint", tint)
	_mats[key] = m
	return m


func _box(parent: Node, nm: String, size: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.name = "Col"
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func _build_bridge() -> void:
	var br := Node3D.new()
	br.name = "Bridge"
	var cx := river_x(BRIDGE_Z)
	br.position = Vector3(cx, 0.0, BRIDGE_Z)
	root.add_child(br)
	var planks := _struct_mat("planks")
	var beam := _struct_mat("timber_beam", 48.0)
	var deck_y := 0.12
	_box(br, "Deck", Vector3(8.6, 0.16, 2.2), Vector3(0, deck_y, 0), Vector3.ZERO, planks)
	for s in [-1.0, 1.0]:
		_box(br, "Rail%d" % int(s), Vector3(8.2, 0.12, 0.12), Vector3(0, deck_y + 0.75, s * 1.02), Vector3.ZERO, beam, false)
		var wall := StaticBody3D.new()
		wall.name = "RailCol%d" % int(s)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(7.0, 1.6, 0.2)
		cs.shape = sh
		wall.add_child(cs)
		wall.position = Vector3(0, 0.9, s * 1.12)
		br.add_child(wall)
		for k in 5:
			var px := -4.0 + k * 2.0
			_box(br, "Post%d_%d" % [k, int(s)], Vector3(0.18, 1.9, 0.18), Vector3(px, -0.2, s * 1.02), Vector3.ZERO, beam, false)
	# end ramps so the deck meets the banks smoothly
	for s in [-1.0, 1.0]:
		var gx: float = s * 4.6
		var gh := height_at(cx + gx, BRIDGE_Z)
		var top := deck_y + 0.08
		var ang := rad_to_deg(atan2(top - gh, 1.2))
		_box(br, "Ramp%d" % int(s), Vector3(1.4, 0.12, 2.2), Vector3(s * 4.55, (top + gh) * 0.5, 0), Vector3(0, 0, -s * ang), planks)


func _build_cottage() -> void:
	var c := Node3D.new()
	c.name = "Cottage"
	var base := Vector3(27.0, height_at(27.0, 9.5), 9.5)
	c.position = base
	root.add_child(c)
	var bricks := _struct_mat("stone_bricks")
	var plaster := _struct_mat("plaster")
	var beam := _struct_mat("timber_beam", 48.0)
	var roof := _struct_mat("roof_shingles", 96.0, true)
	var planks := _struct_mat("planks")
	_box(c, "Foundation", Vector3(5.4, 0.7, 4.4), Vector3(0, 0.15, 0), Vector3.ZERO, bricks)
	_box(c, "Walls", Vector3(5.0, 2.3, 4.0), Vector3(0, 1.6, 0), Vector3.ZERO, plaster)
	for x in [-2.45, 0.0, 2.45]:
		_box(c, "BeamV%s" % x, Vector3(0.22, 2.3, 4.08), Vector3(x, 1.6, 0), Vector3.ZERO, beam, false)
	_box(c, "BeamTop", Vector3(5.1, 0.22, 4.1), Vector3(0, 2.75, 0), Vector3.ZERO, beam, false)
	_box(c, "Door", Vector3(0.95, 1.7, 0.08), Vector3(-1.1, 1.3, 2.03), Vector3.ZERO, planks, false)
	var win := StandardMaterial3D.new()
	win.albedo_color = Color(0.98, 0.78, 0.42)
	win.emission_enabled = true
	win.emission = Color(1.0, 0.7, 0.35)
	win.emission_energy_multiplier = 0.6
	_box(c, "Window", Vector3(0.8, 0.7, 0.08), Vector3(1.2, 1.75, 2.03), Vector3.ZERO, win, false)
	_box(c, "WindowFrame", Vector3(1.0, 0.12, 0.14), Vector3(1.2, 1.36, 2.05), Vector3.ZERO, beam, false)
	for s in [-1.0, 1.0]:
		_box(c, "Roof%d" % int(s), Vector3(6.2, 0.22, 3.2), Vector3(0, 3.55, s * 1.2), Vector3(s * 38.0, 0, 0), roof, false)
	_box(c, "RoofRidge", Vector3(6.3, 0.26, 0.3), Vector3(0, 4.5, 0), Vector3.ZERO, beam, false)
	_box(c, "Chimney", Vector3(0.6, 1.6, 0.6), Vector3(1.8, 4.3, -0.8), Vector3.ZERO, bricks, false)
	var lamp := NightLight.new()
	lamp.name = "WindowLight"
	lamp.position = Vector3(1.2, 1.7, 2.9)
	lamp.light_color = Color(1.0, 0.7, 0.4)
	lamp.omni_range = 5.0
	lamp.max_energy = 1.4
	c.add_child(lamp)
	# crafting shelter (lean-to) west of the cottage with the workbench
	var sh := Node3D.new()
	sh.name = "CraftingShelter"
	sh.position = Vector3(-4.3, 0, 0.6)
	c.add_child(sh)
	for p in [Vector3(-1.4, 0, -1.2), Vector3(1.4, 0, -1.2), Vector3(-1.4, 0, 1.3), Vector3(1.4, 0, 1.3)]:
		var hp: float = (2.6 if p.z < 0 else 2.0)
		_box(sh, "Post", Vector3(0.2, hp, 0.2), Vector3(p.x, hp * 0.5 - 0.1, p.z), Vector3.ZERO, beam)
	_box(sh, "Roof", Vector3(3.4, 0.14, 3.2), Vector3(0, 2.35, 0.05), Vector3(14, 0, 0), _struct_mat("planks", 96.0, true), false)
	var bench := _prop(sh, "workbench", Vector3(0, 0, -0.3), 0.0, false, 0.0, true)
	bench.name = "Workbench"
	var col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.5, 0.9, 0.7)
	cs.shape = bs
	cs.position = Vector3(0, 0.45, -0.3)
	col.add_child(cs)
	sh.add_child(col)
	var station := CraftingStation.new()
	station.name = "CraftingStation"
	station.station_id = &"workbench"
	station.display_name = "Workbench"
	station.position = Vector3(0, 0, 0.35)
	sh.add_child(station)
	_prop(sh, "crate", Vector3(1.25, 0, 0.9), 0.0, false, 0.3)
	_prop(sh, "barrel", Vector3(-1.2, 0, -0.9), 0.0, false, 0.3)
	_sign(c, Vector3(-2.2, 0, 3.4), "Wayfarer's Rest",
		"An empty cottage, its hearth still warm.\nA note pinned to the workbench reads:\n\n\"Help yourself to the bench. Branches burn, stone holds, and a good axe opens the woods.\n— M.\"")


func _build_camp() -> void:
	var camp := Node3D.new()
	camp.name = "AbandonedCamp"
	var cpos := Vector3(-17.5, 0, 16.5)
	cpos.y = height_at(cpos.x, cpos.z)
	camp.position = cpos
	root.add_child(camp)
	var fire := CAMPFIRE_SCENE.instantiate()
	fire.name = "Campfire"
	fire.position = Vector3(0.5, 0, 1.0)
	camp.add_child(fire)
	_prop(camp, "tent", Vector3(-2.0, 0, -1.6), 0.0, false, 1.0, true)
	_prop(camp, "crate", Vector3(1.9, 0, -1.4), 0.0, false, 0.35)
	_prop(camp, "crate", Vector3(2.5, 0, -0.7), 0.0, false, 0.35)
	_prop(camp, "barrel", Vector3(-3.6, 0, 0.4), 0.0, false, 0.35)
	_prop(camp, "lantern_post", Vector3(2.8, 0, 1.6), 0.0)
	var l := NightLight.new()
	l.position = Vector3(3.05, 1.45, 1.7)
	l.light_color = Color(1.0, 0.78, 0.45)
	l.omni_range = 4.0
	l.max_energy = 1.2
	camp.add_child(l)
	_sign(camp, Vector3(-0.8, 0, 2.4), "Weathered Journal",
		"Day 12. The river sings louder at night. Something glows beyond the old gate in the east.\n\nDay 13. Left supplies here. If you find this, the woods will provide — gather what you need, and craft an axe at the cottage across the bridge.")


func _build_ruins() -> void:
	var ru := Node3D.new()
	ru.name = "Ruins"
	var c := Vector3(28.5, 0, -22.5)
	c.y = height_at(c.x, c.z)
	ru.position = c
	root.add_child(ru)
	var bricks := _struct_mat("stone_bricks", 96.0, true)
	var walls := [
		[Vector3(-3.5, 0, -2.5), Vector3(4.0, 2.4, 0.6), 0.0],
		[Vector3(0.5, 0, -2.6), Vector3(2.2, 1.3, 0.6), 0.0],
		[Vector3(-5.4, 0, 0.0), Vector3(0.6, 1.8, 4.2), 0.0],
		[Vector3(3.8, 0, 0.8), Vector3(0.6, 0.9, 3.0), 8.0],
		[Vector3(-2.0, 0, 3.0), Vector3(2.8, 0.7, 0.6), -5.0],
	]
	var i := 0
	for w in walls:
		var p: Vector3 = w[0]
		var s: Vector3 = w[1]
		var gy := height_at(c.x + p.x, c.z + p.z) - c.y
		_box(ru, "Wall%d" % i, s, Vector3(p.x, gy + s.y * 0.5 - 0.1, p.z), Vector3(0, w[2], 0), bricks)
		i += 1
	_prop(ru, "ruin_pillar", Vector3(-1.0, 0, 0.2), 0.0, true, 0.4, true)
	_prop(ru, "ruin_pillar_broken", Vector3(2.0, 0, -0.5), 0.0, false, 0.4, true)
	_prop(ru, "ruin_pillar", Vector3(1.6, 0, 2.6), 0.0, true, 0.4, true)
	_prop(ru, "ruin_pillar_broken", Vector3(-3.6, 0, 1.8), 0.0, false, 0.4, true)
	_prop(ru, "pebbles", Vector3(0.5, 0, 1.2), 0.0)
	_prop(ru, "mushrooms", Vector3(-4.6, 0, 2.6), 0.0)
	_sign(ru, Vector3(0.2, 0, 1.0), "Carved Stone",
		"The letters are worn almost smooth:\n\n\"...WHERE THE VERDANT WILDS END, THE WHISPERING VALE BEGINS. SEEK THE GATE WHEN THE LANTERNS WAKE...\"")


func _build_landmarks() -> void:
	# spawn signpost
	var spawn_sign := _sign(root, Vector3(2.6, 0, 1.4), "Crossroads Sign",
		"WEST — Old Camp\nNORTH — Ridge Lookout\nEAST — Bridge & Wayfarer's Rest\nSOUTH — The Low Woods")
	_prop(root, "signpost", spawn_sign.position, 0.0, false, 0.15)
	_prop(root, "boulder_b", Vector3(-4.5, 0, -0.5), 0.0, false, 0.9)
	# lookout on the plateau edge
	var look := Vector3(-23.0, 0, -25.0)
	_prop(root, "lantern_post", look + Vector3(1.6, 0, 0.6), 0.0)
	var ll := NightLight.new()
	ll.position = look + Vector3(1.85, height_at(look.x + 1.6, look.z + 0.6) + 1.45, 0.7)
	ll.light_color = Color(1.0, 0.78, 0.45)
	ll.omni_range = 4.5
	ll.max_energy = 1.3
	root.add_child(ll)
	_prop(root, "ruin_pillar_broken", look + Vector3(-2.0, 0, -1.0), 0.0, false, 0.4, true)
	_sign(root, look + Vector3(0.2, 0, 1.4), "Ridge Lookout",
		"From up here the whole valley opens: the river curling south, smoke from the cottage, and far to the east a stone gate swallowed by the hills.")
	# the mysterious path / gate to the next region (sealed in Phase 1)
	var gate := Node3D.new()
	gate.name = "EasternGate"
	gate.position = Vector3(40.0, height_at(40.0, -7.6), -7.6)
	root.add_child(gate)
	var gb := _struct_mat("stone_bricks", 96.0, true)
	_box(gate, "PillarL", Vector3(0.9, 3.6, 0.9), Vector3(0, 1.7, -2.0), Vector3.ZERO, gb)
	_box(gate, "PillarR", Vector3(0.9, 3.6, 0.9), Vector3(0, 1.7, 2.0), Vector3.ZERO, gb)
	_box(gate, "Lintel", Vector3(1.1, 0.7, 5.0), Vector3(0, 3.7, 0), Vector3.ZERO, gb, false)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.45, 0.9, 0.85)
	glow.emission_enabled = true
	glow.emission = Color(0.35, 0.95, 0.85)
	glow.emission_energy_multiplier = 1.4
	_box(gate, "RuneL", Vector3(0.95, 0.25, 0.25), Vector3(0, 2.3, -1.55), Vector3.ZERO, glow, false)
	_box(gate, "RuneR", Vector3(0.95, 0.25, 0.25), Vector3(0, 2.3, 1.55), Vector3.ZERO, glow, false)
	var barrier := StaticBody3D.new()
	barrier.name = "SealedBarrier"
	var bcs := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(0.4, 4.0, 3.2)
	bcs.shape = bsh
	bcs.position.y = 1.5
	barrier.add_child(bcs)
	gate.add_child(barrier)
	var gl := OmniLight3D.new()
	gl.light_color = Color(0.4, 1.0, 0.9)
	gl.omni_range = 5.0
	gl.light_energy = 1.0
	gl.position = Vector3(-0.8, 2.0, 0)
	gate.add_child(gl)
	_sign(root, Vector3(37.6, 0, -6.2), "Sealed Gate",
		"Ancient runes pulse with a cold light. The way east is sealed — for now.\n\n(The Whispering Vale arrives in a future update.)")


func _sign(parent: Node, pos: Vector3, title: String, body: String) -> ReadableSign:
	var s := ReadableSign.new()
	s.name = "Sign_" + title.replace(" ", "").replace("'", "")
	s.title = title
	s.body = body
	var wp := pos
	if parent != root:
		wp = (parent as Node3D).position + pos
	s.position = Vector3(pos.x, height_at(wp.x, wp.z) - (0.0 if parent == root else (parent as Node3D).position.y), pos.z)
	parent.add_child(s)
	return s


# =====================================================================  props
func _prop(parent: Node, id: String, pos: Vector3, wind := 0.0, occlude := false, collision_r := 0.0,
		shadows := true, height := 2.0) -> PixelProp:
	var p: PixelProp = PROP_SCENE.instantiate()
	p.prop_id = id
	p.wind = wind
	p.occlude = occlude
	p.collision_radius = collision_r
	p.collision_height = height
	p.cast_shadows = shadows
	var wp := pos
	var py := 0.0
	if parent != root and parent is Node3D:
		var pn := parent as Node3D
		wp = pn.global_position + pos if pn.is_inside_tree() else pn.position + pos
		py = pn.global_position.y if pn.is_inside_tree() else pn.position.y
	p.position = Vector3(pos.x, height_at(wp.x, wp.z) - py, pos.z)
	p.name = "%s_%d" % [id, _next_id(id)]
	parent.add_child(p)
	return p


func _next_id(kind: String) -> int:
	_node_counter[kind] = int(_node_counter.get(kind, 0)) + 1
	return _node_counter[kind]


func _free_spot(p: Vector2, r: float, path_clear := 1.6, river_clear := 1.6) -> bool:
	if p.x < X0 + 2 or p.x > X1 - 2 or p.y < Z0 + 2 or p.y > Z1 - 2:
		return false
	if river_dist(p.x, p.y) < RIVER_HALF + river_clear:
		return false
	if path_dist(p) < path_clear:
		return false
	for k in keepouts:
		if p.distance_to(k[0]) < k[1]:
			return false
	for q in placed:
		if p.distance_to(q[0]) < r + q[1]:
			return false
	if slope_at(p.x, p.y) > 0.9:
		return false
	return true


func _place_resources() -> void:
	var grp := Node3D.new()
	grp.name = "Resources"
	root.add_child(grp)
	var spots := {
		"branch_pile": [Vector2(4.5, 6.5), Vector2(-3.5, 7.0), Vector2(6.0, -3.0), Vector2(-7.5, 3.0), Vector2(-13, 18.5), Vector2(-20.5, 13.5), Vector2(3, 14), Vector2(18, 13)],
		"fiber_grass": [Vector2(-4.8, 1.0), Vector2(5.5, 9.0), Vector2(-1.5, 11.5), Vector2(8.0, 5.5), Vector2(-9.0, 7.0), Vector2(19.5, 15.0), Vector2(-12, -4)],
		"herb_plant": [Vector2(7.5, 8.0), Vector2(-6.5, 11.5), Vector2(8.6, -6.0), Vector2(17.5, -8.5), Vector2(-20.5, -21.0)],
		"stone_node": [Vector2(-8.5, -3.0), Vector2(-11.5, -8.0), Vector2(-13.0, -1.0), Vector2(-25.0, -18.0), Vector2(-19.0, -23.0), Vector2(31.5, -16.0), Vector2(23.5, -18.5)],
		"berry_bush": [Vector2(-14.0, 20.5), Vector2(-21.5, 19.0), Vector2(6.5, 16.0)],
		"log_large": [Vector2(-9.5, 15.5), Vector2(18.5, -5.5), Vector2(-15.0, 4.5)],
		"young_tree": [Vector2(20.0, 16.0), Vector2(31.5, 13.0), Vector2(-24.0, 8.0), Vector2(-6.0, 18.0), Vector2(33.0, 3.0)],
	}
	for kind in spots:
		var data: ResourceNodeData = load("res://data/world/resource_nodes/%s.tres" % kind)
		var i := 0
		for s in spots[kind]:
			var n: ResourceNode = RES_SCENE.instantiate()
			n.data = data
			n.persistent_id = "%s_%02d" % [kind, i]
			n.name = n.persistent_id
			n.position = Vector3(s.x, height_at(s.x, s.y), s.y)
			grp.add_child(n)
			placed.append([s, data.collision_radius + 0.6])
			i += 1


func _place_forest() -> void:
	var grp := Node3D.new()
	grp.name = "Vegetation"
	root.add_child(grp)
	var trees := ["tree_oak_round", "tree_oak_big", "tree_oak_tall", "tree_oak_round", "tree_oak_wide", "tree_tiered",
		"tree_branchy", "tree_oak_big", "tree_autumn", "tree_cypress", "tree_pine_tall", "tree_pine_small"]
	var conifers := ["tree_pine_tall", "tree_pine_small", "tree_pine_tall", "tree_cypress", "tree_oak_tall"]
	var attempts := 0
	var count := 0
	while attempts < 9000 and count < 210:
		attempts += 1
		var p := Vector2(rng.randf_range(X0 + 2, X1 - 2), rng.randf_range(Z0 + 2, Z1 - 2))
		var f := _forest_mask(p.x, p.y)
		var on_plateau := plateau_factor(p.x, p.y)
		if rng.randf() > f * 1.15 + 0.04:
			continue
		if on_plateau > 0.05 and on_plateau < 0.98:
			continue  # keep cliff edges clear
		if not _free_spot(p, 1.25, 2.4, 2.2):
			continue
		var id: String = trees[rng.randi() % trees.size()]
		if (p.y < -24 or p.x < -28 or on_plateau > 0.5) and rng.randf() < 0.75:
			id = conifers[rng.randi() % conifers.size()]
		elif river_dist(p.x, p.y) < RIVER_HALF + 5.0 and rng.randf() < 0.6:
			id = "tree_willow"  # willows lean over the river banks
		var t := _prop(grp, id, Vector3(p.x, 0, p.y), 0.035, true, 0.34, true, 3.0)
		var sc := rng.randf_range(0.82, 1.12)
		t.scale = Vector3(sc, sc, sc)
		placed.append([p, 1.25])
		count += 1
	# a few willows along the banks, crowns overhanging the water
	var willows := 0
	attempts = 0
	while attempts < 1500 and willows < 9:
		attempts += 1
		var z := rng.randf_range(Z0 + 4, Z1 - 4)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p := Vector2(river_x(z) + side * (RIVER_HALF + rng.randf_range(2.0, 3.2)), z)
		if not _free_spot(p, 2.0, 2.2, 1.9):
			continue
		var w := _prop(grp, "tree_willow", Vector3(p.x, 0, p.y), 0.035, true, 0.34, true, 3.0)
		var ws := rng.randf_range(0.9, 1.1)
		w.scale = Vector3(ws, ws, ws)
		placed.append([p, 2.0])
		willows += 1
	# understory
	var small := [["bush_a", 0.45, true], ["bush_b", 0.45, true], ["fern", 0.0, false], ["mushrooms", 0.0, false],
		["boulder_a", 0.95, true], ["boulder_b", 0.7, true], ["pebbles", 0.0, false], ["reeds", 0.0, false]]
	attempts = 0
	count = 0
	while attempts < 6000 and count < 150:
		attempts += 1
		var p := Vector2(rng.randf_range(X0 + 2, X1 - 2), rng.randf_range(Z0 + 2, Z1 - 2))
		var e: Array = small[rng.randi() % small.size()]
		var near_river := river_dist(p.x, p.y) < RIVER_HALF + 3.0
		if e[0] == "reeds" and not near_river:
			continue
		if e[0] != "reeds" and rng.randf() > _forest_mask(p.x, p.y) + 0.25:
			continue
		var clear := 0.6 if e[0] == "reeds" else 1.4
		if not _free_spot(p, 0.6 + e[1], 1.3, clear):
			continue
		var pr := _prop(grp, e[0], Vector3(p.x, 0, p.y), 0.04 if e[0] in ["bush_a", "bush_b", "fern", "reeds"] else 0.0,
			false, e[1], e[1] > 0.0, 1.2)
		if e[1] == 0.0:
			pr.visibility_range = 38.0
		placed.append([p, 0.6 + e[1]])
		count += 1
	# boulders framing the cliffs
	for k in 18:
		var ang := float(k) / 18.0 * TAU
		var p := PLATEAU_C + Vector2(cos(ang) * (PLATEAU_R.x + 1.6), sin(ang) * (PLATEAU_R.y + 1.6))
		if _free_spot(p, 0.9, 2.0, 2.0) and rng.randf() < 0.7:
			_prop(grp, ["boulder_a", "boulder_b"][k % 2], Vector3(p.x, 0, p.y), 0.0, false, 0.85, true, 1.2)
			placed.append([p, 1.0])


func _place_decor() -> void:
	# All decoration kinds share one atlas texture, so each 16 m chunk is a single
	# MultiMesh draw call (per-instance atlas rect in INSTANCE_CUSTOM). Grass and
	# flowers bend in grass_sprite.gdshader (wind + player); pebbles stay rigid.
	var grp := Node3D.new()
	grp.name = "Decor"
	root.add_child(grp)
	# id: [count, clump preference]  (0 = anywhere, 1 = only in dense meadow patches)
	var kinds := {
		"grass_sprout": [1400, 0.0], "grass_short": [1700, 0.2], "grass_fan": [1400, 0.4],
		"grass_tall": [700, 0.75], "grass_wide": [700, 0.5], "grass_lush": [700, 0.7],
		"grass_wisp": [450, 0.6], "grass_clover": [380, 0.2], "grass_clover_big": [220, 0.3],
		"grass_stones": [110, 0.3], "flower_white": [170, 0.5], "flower_yellow": [170, 0.5],
		"flower_red": [90, 0.6], "flower_pink": [90, 0.6], "meadow_1": [110, 0.85], "meadow_2": [90, 0.9],
		"pebbles": [120, 0.0],
	}
	var clump := FastNoiseLite.new()
	clump.seed = 4242
	clump.frequency = 0.09
	clump.fractal_octaves = 2
	var atlas := _build_decor_atlas(kinds.keys())
	var chunk := 16.0
	var buckets := {}
	# coarse grass density map (2 cells per metre) for footstep effects at runtime
	var mw := int((X1 - X0) * 2.0)
	var mh := int((Z1 - Z0) * 2.0)
	var density := PackedFloat32Array()
	density.resize(mw * mh)
	var blockers: Array = placed.filter(func(q: Array) -> bool: return float(q[1]) > 0.25)
	for id in kinds:
		var target: int = kinds[id][0]
		var pref: float = kinds[id][1]
		var n := 0
		var tries := 0
		while n < target and tries < target * 12:
			tries += 1
			var p := Vector2(rng.randf_range(X0 + 1, X1 - 1), rng.randf_range(Z0 + 1, Z1 - 1))
			if river_dist(p.x, p.y) < RIVER_HALF + 0.9 or path_dist(p) < 1.0:
				continue
			var pf := plateau_factor(p.x, p.y)
			if pf > 0.05 and pf < 0.98:
				continue
			if slope_at(p.x, p.y) > 0.9:
				continue
			# meadows: dense clumps of tall grass and flowers, sparse short grass between
			var c := clampf(clump.get_noise_2d(p.x, p.y) * 0.5 + 0.5, 0.0, 1.0)
			if rng.randf() > lerpf(0.55 + 0.45 * c, smoothstep(0.45, 0.7, c), pref):
				continue
			if (id.begins_with("flower") or id.begins_with("meadow")) and _forest_mask(p.x, p.y) > 0.65 and rng.randf() < 0.8:
				continue
			if _in_building(p) or _blocked(p, blockers):
				continue
			var key := Vector2i(int(floor(p.x / chunk)), int(floor(p.y / chunk)))
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append([id, p])
			if id != "pebbles":
				var mx := clampi(int((p.x - X0) * 2.0), 0, mw - 1)
				var mz := clampi(int((p.y - Z0) * 2.0), 0, mh - 1)
				for oz in range(-1, 2):
					for ox in range(-1, 2):
						var ix := clampi(mx + ox, 0, mw - 1)
						var iz := clampi(mz + oz, 0, mh - 1)
						density[iz * mw + ix] += 0.34 if (ox == 0 and oz == 0) else 0.12
			n += 1
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter("albedo_tex", atlas.texture)
	mat.set_shader_parameter("pad_px", float(DECOR_PAD))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset = Vector3(0, 0.5, 0)
	quad.material = mat
	ResourceSaver.save(quad, OUT_DIR + "decor_quad.res", ResourceSaver.FLAG_COMPRESS)
	quad = load(OUT_DIR + "decor_quad.res")
	for key in buckets:
		_make_decor_chunk(grp, buckets[key], key, atlas.rects, quad)
	var img := Image.create(mw, mh, false, Image.FORMAT_L8)
	for z in mh:
		for x in mw:
			img.set_pixel(x, z, Color(minf(density[z * mw + x], 1.0), 0, 0))
	img.set_meta("bounds", Rect2(X0, Z0, X1 - X0, Z1 - Z0))
	ResourceSaver.save(img, OUT_DIR + "grass_density.res", ResourceSaver.FLAG_COMPRESS)


## Ground-type map for footstep effects (2 cells per metre, RGBA8):
## r = dirt path, g = forest floor, b = sandy bank, a = water (terrain under the
## river surface, i.e. wadeable shallows). Meta: bounds, water_y, river centre line.
func _bake_surface() -> void:
	var mw := int((X1 - X0) * 2.0)
	var mh := int((Z1 - Z0) * 2.0)
	var img := Image.create(mw, mh, false, Image.FORMAT_RGBA8)
	for iz in mh:
		for ix in mw:
			var x := X0 + (ix + 0.5) * 0.5
			var z := Z0 + (iz + 0.5) * 0.5
			var c := _splat(x, z)
			var wet := 0.0
			if river_dist(x, z) < RIVER_HALF + 1.0:
				wet = clampf((WATER_Y - height_at(x, z)) / 0.08, 0.0, 1.0)
			img.set_pixel(ix, iz, Color(c.r, c.g, c.b, wet))
	var river := PackedVector2Array()
	var z := Z0 - 2.0
	while z <= Z1 + 2.0:
		river.append(Vector2(river_x(z), z))
		z += 1.0
	img.set_meta("bounds", Rect2(X0, Z0, X1 - X0, Z1 - Z0))
	img.set_meta("water_y", WATER_Y)
	img.set_meta("river", river)
	img.set_meta("river_half", RIVER_HALF)
	img.set_meta("bridge_z", BRIDGE_Z)
	ResourceSaver.save(img, OUT_DIR + "ground_surface.res", ResourceSaver.FLAG_COMPRESS)


func _in_building(p: Vector2) -> bool:
	# footprints of built structures (grass must not poke through floors)
	for r in [Rect2(20.8, 7.0, 9.2, 5.0), Rect2(-18.0, 16.5, 2.0, 2.0), Rect2(-21.0, 13.6, 3.0, 2.6)]:
		if r.has_point(p):
			return true
	return false


func _blocked(p: Vector2, blockers: Array) -> bool:
	for q in blockers:
		if p.distance_squared_to(q[0]) < pow(float(q[1]) * 0.8, 2.0):
			return true
	return false


func _build_decor_atlas(ids: Array, file := "decor_atlas", gap := 2) -> Dictionary:
	var imgs := []
	var w := 0
	var h := 0
	for id in ids:
		var img: Image = PixelProps.texture(id).get_image()
		img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		imgs.append(img)
		w += img.get_width() + gap
		h = maxi(h, img.get_height())
	var atlas := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rects := {}
	var x := 0
	for i in ids.size():
		var img: Image = imgs[i]
		atlas.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, 0))
		var info := PixelProps.info(ids[i])
		var ppm := float(info.get("pixels_per_meter", 48))
		rects[ids[i]] = {
			"uv": Rect2(float(x) / w, 0.0, float(img.get_width()) / w, float(img.get_height()) / h),
			"size_m": Vector2(img.get_width(), img.get_height()) / ppm,
			"anchor_m": Vector2(float(info.anchor[0]), float(info.anchor[1])) / ppm,
			"ppm": ppm,
		}
		x += img.get_width() + gap
	var tex := ImageTexture.create_from_image(atlas)
	ResourceSaver.save(tex, OUT_DIR + file + ".res")
	return {"texture": load(OUT_DIR + file + ".res"), "rects": rects}


func _make_decor_chunk(parent: Node, items: Array, key: Vector2i, rects: Dictionary, quad: QuadMesh) -> void:
	items.shuffle()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = items.size()
	for i in items.size():
		var id: String = items[i][0]
		var p: Vector2 = items[i][1]
		var r: Dictionary = rects[id]
		var sz: Vector2 = r.size_m
		var an: Vector2 = r.anchor_m
		var s := rng.randf_range(0.95, 1.3) if id != "pebbles" else rng.randf_range(0.8, 1.1)
		var flip := -1.0 if rng.randf() < 0.5 else 1.0
		var padded: float = sz.x + 2.0 * DECOR_PAD / float(r.ppm)
		var b := Basis.IDENTITY.scaled(Vector3(padded * s * flip, sz.y * s, 1.0))
		# quad is bottom-centred; shift so the sprite's ground anchor sits on the terrain
		var off := Vector3((sz.x * 0.5 - an.x) * s * flip, -(sz.y - an.y) * s, 0.0)
		mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, height_at(p.x, p.y) - 0.02, p.y) + off))
		var uv: Rect2 = r.uv
		mm.set_instance_custom_data(i, Color(uv.position.x, uv.position.y, uv.size.x, uv.size.y))
		# tint varies a little per tuft; alpha = sway phase (>= 2: rigid, for pebbles)
		var tint := Color(1, 1, 1)
		if id != "pebbles":
			var v := rng.randf_range(-1.0, 1.0)
			tint = Color(1.0 + 0.06 * v, 1.0 + 0.03 * v, 1.0 - 0.04 * v) * rng.randf_range(0.92, 1.06)
		tint.a = rng.randf() + (2.0 if id == "pebbles" else 0.0)
		mm.set_instance_color(i, tint)
	var mm_path := OUT_DIR + "decor_%d_%d.res" % [key.x, key.y]
	ResourceSaver.save(mm, mm_path, ResourceSaver.FLAG_COMPRESS)
	var mmi := DecorField.new()
	mmi.name = "Decor_%d_%d" % [key.x, key.y]
	mmi.multimesh = load(mm_path)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 58.0
	parent.add_child(mmi)


# =====================================================================  batching
## Replaces the individual vegetation PixelProps (placed above, so placement, AO
## and spacing logic stay simple) with ForestField MultiMesh chunks: per 24 m
## chunk one shadow-casting field (trees, bushes, boulders) and one small-detail
## field (ferns, reeds, mushrooms, pebbles) with a visibility range. Colliders are
## kept as plain shapes on one static body.
func _batch_vegetation() -> void:
	var grp := root.get_node("Vegetation")
	var props: Array = grp.get_children().filter(func(n: Node) -> bool: return n is PixelProp)
	var ids := {}
	for pp in props:
		ids[(pp as PixelProp).prop_id] = true
	# wide gaps: tree crowns lean a few texels sideways when they sway
	var atlas := _build_decor_atlas(ids.keys(), "vegetation_atlas", 8)
	var mat := ShaderMaterial.new()
	mat.shader = SPRITE_SHADER
	mat.set_shader_parameter("albedo_tex", atlas.texture)
	mat.set_shader_parameter("use_instance_uv", true)
	mat.set_shader_parameter("use_instance_params", true)
	mat.set_shader_parameter("light_wrap", 0.6)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset = Vector3(0, 0.5, 0)
	quad.material = mat
	ResourceSaver.save(quad, OUT_DIR + "vegetation_quad.res", ResourceSaver.FLAG_COMPRESS)
	quad = load(OUT_DIR + "vegetation_quad.res")
	var bodies := StaticBody3D.new()
	bodies.name = "VegetationBodies"
	bodies.collision_layer = 1
	bodies.collision_mask = 0
	grp.add_child(bodies)
	var shapes := {}
	var chunk := 24.0
	var buckets := {}
	for n in props:
		var pp := n as PixelProp
		var p := pp.global_position if pp.is_inside_tree() else pp.position
		var key := [int(floor(p.x / chunk)), int(floor(p.z / chunk)), 1 if pp.cast_shadows else 0]
		var k := "%d_%d_%d" % key
		if not buckets.has(k):
			buckets[k] = []
		buckets[k].append(pp)
		if pp.collision_radius > 0.0:
			var sk := "%.2f_%.2f" % [pp.collision_radius, pp.collision_height]
			if not shapes.has(sk):
				var cyl := CylinderShape3D.new()
				cyl.radius = pp.collision_radius
				cyl.height = pp.collision_height
				shapes[sk] = cyl
			var cs := CollisionShape3D.new()
			cs.shape = shapes[sk]
			cs.position = p + Vector3(0, pp.collision_height * 0.5, 0)
			bodies.add_child(cs)
	var n_inst := 0
	for k in buckets:
		var items: Array = buckets[k]
		var casters := String(k).ends_with("_1")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = items.size()
		var ff := ForestField.new()
		var range_end := 0.0
		for i in items.size():
			var pp := items[i] as PixelProp
			var p := pp.position
			var r: Dictionary = atlas.rects[pp.prop_id]
			var sz: Vector2 = r.size_m
			var an: Vector2 = r.anchor_m
			var sc := pp.scale.x
			# same placement as PixelProps.configure: the sprite's anchor texel on the ground
			var b := Basis.IDENTITY.scaled(Vector3(sz.x * sc, sz.y * sc, 1.0))
			var off := Vector3((sz.x * 0.5 - an.x) * sc, -(sz.y - an.y) * sc, 0.0)
			mm.set_instance_transform(i, Transform3D(b, p + off))
			var uv: Rect2 = r.uv
			mm.set_instance_custom_data(i, Color(uv.position.x, uv.position.y, uv.size.x, uv.size.y))
			var info := PixelProps.info(pp.prop_id)
			var sway := float(info.get("sway_px", 0.0))
			var wind := 0.0 if sway > 0.0 else pp.wind
			mm.set_instance_color(i, Color(sway * 0.5, wind * 10.0, 1.0 if pp.occlude else 0.0,
				float(info.get("albedo", 1.0))))
			range_end = maxf(range_end, pp.visibility_range)
			if pp.prop_id.begins_with("tree_"):
				ff.tree_bases.append(p)
				ff.tree_scales.append(sc)
				ff.tree_ids.append(pp.prop_id)
		var path := OUT_DIR + "vegetation_%s.res" % k
		ResourceSaver.save(mm, path, ResourceSaver.FLAG_COMPRESS)
		ff.name = "Forest_%s" % k
		ff.multimesh = load(path)
		ff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casters else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not casters and range_end > 0.0:
			ff.visibility_range_end = range_end
			ff.visibility_range_end_margin = 2.0
		grp.add_child(ff)
		n_inst += items.size()
	for pp in props:
		grp.remove_child(pp)
		pp.free()
	print("build_region: vegetation %d sprites -> %d fields, %d colliders" % [n_inst, buckets.size(), bodies.get_child_count()])


## Merges the plain box meshes of each structure (cottage, bridge, ruins, ...) into
## one mesh per material: the structure shader maps textures in world space, so a
## merged mesh looks identical and costs one draw per material instead of one per
## plank. Colliders move to a single static body per structure.
func _merge_structures() -> void:
	var merged := 0
	var draws := 0
	for g in root.get_children():
		if not (g is Node3D) or g == _terrain_mi or g.name in ["Terrain", "Vegetation", "Decor", "Backdrop", "Resources"]:
			continue
		var by_mat := {}
		for n in g.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not (mi.mesh is BoxMesh) or mi.get_script() != null or mi.material_override == null:
				continue
			var ok := true
			for c in mi.get_children():
				if c.name != "Col":
					ok = false
			if not ok:
				continue
			var key := mi.material_override.get_instance_id()
			if not by_mat.has(key):
				by_mat[key] = []
			by_mat[key].append(mi)
		if by_mat.is_empty():
			continue
		var g3 := g as Node3D
		var inv := g3.global_transform.affine_inverse() if g3.is_inside_tree() else Transform3D.IDENTITY
		var body := StaticBody3D.new()
		body.name = "MergedCollision"
		var i := 0
		for key in by_mat:
			var list: Array = by_mat[key]
			if list.size() < 2:
				continue
			var st := SurfaceTool.new()
			for mi in list:
				var rel: Transform3D = inv * (mi as MeshInstance3D).global_transform
				st.append_from((mi as MeshInstance3D).mesh, 0, rel)
				for c in (mi as Node).get_children():
					for cs in c.get_children():
						var shape := cs as CollisionShape3D
						var dup := CollisionShape3D.new()
						dup.shape = shape.shape
						dup.transform = inv * shape.global_transform
						body.add_child(dup)
			var mesh := st.commit()
			var path := OUT_DIR + "struct_%s_%d.res" % [String(g.name).to_snake_case(), i]
			ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
			var out := MeshInstance3D.new()
			out.name = "Merged_%d" % i
			out.mesh = load(path)
			out.material_override = (list[0] as MeshInstance3D).material_override
			g.add_child(out)
			for mi in list:
				(mi as Node).get_parent().remove_child(mi)
				(mi as Node).free()
			merged += list.size()
			draws += 1
			i += 1
		if body.get_child_count() > 0:
			g.add_child(body)
		else:
			body.free()
	print("build_region: structures merged %d boxes into %d meshes" % [merged, draws])


# =====================================================================  backdrop
## Scenery beyond the walkable map: a coarse terrain ring (same terrain material,
## overlapping the playable mesh's edge so no seam can open) and a forest of
## MultiMesh tree cards. No collision, no shadows cast; fog and depth of field
## soften it into distance.
func _backdrop_forest(x: float, z: float) -> float:
	return clampf(noise2(x * 0.33 + 11.0, z * 0.37 - 5.0) * 0.7 + 0.42, 0.0, 1.0)


func _build_backdrop() -> void:
	var grp := Node3D.new()
	grp.name = "Backdrop"
	root.add_child(grp)
	# ---- trees (placed first: their crowns shade the ground below)
	var trees := ["tree_oak_round", "tree_oak_big", "tree_oak_tall", "tree_oak_wide", "tree_tiered",
		"tree_branchy", "tree_autumn", "tree_pine_tall", "tree_pine_small", "tree_cypress"]
	var conifers := ["tree_pine_tall", "tree_pine_small", "tree_pine_tall", "tree_cypress"]
	var atlas := _build_decor_atlas(trees, "backdrop_atlas")
	var chunk := 24.0
	var buckets := {}
	var shade: Array = []
	var cell := 2.8
	var gz := RZ0 + 1.0
	while gz < Z1:
		var gx := RX0 + 1.0
		while gx < RX1 - 1.0:
			var p := Vector2(gx + rng.randf_range(-1.2, 1.2), gz + rng.randf_range(-1.2, 1.2))
			gx += cell
			if outside_dist(p.x, p.y) < 1.2 or p.y > Z1:
				continue   # nothing south of the map: it would stand between camera and player
			if river_dist(p.x, p.y) < RIVER_HALF + 2.5:
				continue
			if rng.randf() > _backdrop_forest(p.x, p.y) * 1.1:
				continue
			var id: String = trees[rng.randi() % trees.size()]
			if (p.y < -30.0 or p.x < -40.0) and rng.randf() < 0.65:
				id = conifers[rng.randi() % conifers.size()]
			var key := Vector2i(int(floor(p.x / chunk)), int(floor(p.y / chunk)))
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append([id, p])
			shade.append(p)
		gz += cell
	var mat := ShaderMaterial.new()
	mat.shader = SPRITE_SHADER
	mat.set_shader_parameter("albedo_tex", atlas.texture)
	mat.set_shader_parameter("use_instance_uv", true)
	mat.set_shader_parameter("light_wrap", 0.6)
	var albedo := float(PixelProps.info("tree_oak_round").get("albedo", 1.0))
	mat.set_shader_parameter("tint", Color(albedo, albedo, albedo, 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset = Vector3(0, 0.5, 0)
	quad.material = mat
	ResourceSaver.save(quad, OUT_DIR + "backdrop_quad.res", ResourceSaver.FLAG_COMPRESS)
	quad = load(OUT_DIR + "backdrop_quad.res")
	var n_trees := 0
	for key in buckets:
		var items: Array = buckets[key]
		# back-to-front order inside a chunk is irrelevant (alpha scissor, depth tested)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = items.size()
		for i in items.size():
			var id: String = items[i][0]
			var p: Vector2 = items[i][1]
			var r: Dictionary = atlas.rects[id]
			var sz: Vector2 = r.size_m
			var an: Vector2 = r.anchor_m
			var sc := rng.randf_range(0.9, 1.35)
			var flip := -1.0 if rng.randf() < 0.5 else 1.0
			var b := Basis.IDENTITY.scaled(Vector3(sz.x * sc * flip, sz.y * sc, 1.0))
			var off := Vector3((sz.x * 0.5 - an.x) * sc * flip, -(sz.y - an.y) * sc, 0.0)
			mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, world_height(p.x, p.y) - 0.05, p.y) + off))
			var uv: Rect2 = r.uv
			mm.set_instance_custom_data(i, Color(uv.position.x, uv.position.y, uv.size.x, uv.size.y))
		var path := OUT_DIR + "backdrop_trees_%d_%d.res" % [key.x, key.y]
		ResourceSaver.save(mm, path, ResourceSaver.FLAG_COMPRESS)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Trees_%d_%d" % [key.x, key.y]
		mmi.multimesh = load(path)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grp.add_child(mmi)
		n_trees += items.size()
	# ---- terrain ring
	var bx := int((RX1 - RX0) / RSTEP) + 1
	var bz := int((RZ1 - RZ0) / RSTEP) + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(bx * bz)
	normals.resize(bx * bz)
	colors.resize(bx * bz)
	uvs.resize(bx * bz)
	var sgrid := {}
	for p in shade:
		var k := Vector2i(int(floor(p.x / RSTEP)), int(floor(p.y / RSTEP)))
		sgrid[k] = int(sgrid.get(k, 0)) + 1
	for iz in bz:
		for ix in bx:
			var x := RX0 + ix * RSTEP
			var z := RZ0 + iz * RSTEP
			var i := iz * bx + ix
			var inside := x >= X0 and x <= X1 and z >= Z0 and z <= Z1
			var on_edge := inside and (is_equal_approx(x, X0) or is_equal_approx(x, X1) or is_equal_approx(z, Z0) or is_equal_approx(z, Z1))
			var h := world_height(x, z)
			if inside and not on_edge:
				h -= 0.2   # overlap band tucked under the playable terrain
			verts[i] = Vector3(x, h, z)
			var e := 1.0
			normals[i] = Vector3(world_height(x - e, z) - world_height(x + e, z), 2.0 * e,
				world_height(x, z - e) - world_height(x, z + e)).normalized()
			# splat: the map's own near the border, then mostly forest floor + clearings
			var d := outside_dist(x, z)
			var near := _splat(clampf(x, X0, X1), clampf(z, Z0, Z1))
			var far := Color(0, smoothstep(0.45, 0.7, _backdrop_forest(x, z)), 0, 0)
			var rd := river_dist(x, z)
			far.b = 1.0 - smoothstep(RIVER_HALF + 1.0, RIVER_HALF + 2.2, rd)
			far.g *= 1.0 - far.b
			far.a = (1.0 - far.g) * smoothstep(0.55, 0.75, noise2(x * 0.5, z * 0.5 + 9.0))
			colors[i] = near.lerp(far, smoothstep(0.0, 6.0, d))
			# baked occlusion: darker under the backdrop canopy
			var cnt := 0
			for oz in range(-1, 2):
				for ox in range(-1, 2):
					cnt += int(sgrid.get(Vector2i(int(floor(x / RSTEP)) + ox, int(floor(z / RSTEP)) + oz), 0))
			uvs[i] = Vector2(clampf(1.0 - cnt * 0.3, 0.45, 1.0), 0.0)
	var idx := PackedInt32Array()
	for iz in bz - 1:
		for ix in bx - 1:
			var x0 := RX0 + ix * RSTEP
			var z0 := RZ0 + iz * RSTEP
			# skip cells well inside the playable terrain (keep a one-cell overlap band)
			if x0 >= X0 + RSTEP and x0 + RSTEP <= X1 - RSTEP and z0 >= Z0 + RSTEP and z0 + RSTEP <= Z1 - RSTEP:
				continue
			var a := iz * bx + ix
			var b := a + 1
			var c := a + bx
			var d2 := c + 1
			idx.append_array([a, b, c, b, d2, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _terrain_mat)
	ResourceSaver.save(mesh, OUT_DIR + "backdrop_terrain.res", ResourceSaver.FLAG_COMPRESS)
	var mi := MeshInstance3D.new()
	mi.name = "BackdropTerrain"
	mi.mesh = load(OUT_DIR + "backdrop_terrain.res")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grp.add_child(mi)
	print("build_region: backdrop %d trees in %d chunks, ring %dx%d" % [n_trees, buckets.size(), bx, bz])


# =====================================================================  audio + markers
func _build_audio() -> void:
	var grp := Node3D.new()
	grp.name = "Ambience"
	root.add_child(grp)
	for z in [-26.0, -10.0, 6.0, 22.0]:
		var e := AmbientEmitter.new()
		e.name = "River_%d" % int(z)
		e.stream_path = "res://assets/audio/ambience/river_loop.wav"
		e.position = Vector3(river_x(z), 0.0, z)
		e.unit_size = 4.0
		e.max_distance = 22.0
		e.volume_db = -6.0
		grp.add_child(e)
	for p in [Vector3(-26, 2, 6), Vector3(0, 2, 26), Vector3(30, 2, -28)]:
		var f := AmbientEmitter.new()
		f.name = "Forest_%d" % int(p.x)
		f.stream_path = "res://assets/audio/ambience/forest_loop.wav"
		f.position = p
		f.unit_size = 14.0
		f.max_distance = 60.0
		f.volume_db = -8.0
		grp.add_child(f)


func _build_markers() -> void:
	var m := Node3D.new()
	m.name = "Markers"
	root.add_child(m)
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = Vector3(0.5, height_at(0.5, 4.5) + 0.1, 4.5)
	m.add_child(spawn)
	var cams := [Vector3(-14, 0, 12), Vector3(11.8, 0, -1), Vector3(24, 0, 6), Vector3(26, 0, -18), Vector3(-18, 0, -20)]
	for i in cams.size():
		var c := Marker3D.new()
		c.name = "MenuCam%d" % i
		var p: Vector3 = cams[i]
		c.position = Vector3(p.x, height_at(p.x, p.z), p.z)
		m.add_child(c)


func _build_bounds() -> void:
	var b := StaticBody3D.new()
	b.name = "WorldBounds"
	root.add_child(b)
	var walls := [
		[Vector3(X0 + 3.0, 2, 0), Vector3(1, 12, Z1 - Z0)], [Vector3(X1 - 1.0, 2, 0), Vector3(1, 12, Z1 - Z0)],
		[Vector3((X0 + X1) * 0.5, 2, Z0 + 3.0), Vector3(X1 - X0, 12, 1)], [Vector3((X0 + X1) * 0.5, 2, Z1 - 2.5), Vector3(X1 - X0, 12, 1)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = w[1]
		cs.shape = sh
		cs.position = w[0]
		b.add_child(cs)
