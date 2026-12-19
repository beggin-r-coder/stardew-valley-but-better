class_name LeafFall
extends Node3D
## Leaves dropping from the broadleaf trees near the camera.
##
## Emission points are the crowns of nearby tree props (refreshed once a second),
## coloured per species (autumn oak orange, willow pale, oaks green / yellow-green).
## Leaves tumble (particle_pixel `tumble`) and their drift follows WindSystem, so
## they slide sideways with each gust front; gust events shed an extra flurry.
## Conifers don't shed. Counts scale with Settings.particle_quality.

@export var follow: Node3D
@export var radius := 13.0

const COLORS := {
	"tree_autumn": [Color(0.93, 0.6, 0.22), Color(0.86, 0.42, 0.16), Color(0.97, 0.76, 0.3)],
	"tree_willow": [Color(0.66, 0.82, 0.36), Color(0.78, 0.86, 0.42)],
}
# lighter / yellower than the canopy so falling leaves read against it
const GREEN := [Color(0.72, 0.86, 0.34), Color(0.84, 0.86, 0.36), Color(0.9, 0.74, 0.3)]
## Current season (Seasons.SPRING..WINTER), set by SeasonLook: autumn drops
## twice the leaves in fire colours, winter only a few brown ones.
static var season := 0
const SEASON_AMOUNT := [1.0, 1.0, 2.0, 0.3]
const WINTER := [Color(0.62, 0.48, 0.32), Color(0.55, 0.42, 0.3)]

var _trees: Array = []   # [Vector3 crown centre, half width, id]
var _base: CPUParticles3D
var _flurry: CPUParticles3D
var _refresh := 0.0


func _ready() -> void:
	add_to_group(&"leaf_fall")
	_base = _make(28)
	_flurry = _make(48)
	_flurry.emitting = false
	_flurry.lifetime = 3.4
	Settings.changed.connect(_apply_quality)
	_apply_quality.call_deferred()
	_collect.call_deferred()


func _make(n: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.set_meta("base_amount", n)
	p.amount = n
	p.lifetime = 4.0
	p.local_coords = false
	p.mesh = Effects.quad(0.3)
	p.material_override = Effects.material("leaf", 0.0, 0.9)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = PackedVector3Array([Vector3(0, -50, 0)])
	p.direction = Vector3(0, -1, 0)
	p.spread = 60.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.damping_min = 0.25
	p.damping_max = 0.4
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.1
	p.color_ramp = Effects.ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 0.06, 0.85, 1.0])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func apply_season() -> void:
	_apply_quality()
	_refresh = 0.0


func _apply_quality() -> void:
	for p in [_base, _flurry]:
		var n := int(int(p.get_meta("base_amount")) * Settings.particle_quality * SEASON_AMOUNT[season])
		if n > 0 and n != p.amount:
			p.amount = n
		if p == _base:
			p.emitting = n > 0 and not _trees.is_empty()


func _collect() -> void:
	_trees.clear()
	var cam := get_viewport().get_camera_3d()
	var stretch := 1.0 / cos(cam.rotation.x) if cam else 1.3
	for n in get_tree().get_nodes_in_group(&"billboards"):
		if not (n is PixelProp):
			continue
		var id: String = n.prop_id
		if not id.begins_with("tree_") or id.begins_with("tree_pine") or id == "tree_cypress":
			continue
		var sz: Vector2 = PixelProps.size_m(id) * float(n.scale.x)
		var crown: Vector3 = n.global_position + Vector3(0, sz.y * stretch * 0.62, 0)
		_trees.append([crown, sz.x * 0.33, id])
	# trees batched into ForestField MultiMesh chunks by the region builder
	for f in get_tree().get_nodes_in_group(&"forest_fields"):
		var ff := f as ForestField
		for i in ff.tree_ids.size():
			var id := ff.tree_ids[i]
			if id.begins_with("tree_pine") or id == "tree_cypress":
				continue
			var sz: Vector2 = PixelProps.size_m(id) * ff.tree_scales[i]
			var crown: Vector3 = ff.global_transform * ff.tree_bases[i] + Vector3(0, sz.y * stretch * 0.62, 0)
			_trees.append([crown, sz.x * 0.33, id])
	_apply_quality()


func _process(delta: float) -> void:
	if follow == null or _trees.is_empty():
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.0
		_update_points()
	var f := follow.global_position
	var w := WindSystem.strength_at(f)
	var g := WindSystem.DIRECTION * (0.15 + w * 0.45) + Vector3(0, -0.9, 0)
	_base.gravity = g
	_flurry.gravity = g + WindSystem.DIRECTION * 0.3
	_flurry.emitting = WindSystem.gust > 0.45 and Settings.particle_quality > 0.0


func _update_points() -> void:
	var f := follow.global_position
	# emit slightly in front of the (opaque) tree card so leaves aren't hidden in its crown
	var front := Vector3(0, 0, 0.7)
	var cam := get_viewport().get_camera_3d()
	if cam:
		front = Vector3(cam.global_basis.z.x, 0.0, cam.global_basis.z.z).normalized() * 0.7
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for t in _trees:
		var c: Vector3 = t[0]
		if Vector2(c.x - f.x, c.z - f.z).length() > radius:
			continue
		var pal: Array = COLORS.get(t[2], GREEN)
		if season == Seasons.AUTUMN:
			pal = COLORS["tree_autumn"]
		elif season == Seasons.WINTER:
			pal = WINTER
		for i in 3:
			pts.append(c + front + Vector3(randf_range(-t[1], t[1]), randf_range(-0.6, 0.3), randf_range(-0.15, 0.15)))
			cols.append(pal[randi() % pal.size()])
	if pts.is_empty():
		pts.append(Vector3(0, -50, 0))
		cols.append(Color(1, 1, 1, 0))
	for p in [_base, _flurry]:
		p.emission_points = pts
		p.emission_colors = cols
