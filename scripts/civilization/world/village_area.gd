class_name VillageArea
extends Node3D
## Willowbrook, built at runtime from data/phase4/village_willowbrook.json: ground,
## streets, river, fields, buildings with real doors into separate interior spaces,
## props and lights, plus one waypoint graph (AStar3D) per area for villagers.
##
## Like the Old Mine it sits far from the forest region and is reached through a
## road transition, so the player keeps all their state. Every area (the street and
## each interior) has its own origin and camera bounds; `area_at(p)` tells which one
## contains a point.
##
## Rendering: buildings and furniture go through MeshBatch (one draw call per
## material), repeated sprites through one MultiMesh per prop type, grass tufts
## through DecorField (follows the vegetation density setting).

signal built

const DOOR_W := 1.4
const DOOR_H := 2.3
const WALL_T := 0.3
const LANE_SAMPLE := 3.0
const RIVER_Y := -0.42
const RIVER_W := 9.0
const GRASS_IDS := ["grass_a", "grass_b", "grass_short", "grass_clover", "grass_lush"]
const FLOWER_IDS := ["flowers_white", "flowers_yellow", "flowers_purple", "flowers_red", "flower_pink"]

var data: Dictionary = {}
var origin := Vector3.ZERO
## area id -> {"origin": Vector3, "size": Vector2, "anchors": {id: Vector3}, "hidden": Array}
var areas: Dictionary = {}
var nav: Dictionary = {}               # area id -> AStar3D
var _anchor_area: Dictionary = {}      # anchor id -> area id
var _anchor_node: Dictionary = {}      # anchor id -> AStar point id
var doors: Array[CivInteractable] = []
var interactables: Array[CivInteractable] = []
var river_zone: FishingZone
var event_nodes: Dictionary = {}       # event id -> Array[Node3D]
var night_lights: Array[OmniLight3D] = []
var _blades: Node3D
var _batch := MeshBatch.new()
var _props: Dictionary = {}            # prop id -> [[pos, scale]]
var _decor: Dictionary = {}            # prop id -> [[pos, scale]] (density-scaled)
var is_built := false


func _ready() -> void:
	add_to_group(&"village")
	CivData.ensure()
	data = CivData.village
	if data.is_empty():
		push_error("VillageArea: no layout data")
		return
	origin = _v3(data.get("origin", [300, 0, 0]))
	_build()


