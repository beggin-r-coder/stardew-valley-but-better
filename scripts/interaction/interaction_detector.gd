class_name InteractionDetector
extends Area3D
## Finds the best Interactable near the player (distance + facing weighted) and
## publishes focus changes for the HUD prompt.

signal focus_changed(target: Interactable)

@export var radius := 1.5:
	set(v):
		radius = v
		if _shape:
			(_shape.shape as SphereShape3D).radius = v
@export var facing_weight := 0.6

var focus: Interactable
var facing := Vector3.FORWARD
var _shape: CollisionShape3D
var _accum := 0.0
var _debug_mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false
	_shape = CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	_shape.shape = s
	add_child(_shape)


func _physics_process(delta: float) -> void:
	_accum += delta
	if _accum < 0.08:
		return
	_accum = 0.0
	refresh()


func clear_focus() -> void:
	focus = null
	focus_changed.emit(null)

func refresh() -> void:
	var best: Interactable = null
	var best_score := INF
	for a in get_overlapping_areas():
		if not a is Interactable or not a.visible:
			continue
		var it := a as Interactable
		var to := it.get_focus_point() - global_position
		to.y = 0.0
		var d := to.length()
		var align := 0.0 if d < 0.01 else facing.dot(to / d)
		var score := d - align * facing_weight - it.focus_priority * 0.5
		if score < best_score:
			best_score = score
			best = it
	if best != focus or (focus!=null and not is_instance_valid(focus)):
		focus = best
		focus_changed.emit(focus)


func set_debug_visible(on: bool) -> void:
	if on and _debug_mesh == null:
		_debug_mesh = MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = radius
		m.bottom_radius = radius
		m.height = 0.04
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1, 0.85, 0.3, 0.25)
		m.material = mat
		_debug_mesh.mesh = m
		add_child(_debug_mesh)
	if _debug_mesh:
		_debug_mesh.visible = on
