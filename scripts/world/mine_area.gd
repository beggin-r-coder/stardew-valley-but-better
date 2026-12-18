class_name MineArea
extends Node3D
## The Old Mine: a compact handcrafted underground level built at runtime from the
## LAYOUT map below (edit the map to change the level - no scene to rebuild).
## It sits far from the surface region (ORIGIN) and is reached through the mine
## entrance; transitions just move the player, so the player keeps every bit of
## state. Lighting: the sun and sky are switched off (DayNightController.underground),
## a few torches plus the player's lantern light the tunnels.
##
## Rendering: every rock block is one instance of a single MultiMesh (one draw
## call), the floor is one box per row run. Deposits are regular ResourceNodes
## with persistent ids "mine_<n>", saved by collect_state() like region nodes.

signal ready_built

const ORIGIN := Vector3(160.0, -30.0, 0.0)
const CELL := 2.0
const WALL_H := 3.2
## # rock   . floor   S ladder (entrance/exit)   c coal   C copper   I iron
## K crystal   s stone   R rubble (obstacle)   e enemy   w water (underground lake)   T torch
const LAYOUT := [
	"######################",
	"#S...T#....C...#.....#",
	"#.....#..R.....#..I..#",
	"#..c.....R..s.....#..#",
	"###.##.e...T####..#T.#",
	"#.....#....#..c...#..#",
	"#.C...####.#......##.#",
	"#T.......#..e..I.....#",
	"###..R...#..T..###...#",
	"#.s..##..###..##ww.e.#",
	"#.e.....c.....#wwwwK.#",
	"#....T...C.....wwww..#",
	"######################",
]

var deposits: Array[ResourceNode] = []
var lake: FishingZone
var spawn_point := Vector3.ZERO
var exit_interact: MineExit
var bounds := Rect2()
var _enemy_spots: Array[Vector3] = []
var _torches: Array[OmniLight3D] = []
var built := false


var origin := ORIGIN
var layout := LAYOUT.duplicate()
var prefix := "mine"
var foe := ""
var challenge := 1.1
## Multiplies the rock and floor colour (per-climate caverns and vaults).
var tint := Color.WHITE

func _ready() -> void:
	add_to_group(&"mine")
	position = origin
	_build()


static func cell_center(x: int, z: int) -> Vector3:
	return Vector3((x + 0.5) * CELL, 0.0, (z + 0.5) * CELL)


func contains(p: Vector3) -> bool:
	var l := p - origin
	return l.y > -6.0 and l.y < 12.0 and l.x > -2.0 and l.z > -2.0 \
		and l.x < layout[0].length() * CELL + 2.0 and l.z < layout.size() * CELL + 2.0


func _build() -> void:
	var rows := layout.size()
	var cols: int = layout[0].length()
	bounds = Rect2(origin.x + 2.0, origin.z + 2.0, cols * CELL - 4.0, rows * CELL - 4.0)
	var rock := BuildMaterials.material("cave_rock")
	var floor_mat := BuildMaterials.material("cave_floor")
	if tint != Color.WHITE:
		rock = rock.duplicate()
		rock.set_shader_parameter(&"tint", tint)
		floor_mat = floor_mat.duplicate()
		floor_mat.set_shader_parameter(&"tint", tint.lerp(Color.WHITE, 0.35))
	var body := StaticBody3D.new()
	body.name = "Rock"
	body.collision_layer = 1
	add_child(body)
	var walls: Array[Vector3] = []
	var deposit_id := 0
	for z in rows:
		var line: String = layout[z]
		var run_start := -1
		for x in cols + 1:
			var ch := line[x] if x < cols else "#"
			var floorish := ch != "#" and ch != "w"
			if floorish and run_start < 0:
				run_start = x
			elif not floorish and run_start >= 0:
				_floor_run(body, floor_mat, run_start, x - 1, z)
				run_start = -1
			if x >= cols:
				continue
			var c := cell_center(x, z)
			match ch:
				"#":
					walls.append(c)
				"w":
					_water_cell(body, c)
				"S":
					spawn_point = origin + c + Vector3(0, 0.2, 1.2)
					exit_interact = MineExit.new()
					exit_interact.position = c
					add_child(exit_interact)
					_ladder(c)
				"T":
					_torch(c)
				"e":
					_enemy_spots.append(origin + c + Vector3(0, 0.4, 0))
				"R":
					_rubble(body, c)
				"c", "C", "I", "K", "s":
					var id: String = {"c": "coal_deposit", "C": "copper_deposit", "I": "iron_deposit",
						"K": "crystal_deposit", "s": "stone_node"}[ch]
					var data := load("res://data/world/resource_nodes/%s.tres" % id) as ResourceNodeData
					if data:
						var n := ResourceNode.new()
						n.data = data
						deposit_id += 1
						n.persistent_id = "%s_%d" % [prefix, deposit_id]
						n.name = n.persistent_id
						n.position = c
						add_child(n)
						deposits.append(n)
	# one MultiMesh for every rock block
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BuildMaterials.box(Vector3(CELL, WALL_H, CELL))
	mm.instance_count = walls.size()
	for i in walls.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, walls[i] + Vector3(0, WALL_H * 0.5, 0)))
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(CELL, WALL_H, CELL)
		cs.shape = b
		cs.position = walls[i] + Vector3(0, WALL_H * 0.5, 0)
		body.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RockBlocks"
	mmi.multimesh = mm
	mmi.material_override = rock
	mmi.set_instance_shader_parameter(&"cut_mode", 1.0)
	add_child(mmi)
	Settings.changed.connect(_apply_quality)
	_apply_quality()
	built = true
	ready_built.emit()