static func _v3(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() == 3 else Vector3.ZERO


## Local (x, z) in an area -> world position on the floor.
func at(area: String, x: float, z: float, y := 0.0) -> Vector3:
	var o: Vector3 = areas[area].origin
	return o + Vector3(x, y, z)


# ================================================================== queries
func area_at(p: Vector3) -> String:
	for id in areas:
		var a: Dictionary = areas[id]
		var o: Vector3 = a.origin
		var s: Vector2 = a.size
		var m := 6.0 if id == "village" else 1.5
		if p.x > o.x - m and p.x < o.x + s.x + m and p.z > o.z - m and p.z < o.z + s.y + m and p.y > o.y - 8.0 and p.y < o.y + 20.0:
			return id
	return ""


func is_interior(p: Vector3) -> bool:
	var a := area_at(p)
	return a != "" and a != "village"


func anchor(id: String) -> Vector3:
	var area: String = _anchor_area.get(id, "")
	if area == "":
		return Vector3.INF
	return areas[area].anchors[id]


func anchor_area(id: String) -> String:
	return _anchor_area.get(id, "")


func is_hidden_anchor(id: String) -> bool:
	var area: String = _anchor_area.get(id, "")
	return area != "" and (areas[area].hidden as Array).has(id)


func camera_bounds(area: String) -> Rect2:
	var a: Dictionary = areas.get(area, {})
	if a.is_empty():
		return Rect2()
	var o: Vector3 = a.origin
	var s: Vector2 = a.size
	if area == "village":
		return Rect2(o.x + 6.0, o.z + 4.0, s.x - 12.0, s.y - 8.0)
	# rooms are small: the camera follows the player but never shows past the walls
	var mx := minf(3.0, s.x * 0.5 - 0.25)
	var mz := minf(2.5, s.y * 0.5 - 0.25)
	return Rect2(o.x + mx, o.z + mz, s.x - mx * 2.0, s.y - mz * 2.0)


func door_for(area: String) -> Dictionary:
	for d in data.get("doors", []):
		if str(d.area) == area:
			return d
	return {}


## Waypoint path inside one area from a point to an anchor (world positions).
func find_path(area: String, from: Vector3, to_anchor: String) -> PackedVector3Array:
	var g: AStar3D = nav.get(area)
	var out := PackedVector3Array()
	if g == null or not _anchor_node.has(to_anchor):
		return out
	var a := g.get_closest_point(from)
	var b: int = _anchor_node[to_anchor]
	if a < 0:
		return out
	out = g.get_point_path(a, b)
	return out


func arrival_point() -> Vector3:
	var a: Array = data.get("arrival", [5, 40])
	return at("village", float(a[0]), float(a[1]), 0.05)


# ================================================================== build
func _build() -> void:
	areas["village"] = {"origin": origin, "size": Vector2(data.size[0], data.size[1]), "anchors": {}, "hidden": []}
	var adef: Dictionary = data.get("areas", {})
	for id in adef:
		var a: Dictionary = adef[id]
		if id != "village":
			areas[id] = {"origin": _v3(a.get("origin")), "size": Vector2(a.size[0], a.size[1]), "anchors": {},
				"hidden": a.get("hidden", [])}
		else:
			areas[id].hidden = a.get("hidden", [])
		for k in a.get("anchors", {}):
			var p: Array = a.anchors[k]
			areas[id].anchors[k] = at(id, float(p[0]), float(p[1]))
			_anchor_area[k] = id
	_build_ground()
	_build_lanes()
	_build_river()
	_build_fields()
	for b in data.get("buildings", []):
		_build_building(b)
	for o in data.get("objects", []):
		_build_object(o)
	_build_decor()
	_build_bounds()
	for id in adef:
		if id != "village":
			_build_interior(id, adef[id])
	_batch.commit(self, "Village")
	_commit_props()
	_build_nav()
	_build_doors()
	is_built = true
	built.emit()


func _m(id: String, tint := Color.WHITE) -> ShaderMaterial:
	return MeshBatch.mat(id, tint)


func _body(name_: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name_
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	return b


func _box_shape(body: StaticBody3D, center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.position = center
	cs.rotation.y = yaw
	body.add_child(cs)


func _prop(id: String, p: Vector3, sc := 1.0, decor := false) -> void:
	if not PixelProps.has(id):
		return
	var dict := _decor if decor else _props
	if not dict.has(id):
		dict[id] = []
	dict[id].append([p, sc])


# ------------------------------------------------------------------ ground
func _build_ground() -> void:
	var s: Vector2 = areas.village.size
	# grass north and south of the river (the river channel itself stays open)
	var rz := float(data.get("river_z", 58.0))
	var body := _body("Ground")
	for span: Vector2 in [Vector2(-25.0, rz), Vector2(rz + RIVER_W, s.y + 25.0)]:
		var cz := (span.x + span.y) * 0.5
		var dz := span.y - span.x
		var c := origin + Vector3(s.x * 0.5, 0.0, cz)
		_batch.plane(_m("terrain/grass"), c, Vector2(s.x + 70.0, dz))
		_box_shape(body, c + Vector3(0, -0.5, 0), Vector3(s.x + 70.0, 1.0, dz))
	# a ring of forest past the edges so the camera never sees the end of the world
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var trees := ["tree_oak_round", "tree_pine_tall", "tree_oak_tall", "tree_cypress", "tree_oak_wide", "tree_pine_small"]
	for i in 70:
		var side := i % 3
		var p: Vector3
		if side == 0:
			p = Vector3(rng.randf_range(-12.0, s.x + 12.0), 0, rng.randf_range(-12.0, -1.5))
		elif side == 1:
			p = Vector3(rng.randf_range(-12.0, -1.5), 0, rng.randf_range(0.0, 34.0) if rng.randf() < 0.5 else rng.randf_range(46.0, 56.0))
		else:
			p = Vector3(rng.randf_range(s.x + 1.5, s.x + 12.0), 0, rng.randf_range(0.0, 56.0))
		_prop(trees[rng.randi_range(0, trees.size() - 1)], origin + p, rng.randf_range(0.9, 1.2))


func _build_lanes() -> void:
	for lane in data.get("lanes", []):
		var pts: Array = lane.pts
		var w := float(lane.get("w", 3.0))
		var m := _m("cobble") if str(lane.get("kind")) == "cobble" else _m("terrain/dirt_path")
		var y := 0.012 if str(lane.get("kind")) == "cobble" else 0.008
		for i in pts.size() - 1:
			var a := Vector3(float(pts[i][0]), 0, float(pts[i][1]))
			var b := Vector3(float(pts[i + 1][0]), 0, float(pts[i + 1][1]))
			var d := b - a
			var yaw := atan2(d.x, d.z)
			var basis := Basis(Vector3.UP, yaw)
			_batch.box(m, origin + (a + b) * 0.5 + Vector3(0, y - 0.01, 0), Vector3(w, 0.02, d.length() + w * 0.5), basis, false)
	for pz in data.get("plazas", []):
		var r: Array = pz.rect
		_batch.box(_m("cobble"), origin + Vector3(float(r[0]) + float(r[2]) * 0.5, 0.005, float(r[1]) + float(r[3]) * 0.5),
			Vector3(float(r[2]), 0.02, float(r[3])), Basis.IDENTITY, false)


func _build_river() -> void:
	var rz := float(data.get("river_z", 58.0))
	var s: Vector2 = areas.village.size
	var x0 := -40.0
	var x1 := s.x + 40.0
	var width := RIVER_W
	# bank: a sloped strip of riverbank texture down to the water
	_batch.box(_m("terrain/riverbank"), origin + Vector3((x0 + x1) * 0.5, -0.25, rz + 0.6), Vector3(x1 - x0, 0.5, 1.6),
		Basis(Vector3.RIGHT, deg_to_rad(18.0)), false)
	_batch.box(_m("terrain/riverbank"), origin + Vector3((x0 + x1) * 0.5, -1.2, rz + width * 0.5), Vector3(x1 - x0, 0.3, width), Basis.IDENTITY, false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 8
	var cols := 24
	for zi in rows:
		for xi in cols:
			var quad := [[xi, zi], [xi + 1, zi], [xi + 1, zi + 1], [xi, zi], [xi + 1, zi + 1], [xi, zi + 1]]
			for q in quad:
				var x := lerpf(x0, x1, float(q[0]) / cols)
				var z := rz + 0.3 + (width - 0.3) * float(q[1]) / rows
				var t := clampf(minf(float(q[1]), float(rows - q[1])) / (rows * 0.5), 0.0, 1.0)
				st.set_color(Color(t, clampf(t * 1.4, 0.0, 1.0), 0))
				st.set_uv(Vector2(x * 0.12, (z - rz) * 0.12))
				st.set_normal(Vector3.UP)
				st.add_vertex(origin + Vector3(x, RIVER_Y, z))
	var wmi := MeshInstance3D.new()
	wmi.name = "River"
	wmi.mesh = st.commit()
	var wm := ShaderMaterial.new()
	wm.shader = SurfaceFeatures.WATER_SHADER
	wm.set_shader_parameter(&"flow_speed", 0.45)
	wmi.material_override = wm
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wmi)
	river_zone = FishingZone.new()
	river_zone.name = "RiverFishing"
	river_zone.def = load("res://data/fishing_zones/river.tres") as FishingZoneDefinition
	add_child(river_zone)
	river_zone.global_position = origin + Vector3((x0 + x1) * 0.5, RIVER_Y, rz + width * 0.5)
	river_zone.surface_y = origin.y + RIVER_Y
	river_zone.add_box(river_zone.global_position + Vector3(0, -0.4, 0.3), Vector3(x1 - x0, 1.2, width - 0.4))
	# dock
	var dk: Dictionary = data.get("dock", {})
	if dk.has("rect"):
		var r: Array = dk.rect
		var c := origin + Vector3(float(r[0]) + float(r[2]) * 0.5, 0.12, float(r[1]) + float(r[3]) * 0.5)
		_batch.box(_m("planks"), c, Vector3(float(r[2]), 0.16, float(r[3])))
		for dx in [-1.0, 1.0]:
			for dz in [-0.4, 0.4]:
				_batch.box(_m("timber_beam"), c + Vector3(dx * (float(r[2]) * 0.5 - 0.15), -0.5, dz * float(r[3])), Vector3(0.22, 1.2, 0.22))
		var body := _body("Dock")
		_box_shape(body, c + Vector3(0, -0.04, 0), Vector3(float(r[2]), 0.24, float(r[3])))


func _build_fields() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var crop_props := {"wheat": "grass_tall", "carrot": "grass_sprout", "potato": "fern", "medicinal_herb": "herb_plant"}
	for f in data.get("fields", []):
		var r: Array = f.rect
		var c := origin + Vector3(float(r[0]) + float(r[2]) * 0.5, 0.02, float(r[1]) + float(r[3]) * 0.5)
		_batch.box(_m("soil"), c, Vector3(float(r[2]), 0.06, float(r[3])), Basis.IDENTITY, false)
		var pid: String = crop_props.get(str(f.get("crop", "")), "grass_sprout")
		var z := float(r[1]) + 0.6
		while z < float(r[1]) + float(r[3]) - 0.3:
			var x := float(r[0]) + 0.5
			while x < float(r[0]) + float(r[2]) - 0.3:
				_prop(pid, origin + Vector3(x + rng.randf_range(-0.1, 0.1), 0.05, z), rng.randf_range(0.8, 1.0), true)
				x += 0.9
			z += 1.1


# ------------------------------------------------------------------ buildings
func _build_building(b: Dictionary) -> void:
	var r: Array = b.rect
	var x0 := float(r[0])
	var z0 := float(r[1])
	var w := float(r[2])
	var d := float(r[3])
	var h := float(b.get("h", 3.2))
	var o := origin
	var walls := _m(str(b.get("walls", "plaster")))
	var trim := _m(str(b.get("trim", "timber_beam")))
	var rt: Array = b.get("roof_tint", [1, 1, 1])
	var roof := _m(str(b.get("roof", "roof_shingles")), Color(float(rt[0]), float(rt[1]), float(rt[2])))
	var stone := _m("stone_bricks")
	var cx := x0 + w * 0.5
	var fz := z0 + d   # front (south) face
	# plinth
	_batch.box(stone, o + Vector3(cx, 0.2, z0 + d * 0.5), Vector3(w + 0.3, 0.4, d + 0.3))
	# back and side walls
	_batch.box(walls, o + Vector3(cx, h * 0.5, z0 + WALL_T * 0.5), Vector3(w, h, WALL_T))
	_batch.box(walls, o + Vector3(x0 + WALL_T * 0.5, h * 0.5, z0 + d * 0.5), Vector3(WALL_T, h, d))
	_batch.box(walls, o + Vector3(x0 + w - WALL_T * 0.5, h * 0.5, z0 + d * 0.5), Vector3(WALL_T, h, d))
	# front wall with a door opening
	var dx := float(b.get("door_x", cx))
	var lw := dx - DOOR_W * 0.5 - x0
	var rw := x0 + w - (dx + DOOR_W * 0.5)
	var fzc := fz - WALL_T * 0.5
	_batch.box(walls, o + Vector3(x0 + lw * 0.5, h * 0.5, fzc), Vector3(lw, h, WALL_T))
	_batch.box(walls, o + Vector3(x0 + w - rw * 0.5, h * 0.5, fzc), Vector3(rw, h, WALL_T))
	_batch.box(walls, o + Vector3(dx, (h + DOOR_H) * 0.5, fzc), Vector3(DOOR_W, h - DOOR_H, WALL_T))
	# door: a recessed plank panel with a frame
	_batch.box(_m("planks", Color(0.62, 0.5, 0.42)), o + Vector3(dx, DOOR_H * 0.5, fz - WALL_T * 0.6), Vector3(DOOR_W, DOOR_H, 0.08))
	for sx in [-1.0, 1.0]:
		_batch.box(trim, o + Vector3(dx + sx * (DOOR_W * 0.5 + 0.08), DOOR_H * 0.5, fz + 0.02), Vector3(0.16, DOOR_H, 0.14))
	_batch.box(trim, o + Vector3(dx, DOOR_H + 0.08, fz + 0.02), Vector3(DOOR_W + 0.32, 0.16, 0.14))
	_batch.box(stone, o + Vector3(dx, 0.08, fz + 0.45), Vector3(DOOR_W + 0.4, 0.16, 0.6))
	# timber frame: corner posts, top beam, mid rail on plaster walls
	for px in [x0 + 0.12, x0 + w - 0.12]:
		for pz in [z0 + 0.12, fz - 0.12]:
			_batch.box(trim, o + Vector3(px, h * 0.5, pz), Vector3(0.36, h, 0.36))
	_batch.box(trim, o + Vector3(cx, h - 0.1, fz + 0.03), Vector3(w + 0.1, 0.22, 0.12))
	if str(b.get("walls")) == "plaster":
		_batch.box(trim, o + Vector3(cx, h * 0.48, fz + 0.03), Vector3(w, 0.14, 0.1))
		for i in int(w / 2.6):
			var bx := x0 + 1.3 + i * 2.6
			if absf(bx - dx) > 1.4:
				_batch.box(trim, o + Vector3(bx, h * 0.5, fz + 0.03), Vector3(0.14, h, 0.1))
	# windows either side of the door
	var glass := _m("iron_plate", Color(0.22, 0.27, 0.36))
	for wx in [x0 + lw * 0.5, x0 + w - rw * 0.5]:
		if (wx - x0 > 1.2 and x0 + w - wx > 1.2) and absf(wx - dx) > 1.8:
			_batch.box(glass, o + Vector3(wx, h * 0.55, fz + 0.01), Vector3(1.1, 0.9, 0.06))
			_batch.box(trim, o + Vector3(wx, h * 0.55 - 0.5, fz + 0.06), Vector3(1.4, 0.12, 0.2))
			_batch.box(trim, o + Vector3(wx, h * 0.55 + 0.5, fz + 0.04), Vector3(1.3, 0.1, 0.12))
			_batch.box(trim, o + Vector3(wx, h * 0.55, fz + 0.04), Vector3(0.08, 0.9, 0.1))
			_prop(FLOWER_IDS[int(wx) % FLOWER_IDS.size()], o + Vector3(wx, 0.0, fz + 0.45), 0.8, true)
	# gable roof (ridge east-west) with gable ends and overhang
	var rise := d * 0.42 + 0.4
	var half := d * 0.5 + 0.5
	var ang := atan2(rise, d * 0.5)
	var slab_len := half / cos(ang)
	for side in [-1.0, 1.0]:
		var basis := Basis(Vector3.RIGHT, side * ang)
		var c := o + Vector3(cx, h + rise * 0.5 + 0.05, z0 + d * 0.5 + side * half * 0.5)
		_batch.box(roof, c, Vector3(w + 0.8, 0.18, slab_len), basis)
	_batch.box(trim, o + Vector3(cx, h + rise + 0.08, z0 + d * 0.5), Vector3(w + 0.9, 0.2, 0.24))
	for gx in [x0 + 0.02, x0 + w - 0.02]:
		_batch.tri(walls, o + Vector3(gx, h, z0), o + Vector3(gx, h, fz), o + Vector3(gx, h + rise, z0 + d * 0.5))
	if bool(b.get("chimney", false)):
		_batch.box(stone, o + Vector3(x0 + w * 0.78, h + rise * 0.9, z0 + d * 0.35), Vector3(0.8, rise * 1.2, 0.8))
	# awning over the front
	var aw := str(b.get("awning", ""))
	if aw != "":
		var am := _m("awning_" + aw)
		var ab := Basis(Vector3.RIGHT, deg_to_rad(28.0))
		_batch.box(am, o + Vector3(cx, DOOR_H + 0.55, fz + 0.6), Vector3(w * 0.8, 0.08, 1.45), ab)
		for sx in [-1.0, 1.0]:
			_batch.box(trim, o + Vector3(cx + sx * w * 0.38, DOOR_H + 0.15, fz + 0.95), Vector3(0.06, 0.06, 0.9), Basis(Vector3.RIGHT, deg_to_rad(-30.0)))
	if bool(b.get("banner", false)):
		for sx in [-1.0, 1.0]:
			_batch.box(_m("banner_guild"), o + Vector3(dx + sx * 1.6, DOOR_H * 0.75, fz + 0.06), Vector3(0.8, 1.6, 0.04))
	# hanging sign
	var sign := str(b.get("sign", ""))
	if sign != "":
		var sx := dx + DOOR_W * 0.5 + 0.9
		_batch.box(trim, o + Vector3(sx, DOOR_H + 0.35, fz + 0.45), Vector3(0.08, 0.08, 0.9))
		_batch.box(_m("planks", Color(0.85, 0.7, 0.55)), o + Vector3(sx, DOOR_H - 0.05, fz + 0.75), Vector3(1.5, 0.55, 0.07))
		var lbl := Label3D.new()
		lbl.text = sign
		lbl.font_size = 40
		lbl.pixel_size = 0.0068
		lbl.outline_size = 10
		lbl.modulate = Color(0.98, 0.92, 0.78)
		lbl.outline_modulate = Color(0.22, 0.12, 0.06)
		lbl.width = 210
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		lbl.position = o + Vector3(sx, DOOR_H - 0.05, fz + 0.8)
		lbl.shaded = false
		add_child(lbl)
	var body := _body("B_%s" % b.id)
	_box_shape(body, o + Vector3(cx, h * 0.5, z0 + d * 0.5), Vector3(w + 0.2, h, d + 0.2))
	# lit windows at night (warm emissive sprite would cost a texture; a small light is enough)
	if b.has("interior"):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.48)
		l.omni_range = 4.5
		l.light_energy = 0.9
		l.position = o + Vector3(dx, 2.2, fz + 1.2)
		l.visible = false
		add_child(l)
		night_lights.append(l)


# ------------------------------------------------------------------ objects
func _build_object(ob: Dictionary) -> void:
	var p := origin + Vector3(float(ob.at[0]), 0.0, float(ob.at[1]))
	var trim := _m("timber_beam")
	var stone := _m("stone_bricks")
	var planks := _m("planks")
	match str(ob.kind):
		"well":
			for i in 8:
				var a := i * TAU / 8.0
				_batch.box(stone, p + Vector3(cos(a) * 0.95, 0.4, sin(a) * 0.95), Vector3(0.8, 0.8, 0.35), Basis(Vector3.UP, -a + PI * 0.5))
			_batch.plane(_m("cave_water"), p + Vector3(0, 0.55, 0), Vector2(1.6, 1.6))
			for sx in [-1.0, 1.0]:
				_batch.box(trim, p + Vector3(sx * 0.95, 1.2, 0), Vector3(0.16, 2.4, 0.16))
			_batch.box(trim, p + Vector3(0, 2.0, 0), Vector3(2.1, 0.12, 0.12))
			for side in [-1.0, 1.0]:
				_batch.box(_m("roof_shingles", Color(0.7, 0.5, 0.4)), p + Vector3(0, 2.5, side * 0.45), Vector3(2.5, 0.1, 1.2), Basis(Vector3.RIGHT, side * deg_to_rad(35.0)))
			_batch.box(_m("planks", Color(0.7, 0.55, 0.4)), p + Vector3(0.2, 1.5, 0), Vector3(0.3, 0.35, 0.3))
			var body := _body("Well")
			_box_shape(body, p + Vector3(0, 0.6, 0), Vector3(2.2, 1.2, 2.2))
		"noticeboard":
			for sx in [-1.0, 1.0]:
				_batch.box(trim, p + Vector3(sx * 0.9, 1.0, 0), Vector3(0.14, 2.0, 0.14))
			_batch.box(_m("notice"), p + Vector3(0, 1.35, 0.02), Vector3(1.7, 1.1, 0.06))
			_batch.box(_m("roof_shingles", Color(0.7, 0.5, 0.4)), p + Vector3(0, 2.05, 0.1), Vector3(2.2, 0.08, 0.6), Basis(Vector3.RIGHT, deg_to_rad(-20.0)))
			var body := _body("Noticeboard")
			_box_shape(body, p + Vector3(0, 1.0, 0), Vector3(2.0, 2.0, 0.3))
			_add_interactable("noticeboard", "", "Read", "Noticeboard", p + Vector3(0, 0, 1.0), 1.2)
		"stall":
			var awn := _m("awning_" + str(ob.get("color", "red")))
			for sx in [-1.0, 1.0]:
				for sz in [-0.6, 0.6]:
					_batch.box(trim, p + Vector3(sx * 1.2, 1.1, sz), Vector3(0.12, 2.2, 0.12))
			_batch.box(planks, p + Vector3(0, 0.85, -0.2), Vector3(2.5, 0.12, 1.0))
			_batch.box(planks, p + Vector3(0, 0.45, -0.2), Vector3(2.4, 0.8, 0.9))
			_batch.box(awn, p + Vector3(0, 2.25, 0.1), Vector3(2.8, 0.08, 1.8), Basis(Vector3.RIGHT, deg_to_rad(16.0)))
			for g in ob.get("goods", []):
				_prop(str(g), p + Vector3(randf_range(-0.8, 0.8), 0.9, -0.3), 0.7)
			var body := _body("Stall")
			_box_shape(body, p + Vector3(0, 0.5, -0.2), Vector3(2.5, 1.0, 1.0))
		"anvil_yard":
			var iron := _m("iron_plate", Color(0.55, 0.55, 0.6))
			_batch.box(_m("planks", Color(0.6, 0.45, 0.35)), p + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6))
			_batch.box(iron, p + Vector3(0, 0.72, 0), Vector3(0.9, 0.24, 0.36))
			_batch.box(iron, p + Vector3(0.5, 0.74, 0), Vector3(0.3, 0.14, 0.2))
			_prop("barrel", p + Vector3(0.9, 0, -0.6))
			var body := _body("Anvil")
			_box_shape(body, p + Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.7))
		"windmill":
			for i in 5:
				var wdt := 3.2 - i * 0.35
				_batch.box(stone if i < 2 else _m("plaster"), p + Vector3(0, 0.8 + i * 1.6, 0), Vector3(wdt, 1.6, wdt))
			var top := p + Vector3(0, 8.8, 0)
			var rm := _m("roof_shingles", Color(0.8, 0.5, 0.4))
			var cs := [Vector3(-1.6, 0, -1.6), Vector3(1.6, 0, -1.6), Vector3(1.6, 0, 1.6), Vector3(-1.6, 0, 1.6)]
			for i in 4:
				_batch.tri(rm, top + cs[i], top + cs[(i + 1) % 4], top + Vector3(0, 2.6, 0))
			_blades = Node3D.new()
			_blades.name = "WindmillBlades"
			_blades.position = p + Vector3(0, 7.6, 1.6)
			add_child(_blades)
			var bm := MeshBatch.new()
			for i in 4:
				var bb := Basis(Vector3.BACK, i * PI * 0.5)
				bm.box(_m("linen"), bb * Vector3(0, 2.6, 0.05), Vector3(0.9, 4.4, 0.06), bb)
				bm.box(trim, bb * Vector3(0, 2.6, 0), Vector3(0.14, 5.2, 0.14), bb)
			bm.commit(_blades, "Blades")
			var body := _body("Windmill")
			_box_shape(body, p + Vector3(0, 3.0, 0), Vector3(3.2, 6.0, 3.2))
		"arch":
			for sz in [-2.6, 2.6]:
				_batch.box(trim, p + Vector3(0, 1.8, sz), Vector3(0.3, 3.6, 0.3))
				_batch.box(stone, p + Vector3(0, 0.3, sz), Vector3(0.6, 0.6, 0.6))
			_batch.box(trim, p + Vector3(0, 3.55, 0), Vector3(0.36, 0.3, 6.0))
			_batch.box(_m("planks", Color(0.85, 0.7, 0.55)), p + Vector3(0.05, 3.0, 0), Vector3(0.08, 0.6, 2.8))
			var lbl := Label3D.new()
			lbl.text = str(ob.get("label", "Willowbrook"))
			lbl.font_size = 46
			lbl.pixel_size = 0.008
			lbl.outline_size = 10
			lbl.modulate = Color(0.98, 0.92, 0.78)
			lbl.outline_modulate = Color(0.22, 0.12, 0.06)
			lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			lbl.shaded = false
			lbl.position = p + Vector3(0.3, 3.0, 0)
			add_child(lbl)
			var body := _body("Arch")
			for sz in [-2.6, 2.6]:
				_box_shape(body, p + Vector3(0, 1.0, sz), Vector3(0.6, 2.0, 0.6))
		"bench":
			_batch.box(planks, p + Vector3(0, 0.45, 0), Vector3(1.6, 0.1, 0.5))
			for sx in [-0.65, 0.65]:
				_batch.box(trim, p + Vector3(sx, 0.22, 0), Vector3(0.12, 0.44, 0.44))
		"wagon":
			var root := _event_node(str(ob.get("event", "")), "Wagon")
			var bm := MeshBatch.new()
			bm.box(_m("planks", Color(0.75, 0.55, 0.4)), p + Vector3(0, 0.9, 0), Vector3(2.6, 0.9, 1.5))
			bm.box(_m("linen", Color(0.85, 0.6, 0.85)), p + Vector3(0, 1.85, 0), Vector3(2.4, 1.0, 1.6))
			for sx in [-0.9, 0.9]:
				for sz in [-0.8, 0.8]:
					bm.box(trim, p + Vector3(sx, 0.4, sz), Vector3(0.7, 0.7, 0.12))
			bm.commit(root, "Wagon")
			_prop_node(root, "crate", p + Vector3(1.6, 0, 0.5))
			_prop_node(root, "barrel", p + Vector3(-1.6, 0, 0.6))
		"stage":
			var root := _event_node(str(ob.get("event", "")), "Stage")
			var bm := MeshBatch.new()
			bm.box(planks, p + Vector3(0, 0.25, 0), Vector3(5.0, 0.5, 2.4))
			for sx in [-2.4, 2.4]:
				bm.box(trim, p + Vector3(sx, 1.6, -1.0), Vector3(0.14, 3.2, 0.14))
			bm.box(trim, p + Vector3(0, 3.1, -1.0), Vector3(5.0, 0.1, 0.1))
			var cols := [Color(0.85, 0.3, 0.25), Color(0.95, 0.8, 0.35), Color(0.35, 0.6, 0.85), Color(0.45, 0.75, 0.4)]
			for i in 12:
				var x := -2.3 + i * 0.42
				var sag := 0.25 * sin(PI * float(i) / 11.0)
				bm.tri(_m("linen", cols[i % 4]), p + Vector3(x, 3.05 - sag, -0.95), p + Vector3(x + 0.36, 3.05 - sag, -0.95),
					p + Vector3(x + 0.18, 2.7 - sag, -0.95))
			bm.commit(root, "Stage")
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.75, 0.45)
			l.omni_range = 7.0
			l.light_energy = 1.4
			l.position = p + Vector3(0, 2.6, 0.5)
			root.add_child(l)


