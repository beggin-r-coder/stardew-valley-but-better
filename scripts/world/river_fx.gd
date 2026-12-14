class_name RiverFX
extends Node3D
## Ambient river life near the camera: sun glints that twinkle on the surface and
## slow ripple rings (fish / insects). Points come from the river centre line baked
## into ground_surface.res and are refreshed as the camera moves. Glints fade out
## at night. Counts scale with Settings.particle_quality.

const SURFACE_PATH := "res://scenes/world/regions/verdant_wilds_data/ground_surface.res"

@export var follow: Node3D
@export var reach := 14.0

var _river := PackedVector2Array()
var _half := 3.0
var _water_y := -0.55
var _bridge_z := 1000.0
var _glints: CPUParticles3D
var _ripples: CPUParticles3D
var _refresh := 0.0
var _night := 0.0


func _ready() -> void:
	add_to_group(&"night_listeners")
	if ResourceLoader.exists(SURFACE_PATH):
		var img := load(SURFACE_PATH) as Image
		if img:
			_river = img.get_meta("river", PackedVector2Array())
			_half = float(img.get_meta("river_half", 3.0))
			_water_y = float(img.get_meta("water_y", -0.55))
			_bridge_z = float(img.get_meta("bridge_z", 1000.0))
	_glints = CPUParticles3D.new()
	_glints.set_meta("base_amount", 7)
	_glints.lifetime = 0.6
	_glints.mesh = Effects.quad(0.08)
	_glints.material_override = Effects.material("glow", 1.6)
	_glints.gravity = Vector3.ZERO
	_glints.initial_velocity_min = 0.0
	_glints.initial_velocity_max = 0.05
	_glints.color_ramp = Effects.ramp([Color(1, 1, 0.9, 0), Color(1, 1, 0.92, 0.95), Color(1, 1, 0.9, 0)])
	_ripples = CPUParticles3D.new()
	_ripples.set_meta("base_amount", 5)
	_ripples.lifetime = 2.4
	_ripples.mesh = Effects.flat_quad(0.9)
	_ripples.material_override = Effects.flat_material("ring", 0.15)
	_ripples.gravity = Vector3.ZERO
	_ripples.initial_velocity_min = 0.0
	_ripples.initial_velocity_max = 0.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.2))
	grow.add_point(Vector2(1, 1.0))
	_ripples.scale_amount_curve = grow
	_ripples.color_ramp = Effects.ramp([Color(0.9, 0.97, 1, 0.5), Color(0.85, 0.95, 1, 0.0)])
	for p in [_glints, _ripples]:
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		p.emission_points = PackedVector3Array([Vector3(0, -50, 0)])
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
	Settings.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	for p in [_glints, _ripples]:
		var f := Settings.particle_quality
		if p == _glints:
			f *= 1.0 - _night
		var n := int(int(p.get_meta("base_amount")) * f)
		p.emitting = n > 0 and not _river.is_empty()
		if n > 0 and n != p.amount:
			p.amount = n


func set_night(f: float) -> void:
	var was := _night > 0.5
	_night = f
	if (f > 0.5) != was:
		_apply_quality()


func _process(delta: float) -> void:
	if follow == null or _river.is_empty():
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.8
	var f := follow.global_position
	var pts := PackedVector3Array()
	for c in _river:
		if absf(c.y - f.z) > reach or absf(c.y - _bridge_z) < 1.6:
			continue
		for i in 2:
			var u := randf_range(-1.0, 1.0) * (_half - 0.5)
			pts.append(Vector3(c.x + u, _water_y + 0.03, c.y + randf_range(-0.5, 0.5)))
	if pts.is_empty():
		pts.append(Vector3(0, -50, 0))
	_glints.emission_points = pts
	_ripples.emission_points = pts