func _floor_run(body: StaticBody3D, mat: Material, x0: int, x1: int, z: int) -> void:
	var w := (x1 - x0 + 1) * CELL
	var c := Vector3((x0 + x1 + 1) * 0.5 * CELL, -0.25, (z + 0.5) * CELL)
	var mi := MeshInstance3D.new()
	mi.mesh = BuildMaterials.box(Vector3(w, 0.5, CELL))
	mi.material_override = mat
	mi.position = c
	add_child(mi)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(w, 0.5, CELL)
	cs.shape = b
	cs.position = c
	body.add_child(cs)


func _water_cell(body: StaticBody3D, c: Vector3) -> void:
	if lake == null:
		lake = FishingZone.new()
		lake.name = "UndergroundLake"
		lake.def = load("res://data/fishing_zones/underground_lake.tres")
		lake.surface_y = origin.y - 0.25
		add_child(lake)
	var water := MeshInstance3D.new()
	water.mesh = BuildMaterials.box(Vector3(CELL, 0.1, CELL))
	water.material_override = BuildMaterials.material("cave_water")
	water.position = c + Vector3(0, -0.3, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var bed := MeshInstance3D.new()
	bed.mesh = BuildMaterials.box(Vector3(CELL, 0.4, CELL))
	bed.material_override = BuildMaterials.material("cave_floor")
	bed.position = c + Vector3(0, -1.2, 0)
	add_child(bed)
	# an invisible kerb keeps the player out of the deep water
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(CELL, 1.4, CELL)
	cs.shape = b
	cs.position = c + Vector3(0, 0.4, 0)
	body.add_child(cs)
	lake.add_box(c + Vector3(0, -0.35, 0), Vector3(CELL, 0.8, CELL))


func _rubble(body: StaticBody3D, c: Vector3) -> void:
	for k in 3:
		var mi := MeshInstance3D.new()
		var s := 0.6 + k * 0.18
		mi.mesh = BuildMaterials.box(Vector3(s, s * 0.7, s * 0.9))
		mi.material_override = BuildMaterials.material("cave_rock")
		mi.position = c + Vector3((k - 1) * 0.45, 0, (k % 2) * 0.4 - 0.2)
		mi.rotation.y = k * 0.7
		add_child(mi)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.6, 1.0, 1.4)
	cs.shape = b
	cs.position = c + Vector3(0, 0.5, 0)
	body.add_child(cs)


func _ladder(c: Vector3) -> void:
	for x in [-0.35, 0.35]:
		var rail := MeshInstance3D.new()
		rail.mesh = BuildMaterials.box(Vector3(0.1, 3.0, 0.1))
		rail.material_override = BuildMaterials.material("timber_beam")
		rail.position = c + Vector3(x, 1.5, -0.8)
		add_child(rail)
	for k in 6:
		var rung := MeshInstance3D.new()
		rung.mesh = BuildMaterials.box(Vector3(0.8, 0.07, 0.08))
		rung.material_override = BuildMaterials.material("timber_beam")
		rung.position = c + Vector3(0, 0.35 + k * 0.45, -0.8)
		add_child(rung)


func _torch(c: Vector3) -> void:
	var post := MeshInstance3D.new()
	post.mesh = BuildMaterials.box(Vector3(0.1, 1.3, 0.1))
	post.material_override = BuildMaterials.material("timber_beam")
	post.position = c + Vector3(0, 0.65, 0)
	add_child(post)
	var flame := MeshInstance3D.new()
	flame.mesh = BuildMaterials.box(Vector3(0.18, 0.22, 0.18))
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.72, 0.32)
	flame.material_override = fm
	flame.position = c + Vector3(0, 1.4, 0)
	add_child(flame)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.68, 0.36)
	l.light_energy = 2.4
	l.omni_range = 11.0 if foe!="" else 7.5
	l.position = c + Vector3(0, 1.6, 0)
	add_child(l)
	_torches.append(l)


## Low quality keeps every other torch (they are the only light sources down here).
func _apply_quality() -> void:
	for i in _torches.size():
		_torches[i].visible = Settings.quality >= Settings.Quality.MEDIUM or i % 2 == 0
		_torches[i].shadow_enabled = false


## Spawns the mine's creatures (called on entry; previous ones are cleared).
func spawn_enemies(world: Node) -> void:
	clear_enemies()
	var ids := ["forest_slime", "forest_slime", "corrupted_spirit", "forest_slime", "wild_boar"]
	for i in _enemy_spots.size():
		var id: String = ids[i % ids.size()] if foe == "" else foe
		var def := load("res://data/enemies/%s.tres" % id) as EnemyDefinition
		if def == null:
			continue
		var e: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[def.archetype].new()
		e.setup(def, _enemy_spots[i], 5.0, challenge)
		e.force_direct = true
		e.name = "mine_enemy_%d" % i
		e.add_to_group(&"mine_enemies")
		world.add_child(e)
		e.global_position = _enemy_spots[i]


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group(&"mine_enemies"):
		e.queue_free()


# ------------------------------------------------------------------ persistence
func collect_state() -> Dictionary:
	var nodes := {}
	for n in deposits:
		nodes[n.persistent_id] = n.get_save_state()
	return {"nodes": nodes}


func apply_state(d: Dictionary) -> void:
	var nodes: Dictionary = d.get("nodes", {}) if d.get("nodes") is Dictionary else {}
	for n in deposits:
		if nodes.has(n.persistent_id) and nodes[n.persistent_id] is Dictionary:
			n.apply_save_state(nodes[n.persistent_id])
		else:
			n.reset_state()


func reset_state() -> void:
	for n in deposits:
		n.reset_state()