func _event_node(event_id: String, name_: String) -> Node3D:
	var n := Node3D.new()
	n.name = name_
	n.visible = false
	add_child(n)
	if not event_nodes.has(event_id):
		event_nodes[event_id] = []
	event_nodes[event_id].append(n)
	return n


func _prop_node(parent: Node3D, id: String, p: Vector3) -> void:
	var pp := PixelProp.new()
	pp.prop_id = id
	parent.add_child(pp)
	pp.global_position = p


func set_active_events(ids: Array) -> void:
	for ev in event_nodes:
		for n in event_nodes[ev]:
			(n as Node3D).visible = ids.has(ev)


func set_night(on: bool) -> void:
	for l in night_lights:
		l.visible = on


func _process(delta: float) -> void:
	if _blades and _blades.is_visible_in_tree():
		_blades.rotate_z(-delta * 0.35)


# ------------------------------------------------------------------ decor
func _build_decor() -> void:
	var dec: Dictionary = data.get("decor", {})
	for l in dec.get("lanterns", []):
		var p := origin + Vector3(float(l[0]), 0, float(l[1]))
		_prop("lantern_post", p)
	var li := 0
	for l in dec.get("lanterns", []):
		if li % 2 == 0:
			var lt := OmniLight3D.new()
			lt.light_color = Color(1.0, 0.76, 0.45)
			lt.omni_range = 6.0
			lt.light_energy = 1.1
			lt.position = origin + Vector3(float(l[0]), 2.1, float(l[1]))
			lt.visible = false
			add_child(lt)
			night_lights.append(lt)
		li += 1
	for b in dec.get("barrels", []):
		_prop("barrel", origin + Vector3(float(b[0]), 0, float(b[1])))
	for c in dec.get("crates", []):
		_prop("crate", origin + Vector3(float(c[0]), 0, float(c[1])))
	var tbody := _body("Trees")
	for t in dec.get("trees", []):
		var p := origin + Vector3(float(t[0]), 0, float(t[1]))
		_prop(str(t[2]), p)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.45
		cyl.height = 2.0
		cs.shape = cyl
		cs.position = p + Vector3(0, 1.0, 0)
		tbody.add_child(cs)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for f in dec.get("flowers", []):
		for i in 3:
			_prop(FLOWER_IDS[rng.randi_range(0, FLOWER_IDS.size() - 1)],
				origin + Vector3(float(f[0]) + rng.randf_range(-0.7, 0.7), 0, float(f[1]) + rng.randf_range(-0.25, 0.25)), 0.85, true)
	var fbody := _body("Fences")
	for fe in dec.get("fences", []):
		var a := Vector3(float(fe[0]), 0, float(fe[1]))
		var b := Vector3(float(fe[2]), 0, float(fe[3]))
		var dd := b - a
		var n := maxi(int(dd.length() / 1.6), 1)
		var basis := Basis(Vector3.UP, atan2(dd.x, dd.z))
		for i in n + 1:
			_batch.box(_m("timber_beam"), origin + a + dd * (float(i) / n) + Vector3(0, 0.5, 0), Vector3(0.14, 1.0, 0.14))
		for y in [0.4, 0.8]:
			_batch.box(_m("planks"), origin + (a + b) * 0.5 + Vector3(0, y, 0), Vector3(0.06, 0.12, dd.length()), basis)
		_box_shape(fbody, origin + (a + b) * 0.5 + Vector3(0, 0.5, 0), Vector3(0.2, 1.0, dd.length()), atan2(dd.x, dd.z))
	# grass tufts on open ground (not on streets, plaza, fields or under buildings)
	var s: Vector2 = areas.village.size
	var n_tufts := 900
	for i in n_tufts:
		var x := rng.randf_range(0.5, s.x - 0.5)
		var z := rng.randf_range(0.5, float(data.get("river_z", 58.0)) - 0.6)
		if _blocked(x, z):
			continue
		_prop(GRASS_IDS[rng.randi_range(0, GRASS_IDS.size() - 1)], origin + Vector3(x, 0, z), rng.randf_range(0.7, 1.05), true)


