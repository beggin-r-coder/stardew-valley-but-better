class_name AmbientParticles
extends CPUParticles3D
## Atmosphere emitter (dust motes, falling leaves, fireflies). Follows the camera
## focus so a small particle budget covers the whole visible area. Density follows
## Settings.particle_quality; fireflies only appear at night.

enum Kind { DUST, LEAVES, FIREFLIES }

@export var kind: Kind = Kind.DUST
@export var base_amount := 24
@export var follow: Node3D
@export var area := Vector3(16, 3, 12)

var _night := 0.0


func _ready() -> void:
	add_to_group(&"night_listeners")
	mesh = Effects.quad(0.12)
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = area * 0.5
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	local_coords = false
	var g := Gradient.new()
	match kind:
		Kind.DUST:
			material_override = Effects.material("dust", 0.6)
			lifetime = 7.0
			gravity = Vector3(0.05, 0.03, 0)
			initial_velocity_min = 0.05
			initial_velocity_max = 0.2
			spread = 180.0
			g.colors = PackedColorArray([Color(1, 0.95, 0.8, 0), Color(1, 0.95, 0.8, 0.7), Color(1, 0.95, 0.8, 0)])
			g.offsets = PackedFloat32Array([0, 0.5, 1])
		Kind.LEAVES:
			material_override = Effects.material("leaf")
			mesh = Effects.quad(0.16)
			lifetime = 6.0
			gravity = Vector3(0.25, -0.45, 0.05)
			initial_velocity_min = 0.1
			initial_velocity_max = 0.4
			angular_velocity_min = -90
			angular_velocity_max = 90
			emission_box_extents = Vector3(area.x * 0.5, 0.5, area.z * 0.5)
			position.y = 5.0
			g.colors = PackedColorArray([Color(0.75, 0.62, 0.22, 0.0), Color(0.68, 0.55, 0.2, 1), Color(0.5, 0.4, 0.15, 0)])
			g.offsets = PackedFloat32Array([0, 0.15, 1])
		Kind.FIREFLIES:
			material_override = Effects.material("glow", 2.5)
			lifetime = 5.0
			gravity = Vector3.ZERO
			initial_velocity_min = 0.1
			initial_velocity_max = 0.35
			spread = 180.0
			g.colors = PackedColorArray([Color(0.9, 1, 0.5, 0), Color(0.85, 1.0, 0.45, 1), Color(0.9, 1, 0.5, 0)])
			g.offsets = PackedFloat32Array([0, 0.5, 1])
	color_ramp = g
	Settings.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	var f := Settings.particle_quality
	if kind == Kind.FIREFLIES:
		f *= _night * clampf(Settings.ambient_life, 0.0, 1.0)
	var n := int(base_amount * f)
	emitting = n > 0
	if n > 0 and n != amount:
		amount = n


func set_night(f: float) -> void:
	if kind != Kind.FIREFLIES:
		return
	var was := _night > 0.3
	_night = f
	if (f > 0.3) != was:
		_apply_quality()


func _process(_d: float) -> void:
	if follow:
		var p := follow.global_position
		global_position = Vector3(p.x, p.y + (5.0 if kind == Kind.LEAVES else 1.2), p.z - 1.0)
