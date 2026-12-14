class_name GrassTrail
extends Node
## Makes the decor grass react to the player.
##
## * Footprints: every ~0.35 m moved, the player's position goes into a ring of
##   four shader globals (grass_trail_0..3 = x, z, age, strength). The grass
##   shader parts blades around the player and lets each footprint spring back
##   with a damped wobble, so trampled grass scatters and settles behind them.
## * Scatter: walking through dense grass (per the baked density map) kicks up a
##   few blade bits and an occasional rustle.

const DENSITY_PATH := "res://scenes/world/regions/verdant_wilds_data/grass_density.res"
const STEP := 0.35
const SLOTS := 4
const GLOBALS: Array[StringName] = [&"grass_trail_0", &"grass_trail_1", &"grass_trail_2", &"grass_trail_3"]

var body: CharacterBody3D
var _trail: Array[Vector4] = []
var _next := 0
var _last_pos := Vector3.INF
var _density: Image
var _bounds := Rect2()
var _scatter_cd := 0.0
var _rustle_cd := 0.0


func _ready() -> void:
	body = get_parent() as CharacterBody3D
	for i in SLOTS:
		_trail.append(Vector4(0, 0, 100.0, 0.0))
	if ResourceLoader.exists(DENSITY_PATH):
		_density = load(DENSITY_PATH) as Image
		if _density and _density.has_meta("bounds"):
			_bounds = _density.get_meta("bounds")


## 0..1 amount of grass at a world position (0 where nothing grows).
func density_at(p: Vector3) -> float:
	if _density == null or not _bounds.has_point(Vector2(p.x, p.z)):
		return 0.0
	var x := int((p.x - _bounds.position.x) / _bounds.size.x * _density.get_width())
	var z := int((p.z - _bounds.position.y) / _bounds.size.y * _density.get_height())
	x = clampi(x, 0, _density.get_width() - 1)
	z = clampi(z, 0, _density.get_height() - 1)
	return _density.get_pixel(x, z).r


func _physics_process(delta: float) -> void:
	if body == null:
		return
	var pos := body.global_position
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	if _last_pos == Vector3.INF:
		_last_pos = pos
	# age every footprint; push them to the grass shader
	for i in SLOTS:
		var t := _trail[i]
		t.z += delta
		_trail[i] = t
		RenderingServer.global_shader_parameter_set(GLOBALS[i], t)
	if speed > 0.5 and Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() >= STEP:
		_last_pos = pos
		var strength := clampf(speed / 4.0, 0.6, 1.0)
		_trail[_next] = Vector4(pos.x, pos.z, 0.0, strength)
		_next = (_next + 1) % SLOTS
		_on_step(pos, speed)
	_scatter_cd -= delta
	_rustle_cd -= delta


func _on_step(pos: Vector3, speed: float) -> void:
	var d := density_at(pos)
	if d < 0.3:
		return
	if _scatter_cd <= 0.0 and Settings.particle_quality > 0.0:
		_scatter_cd = 0.18 if speed > 4.0 else 0.3
		_scatter(pos, speed, d)
	if _rustle_cd <= 0.0:
		_rustle_cd = randf_range(0.5, 1.1)
		Sound.play_at(&"rustle", pos, randf_range(1.15, 1.4), -10.0)


func _scatter(pos: Vector3, speed: float, d: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = maxi(2, int((3 + d * 4) * Settings.particle_quality))
	p.lifetime = 0.6
	p.explosiveness = 0.9
	p.mesh = Effects.quad()
	p.material_override = Effects.material("leaf")
	p.direction = Vector3(-body.velocity.x, 3.0, -body.velocity.z).normalized()
	p.spread = 55.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.6 + speed * 0.2
	p.gravity = Vector3(0, -5.5, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.angular_velocity_min = -240.0
	p.angular_velocity_max = 240.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.6
	var g := Gradient.new()
	g.set_color(0, Color(0.62, 0.85, 0.32))
	g.set_color(1, Color(0.36, 0.58, 0.2, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.get_tree().current_scene.add_child(p)
	p.global_position = pos + Vector3(0, 0.15, 0)
	p.emitting = true
	p.finished.connect(p.queue_free)