## True where decoration must not grow (lanes, plaza, fields, building footprints).
func _blocked(x: float, z: float) -> bool:
	for lane in data.get("lanes", []):
		var pts: Array = lane.pts
		var w := float(lane.get("w", 3.0)) * 0.5 + 0.4
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			if Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b).distance_to(Vector2(x, z)) < w:
				return true
	for pz in data.get("plazas", []):
		var r: Array = pz.rect
		if Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).grow(0.4).has_point(Vector2(x, z)):
			return true
	for f in data.get("fields", []):
		var r: Array = f.rect
		if Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).grow(0.3).has_point(Vector2(x, z)):
			return true
	for b in data.get("buildings", []):
		var r: Array = b.rect
		if Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).grow(0.6).has_point(Vector2(x, z)):
			return true
	for ob in data.get("objects", []):
		if Vector2(float(ob.at[0]), float(ob.at[1])).distance_to(Vector2(x, z)) < 2.2:
			return true
	return false


func _commit_props() -> void:
	for pass_ in [[_props, false], [_decor, true]]:
		var dict: Dictionary = pass_[0]
		for id in dict:
			var list: Array = dict[id]
			var info := PixelProps.info(id)
			var ppm := float(info.get("pixels_per_meter", 48))
			var w := float(info.size[0]) / ppm
			var h := float(info.size[1]) / ppm
			var ax := float(info.anchor[0]) / ppm
			var ay := float(info.anchor[1]) / ppm
			var tree: bool = String(id).begins_with("tree_")
			var quad := QuadMesh.new()
			quad.size = Vector2(w, h)
			quad.center_offset = Vector3(w * 0.5 - ax, ay - h * 0.5, 0.0)
			quad.material = PixelProps.material_for(id, 0.05 if id.begins_with("grass") or id.begins_with("flower") else 0.0,
				tree, 1.4 if id == "lantern_post" else 0.0)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = quad
			mm.instance_count = list.size()
			for i in list.size():
				var sc := float(list[i][1])
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, 1.0)), list[i][0]))
			var mmi: MultiMeshInstance3D = DecorField.new() if pass_[1] else MultiMeshInstance3D.new()
			mmi.name = "Props_%s" % id
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pass_[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
	_props.clear()
	_decor.clear()


## Invisible walls: the river bank (except the dock) and the village edges; the
## west edge is open only through the arch, which is where you leave.
func _build_bounds() -> void:
	var s: Vector2 = areas.village.size
	var rz := float(data.get("river_z", 58.0))
	var body := _body("Bounds")
	var dk: Array = data.get("dock", {}).get("rect", [41.5, 55.5, 3, 6])
	var dx0 := float(dk[0])
	var dx1 := float(dk[0]) + float(dk[2])
	_box_shape(body, origin + Vector3(dx0 * 0.5, 1.5, rz + 0.2), Vector3(dx0 + 2.0, 3.0, 0.4))
	_box_shape(body, origin + Vector3((dx1 + s.x) * 0.5, 1.5, rz + 0.2), Vector3(s.x - dx1 + 2.0, 3.0, 0.4))
	_box_shape(body, origin + Vector3((dx0 + dx1) * 0.5, 1.5, float(dk[1]) + float(dk[3]) + 0.3), Vector3(dx1 - dx0 + 1.0, 3.0, 0.4))
	for x in [dx0 - 0.15, dx1 + 0.15]:
		_box_shape(body, origin + Vector3(x, 1.5, rz + (float(dk[1]) + float(dk[3]) - rz) * 0.5), Vector3(0.3, 3.0, float(dk[1]) + float(dk[3]) - rz + 0.6))
	_box_shape(body, origin + Vector3(s.x * 0.5, 1.5, -0.5), Vector3(s.x + 2.0, 3.0, 1.0))
	_box_shape(body, origin + Vector3(s.x + 0.5, 1.5, s.y * 0.5), Vector3(1.0, 3.0, s.y))
	# west edge: closed except for the road corridor out to the forest (outside the arch)
	var road: Dictionary = data.get("road", {})
	var rz0 := float(road.get("z0", 37.5))
	var rz1 := float(road.get("z1", 42.5))
	var rx0 := float(road.get("x0", -9.0))
	_box_shape(body, origin + Vector3(0.3, 1.5, rz0 * 0.5), Vector3(1.0, 3.0, rz0))
	_box_shape(body, origin + Vector3(0.3, 1.5, (rz1 + s.y) * 0.5), Vector3(1.0, 3.0, s.y - rz1))
	for zz in [rz0 - 0.2, rz1 + 0.2]:
		_box_shape(body, origin + Vector3(rx0 * 0.5, 1.5, zz), Vector3(-rx0 + 1.0, 3.0, 0.4))
	_box_shape(body, origin + Vector3(rx0 - 0.3, 1.5, (rz0 + rz1) * 0.5), Vector3(0.6, 3.0, rz1 - rz0 + 1.0))
	# the road out is lined with trees so the corridor reads as a forest path
	for i in 5:
		_prop("tree_pine_tall" if i % 2 == 0 else "tree_oak_round", origin + Vector3(rx0 + 1.0 + i * 1.9, 0, rz0 - 1.4), 1.0)
		_prop("tree_oak_tall" if i % 2 == 0 else "tree_pine_small", origin + Vector3(rx0 + 1.6 + i * 1.9, 0, rz1 + 1.4), 1.0)
	var ex: Array = road.get("exit", [-7.4, 40])
	_add_interactable("leave_village", "", "Travel to", "the Verdant Wilds", origin + Vector3(float(ex[0]), 0, float(ex[1])), 1.6)
	_prop("signpost", origin + Vector3(float(ex[0]) + 0.4, 0, float(ex[1]) - 1.6))


# ------------------------------------------------------------------ interiors
func _build_interior(id: String, a: Dictionary) -> void:
	var o: Vector3 = areas[id].origin
	var s: Vector2 = areas[id].size
	var walls := _m(str(a.get("walls", "plaster")))
	var floor_m := _m(str(a.get("floor", "floorboards")))
	var trim := _m("timber_beam")
	var h := 3.0
	_batch.box(floor_m, o + Vector3(s.x * 0.5, -0.1, s.y * 0.5), Vector3(s.x, 0.2, s.y), Basis.IDENTITY, false)
	# dark void below / around so the room floats in shadow, not in grass
	_batch.box(_m("cave_floor", Color(0.25, 0.22, 0.2)), o + Vector3(s.x * 0.5, -0.4, s.y * 0.5), Vector3(s.x + 16.0, 0.2, s.y + 16.0), Basis.IDENTITY, false)
	# backdrop behind the back wall: the camera never sees sky over a roofless room
	_batch.box(_m("cave_floor", Color(0.12, 0.1, 0.09)), o + Vector3(s.x * 0.5, 4.0, -3.0), Vector3(s.x + 30.0, 10.0, 0.4), Basis.IDENTITY, false)
	_batch.box(_m("cave_floor", Color(0.12, 0.1, 0.09)), o + Vector3(-9.0, 4.0, s.y * 0.5), Vector3(0.4, 10.0, s.y + 16.0), Basis.IDENTITY, false)
	_batch.box(_m("cave_floor", Color(0.12, 0.1, 0.09)), o + Vector3(s.x + 9.0, 4.0, s.y * 0.5), Vector3(0.4, 10.0, s.y + 16.0), Basis.IDENTITY, false)
	var din: Array = a.anchors.get(str(door_for(id).get("inside", "")), [s.x * 0.5, s.y - 1.0])
	var dx := float(din[0])
	_batch.box(walls, o + Vector3(s.x * 0.5, h * 0.5, -WALL_T * 0.5), Vector3(s.x + WALL_T * 2.0, h, WALL_T), Basis.IDENTITY, true, 1.0)
	_batch.box(walls, o + Vector3(-WALL_T * 0.5, h * 0.5, s.y * 0.5), Vector3(WALL_T, h, s.y), Basis.IDENTITY, true, 1.0)
	_batch.box(walls, o + Vector3(s.x + WALL_T * 0.5, h * 0.5, s.y * 0.5), Vector3(WALL_T, h, s.y), Basis.IDENTITY, true, 1.0)
	var lw := dx - DOOR_W * 0.5
	var rw := s.x - (dx + DOOR_W * 0.5)
	var fz := s.y + WALL_T * 0.5
	_batch.box(walls, o + Vector3(lw * 0.5, h * 0.5, fz), Vector3(lw, h, WALL_T), Basis.IDENTITY, true, 1.0)
	_batch.box(walls, o + Vector3(s.x - rw * 0.5, h * 0.5, fz), Vector3(rw, h, WALL_T), Basis.IDENTITY, true, 1.0)
	_batch.box(walls, o + Vector3(dx, (h + DOOR_H) * 0.5, fz), Vector3(DOOR_W, h - DOOR_H, WALL_T), Basis.IDENTITY, true, 1.0)
	_batch.box(_m("planks", Color(0.5, 0.4, 0.34)), o + Vector3(dx, DOOR_H * 0.5, fz + 0.1), Vector3(DOOR_W, DOOR_H, 0.08), Basis.IDENTITY, true, 1.0)
	for bx in range(0, int(s.x) + 1, 4):
		_batch.box(trim, o + Vector3(clampf(bx, 0.15, s.x - 0.15), h * 0.5, 0.05), Vector3(0.3, h, 0.2), Basis.IDENTITY, true, 1.0)
	var body := _body("Room_%s" % id)
	_box_shape(body, o + Vector3(s.x * 0.5, -0.1, s.y * 0.5), Vector3(s.x, 0.2, s.y))
	_box_shape(body, o + Vector3(s.x * 0.5, h * 0.5, -WALL_T * 0.5), Vector3(s.x, h, WALL_T))
	_box_shape(body, o + Vector3(-WALL_T * 0.5, h * 0.5, s.y * 0.5), Vector3(WALL_T, h, s.y))
	_box_shape(body, o + Vector3(s.x + WALL_T * 0.5, h * 0.5, s.y * 0.5), Vector3(WALL_T, h, s.y))
	_box_shape(body, o + Vector3(lw * 0.5, h * 0.5, fz), Vector3(lw, h, WALL_T))
	_box_shape(body, o + Vector3(s.x - rw * 0.5, h * 0.5, fz), Vector3(rw, h, WALL_T))
	_box_shape(body, o + Vector3(dx, h * 0.5, fz + 0.4), Vector3(DOOR_W, h, 0.2))
	var warm := OmniLight3D.new()
	warm.light_color = Color(1.0, 0.82, 0.6)
	warm.omni_range = maxf(s.x, s.y) * 0.8
	warm.light_energy = 1.1
	warm.position = o + Vector3(s.x * 0.5, 2.6, s.y * 0.5)
	add_child(warm)
	for f in a.get("furniture", []):
		_furniture(id, body, str(f[0]), o + Vector3(float(f[1]), 0, float(f[2])), f)


func _furniture(area: String, body: StaticBody3D, kind: String, p: Vector3, f: Array) -> void:
	var planks := _m("planks")
	var trim := _m("timber_beam")
	match kind:
		"counter":
			var w := float(f[3])
			var d := float(f[4])
			_batch.box(_m("planks", Color(0.8, 0.62, 0.48)), p + Vector3(0, 0.5, 0), Vector3(w, 1.0, d))
			_batch.box(trim, p + Vector3(0, 1.05, 0), Vector3(w + 0.1, 0.1, d + 0.1))
			_box_shape(body, p + Vector3(0, 0.5, 0), Vector3(w, 1.0, d))
		"shelf", "rack":
			var w2 := float(f[3])
			var d2 := float(f[4])
			var hh := 2.2 if kind == "shelf" else 1.6
			_batch.box(planks, p + Vector3(0, hh * 0.5, 0), Vector3(w2, hh, d2))
			var cols := [Color(0.85, 0.4, 0.3), Color(0.5, 0.7, 0.4), Color(0.9, 0.8, 0.5), Color(0.5, 0.6, 0.8)]
			for i in int(d2 / 0.5):
				for lv in [0.7, 1.4]:
					if lv > hh - 0.3:
						continue
					_batch.box(_m("linen", cols[(i + int(lv * 10)) % 4]), p + Vector3(0.35 if p.x < 5 else -0.35, lv + 0.15, -d2 * 0.5 + 0.3 + i * 0.5), Vector3(0.25, 0.3, 0.3))
			_box_shape(body, p + Vector3(0, hh * 0.5, 0), Vector3(w2, hh, d2))
		"crate", "barrel":
			_prop(kind, p)
			_box_shape(body, p + Vector3(0, 0.4, 0), Vector3(0.8, 0.8, 0.8))
		"stairs":
			for i in 6:
				_batch.box(planks, p + Vector3(0, 0.2 + i * 0.4, 0.9 - i * 0.3), Vector3(1.2, 0.4, 0.3))
			_box_shape(body, p + Vector3(0, 1.0, 0.2), Vector3(1.2, 2.0, 1.6))
		"forge":
			_batch.box(_m("stone_bricks"), p + Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 1.4))
			_batch.box(_m("iron_plate", Color(1.6, 0.6, 0.25)), p + Vector3(0, 1.22, 0.1), Vector3(1.3, 0.06, 0.9))
			_batch.box(_m("stone_bricks"), p + Vector3(0, 2.2, -0.3), Vector3(1.0, 2.0, 0.8))
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.25)
			l.omni_range = 5.0
			l.light_energy = 1.8
			l.position = p + Vector3(0, 1.6, 0.6)
			add_child(l)
			_box_shape(body, p + Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 1.4))
		"anvil":
			var iron := _m("iron_plate", Color(0.55, 0.55, 0.6))
			_batch.box(_m("planks", Color(0.6, 0.45, 0.35)), p + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6))
			_batch.box(iron, p + Vector3(0, 0.72, 0), Vector3(0.9, 0.24, 0.36))
			_box_shape(body, p + Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.7))
		"table":
			_batch.box(planks, p + Vector3(0, 0.78, 0), Vector3(1.8, 0.1, 1.0))
			for sx in [-0.75, 0.75]:
				for sz in [-0.38, 0.38]:
					_batch.box(trim, p + Vector3(sx, 0.38, sz), Vector3(0.1, 0.76, 0.1))
			for sz in [-0.9, 0.9]:
				_batch.box(planks, p + Vector3(0, 0.42, sz), Vector3(1.6, 0.08, 0.36))
			_box_shape(body, p + Vector3(0, 0.4, 0), Vector3(1.8, 0.8, 1.0))
		"hearth":
			_batch.box(_m("stone_bricks"), p + Vector3(0, 1.2, 0), Vector3(1.6, 2.4, 1.0))
			_batch.box(_m("iron_plate", Color(1.7, 0.7, 0.3)), p + Vector3(-0.5, 0.45, 0), Vector3(0.1, 0.5, 0.7))
			var l2 := OmniLight3D.new()
			l2.light_color = Color(1.0, 0.6, 0.3)
			l2.omni_range = 6.0
			l2.light_energy = 1.6
			l2.position = p + Vector3(-1.0, 1.2, 0)
			add_child(l2)
			_box_shape(body, p + Vector3(0, 1.2, 0), Vector3(1.6, 2.4, 1.0))
		"bed":
			_batch.box(planks, p + Vector3(0, 0.25, 0), Vector3(1.3, 0.5, 2.1))
			_batch.box(_m("linen", Color(0.75, 0.82, 0.95)), p + Vector3(0, 0.55, 0.15), Vector3(1.2, 0.16, 1.7))
			_batch.box(_m("linen"), p + Vector3(0, 0.6, -0.8), Vector3(1.0, 0.2, 0.4))
			_box_shape(body, p + Vector3(0, 0.3, 0), Vector3(1.3, 0.6, 2.1))
		"rug":
			_batch.plane(_m("rug"), p + Vector3(0, 0.015, 0), Vector2(float(f[3]), float(f[4])))
		"banner":
			_batch.box(_m("banner_guild"), p + Vector3(0, 1.7, 0.02), Vector3(1.0, 2.0, 0.05))
		"contract_board":
			for sz in [-0.85, 0.85]:
				_batch.box(trim, p + Vector3(0, 1.0, sz), Vector3(0.12, 2.0, 0.12))
			_batch.box(_m("notice"), p + Vector3(-0.03, 1.4, 0), Vector3(0.06, 1.2, 1.7))
			_box_shape(body, p + Vector3(0, 1.0, 0), Vector3(0.3, 2.0, 1.8))
			_add_interactable("contract_board", area, "Read", "Contract Board", p + Vector3(-0.9, 0, 0), 1.1)


func _add_interactable(action: String, arg: String, verb: String, name_: String, p: Vector3, radius := 1.1) -> CivInteractable:
	var ci := CivInteractable.new()
	ci.action = action
	ci.arg = arg
	ci.prompt_verb = verb
	ci.display_name = name_
	ci.radius = radius
	ci.name = "I_%s_%s" % [action, arg]
	add_child(ci)
	ci.global_position = p
	interactables.append(ci)
	return ci


func _build_doors() -> void:
	for d in data.get("doors", []):
		var area := str(d.area)
		var loc: Dictionary = CivData.settlements.get(&"willowbrook").locations.get(area, {}) if CivData.settlements.has(&"willowbrook") else {}
		var nm := str(loc.get("name", area))
		var out_p := anchor(str(d.outside)) + Vector3(0, 0, -0.5)
		doors.append(_add_interactable("enter", area, "Enter", nm, out_p, 1.0))
		var in_p := anchor(str(d.inside)) + Vector3(0, 0, 1.0)
		doors.append(_add_interactable("exit", area, "Leave", nm, in_p, 1.0))


# ------------------------------------------------------------------ navigation
func _build_nav() -> void:
	var adef: Dictionary = data.get("areas", {})
	for id in areas:
		var g := AStar3D.new()
		var lines: Array = []
		if id == "village":
			for lane in data.get("lanes", []):
				lines.append(lane.pts)
		else:
			lines = adef[id].get("nav", [])
		var next := 0
		var pts: Array[Vector3] = []
		for line in lines:
			var prev := -1
			for i in line.size():
				var p := at(id, float(line[i][0]), float(line[i][1]))
				if i > 0:
					var q := at(id, float(line[i - 1][0]), float(line[i - 1][1]))
					# ceil: samples at most LANE_SAMPLE apart, so a crossing lane always
					# starts within the merge radius of an existing sample
					var steps := maxi(ceili(q.distance_to(p) / LANE_SAMPLE), 1)
					for k in range(1, steps + 1):
						var s := q.lerp(p, float(k) / steps)
						var nid := _merge_point(g, pts, s, next)
						if nid == next:
							next += 1
						if prev >= 0 and prev != nid:
							g.connect_points(prev, nid)
						prev = nid
				else:
					var nid0 := _merge_point(g, pts, p, next)
					if nid0 == next:
						next += 1
					prev = nid0
		# anchors hang off the nearest lane point (looked up before any anchor is
		# added, so anchors never chain onto each other)
		var nearest: Dictionary = {}
		for k in areas[id].anchors:
			nearest[k] = g.get_closest_point(areas[id].anchors[k]) if g.get_point_count() > 0 else -1
		for k in areas[id].anchors:
			var ap: Vector3 = areas[id].anchors[k]
			var near: int = nearest[k]
			g.add_point(next, ap)
			if near >= 0:
				g.connect_points(next, near)
			_anchor_node[k] = next
			next += 1
		nav[id] = g


## Adds a lane point, or reuses one within 1.6 m (lane crossings join up).
func _merge_point(g: AStar3D, pts: Array[Vector3], p: Vector3, next: int) -> int:
	for i in pts.size():
		if pts[i].distance_to(p) < 1.6:
			return i
	g.add_point(next, p)
	pts.append(p)
	return next
