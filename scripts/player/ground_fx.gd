class_name GroundFX
extends Node
## Surface-aware footstep effects, synced to the walk/run contact frames.
##
## The region builder bakes ground_surface.res (2 cells per metre): dirt path,
## forest floor, sandy bank and wadeable water. On every footfall this node looks
## the player's feet up in that map and spawns a small pixel-particle effect:
##
## * dirt path / bank: a dust puff that drifts back from the stride (bigger, with
##   flung grit, when running)
## * forest floor: a darker earth puff and the odd leaf bit
## * short grass: a faint puff when running (dense grass is GrassTrail's job)
## * shallows: droplets, a ripple ring on the water surface and a splash sound;
##   standing still in water leaves slow idle ripples
##
## PlayerAudio asks footstep_event() so the step sound matches the ground.
## Counts scale with Settings.particle_quality (0 = off).

const SURFACE_PATH := "res://scenes/world/regions/verdant_wilds_data/ground_surface.res"
const CONTACT := {&"walk": [0, 4], &"run": [0, 4]}

const DUST_PATH := Color(0.80, 0.62, 0.44)
const DUST_SAND := Color(0.90, 0.82, 0.62)
const DUST_FOREST := Color(0.48, 0.36, 0.26)
const DUST_GRASS := Color(0.70, 0.74, 0.52)

var body: CharacterBody3D
var _map: Image
var _bounds := Rect2()
var frontier: Geography
var _water_y := -0.55
var _idle_ripple := 0.0
var _wake := 0.0


func _ready() -> void:
	body = get_parent() as CharacterBody3D
	if ResourceLoader.exists(SURFACE_PATH):
		_map = load(SURFACE_PATH) as Image
		if _map:
			_bounds = _map.get_meta("bounds", Rect2())
			_water_y = float(_map.get_meta("water_y", -0.55))
	var anim: AnimationController = body.get("anim") if body else null
	if anim:
		anim.frame_changed.connect(_on_frame)


## Raw baked sample (r path, g forest, b bank, a water) at a world position.
func sample(p: Vector3) -> Color:
	if _map == null or not _bounds.has_point(Vector2(p.x, p.z)):
		return Color(0, 0, 0, 0)
	var x := clampi(int((p.x - _bounds.position.x) * 2.0), 0, _map.get_width() - 1)
	var z := clampi(int((p.z - _bounds.position.y) * 2.0), 0, _map.get_height() - 1)
	return _map.get_pixel(x, z)


## &"water", &"path", &"sand", &"forest" or &"grass".
func surface_at(p: Vector3) -> StringName:
	if frontier and p.y > -2 and frontier.valid(frontier.cell(p)):
		if p.y < frontier.rules.sea_level: return &"water"
		if minf(frontier.lane(p.x),frontier.lane(p.z-Geography.GATE-16)) < 1.5: return &"path"
		if p.y < .04: return &"sand"
		return &"grass"
	var c := sample(p)
	if c.a > 0.3 and p.y < _water_y + 0.03:
		return &"water"
	if c.r > 0.5:
		return &"path"
	if c.b > 0.5:
		return &"sand"
	if c.g > 0.5:
		return &"forest"
	return &"grass"


func footstep_event() -> StringName:
	if body == null:
		return &"footstep"
	if _on_structure():
		return &"footstep_stone"
	match surface_at(body.global_position):
		&"water":
			return &"splash"
		&"path", &"sand":
			return &"footstep_dirt"
	return &"footstep"


## Standing on built stone (ruins floor, bridge, shrine) rather than terrain?
func _on_structure() -> bool:
	var from := body.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -0.8, 0), 1)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var n := String((hit.collider as Node).name).to_lower()
	return not n.contains("terrain")


## Dodge / landing puff matching the ground under the player.
func puff(amount: int) -> void:
	if body == null or Settings.particle_quality <= 0.0:
		return
	var pos := body.global_position
	var col := DUST_GRASS
	match surface_at(pos):
		&"path":
			col = DUST_PATH
		&"sand":
			col = DUST_SAND
		&"forest":
			col = DUST_FOREST
		&"water":
			_splash(pos, true, Settings.particle_quality)
			return
	_dust(pos, col, true, Settings.particle_quality, clampf(amount / 8.0, 0.4, 1.4))


func _on_frame(anim: StringName, frame: int) -> void:
	if body == null or not (frame in CONTACT.get(anim, [])):
		return
	var q := Settings.particle_quality
	if q <= 0.0:
		return
	var running := anim == &"run"
	var pos := body.global_position
	match surface_at(pos):
		&"water":
			_splash(pos, running, q)
		&"path":
			_dust(pos, DUST_PATH, running, q, 1.0)
		&"sand":
			_dust(pos, DUST_SAND, running, q, 0.9)
		&"forest":
			_dust(pos, DUST_FOREST, running, q, 0.6)
			if randf() < (0.5 if running else 0.25):
				_bits(pos, q)
		_:
			if running:
				_dust(pos, DUST_GRASS, false, q, 0.45)


func _physics_process(delta: float) -> void:
	if body == null or _map == null or Settings.particle_quality <= 0.0:
		return
	var pos := body.global_position
	if surface_at(pos) != &"water":
		return
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	if speed < 0.3:
		_idle_ripple -= delta
		if _idle_ripple <= 0.0:
			_idle_ripple = randf_range(1.1, 1.8)
			_ring(pos, 0.9, 0.6)
	else:
		_wake -= delta
		if _wake <= 0.0:
			_wake = 0.22
			_ring(pos - body.velocity.normalized() * 0.15, 0.8, 0.5)


# ------------------------------------------------------------------ effects
## Horizontal offset toward the camera: effects at the feet would otherwise sit
## behind the (opaque, depth-writing) player card and be hidden by it.
func _to_camera(d := 0.3) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.ZERO
	var z := cam.global_basis.z
	z.y = 0.0
	return z.normalized() * d if z.length() > 0.01 else Vector3.ZERO


func _back_dir() -> Vector3:
	var v := Vector3(-body.velocity.x, 0.0, -body.velocity.z)
	return v.normalized() if v.length() > 0.01 else Vector3.BACK


func _dust(pos: Vector3, col: Color, running: bool, q: float, strength: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = maxi(2, int((8 if running else 5) * q * strength + 0.5))
	p.lifetime = 0.9 if running else 0.7
	p.explosiveness = 0.85
	p.mesh = Effects.quad(0.36 if running else 0.28)
	p.material_override = Effects.material("puff", 0.15)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12
	var back := _back_dir()
	p.direction = (back * 0.7 + Vector3.UP * 0.8).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9 if running else 0.55
	p.gravity = Vector3(0, 0.35, 0)
	p.damping_min = 1.2
	p.damping_max = 2.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.45))
	grow.add_point(Vector2(0.4, 1.0))
	grow.add_point(Vector2(1, 1.25))
	p.scale_amount_curve = grow
	# a touch lighter than the ground it rises from so it reads against it
	var lit := col.lightened(0.3)
	var a := 0.85 * strength
	p.color_ramp = Effects.ramp([Color(lit, a), Color(lit.darkened(0.05), a * 0.75), Color(col, 0.0)], [0.0, 0.5, 1.0])
	# billboards are depth-tested: start above the ground so the puff isn't half buried
	Effects.spawn(body, p, pos + Vector3(0, 0.2, 0) + _to_camera(0.12))
	if running:
		var g := CPUParticles3D.new()
		g.amount = maxi(1, int(4 * q * strength))
		g.lifetime = 0.45
		g.explosiveness = 0.95
		g.mesh = Effects.quad(0.1)
		g.material_override = Effects.material("dust")
		g.direction = (back + Vector3.UP * 1.2).normalized()
		g.spread = 35.0
		g.initial_velocity_min = 1.2
		g.initial_velocity_max = 2.0
		g.gravity = Vector3(0, -9.0, 0)
		g.color_ramp = Effects.ramp([col.darkened(0.3), Color(col.darkened(0.3), 0.0)], [0.7, 1.0])
		Effects.spawn(body, g, pos + Vector3(0, 0.06, 0))


func _bits(pos: Vector3, q: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = maxi(1, int(2 * q + 0.5))
	p.lifetime = 0.7
	p.explosiveness = 0.9
	p.mesh = Effects.quad(0.14)
	p.material_override = Effects.material("leaf", 0.0, 1.4)
	p.direction = (_back_dir() + Vector3.UP * 2.0).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(0, -5.0, 0)
	p.damping_min = 1.0
	p.damping_max = 1.5
	p.color_ramp = Effects.ramp([Color(0.72, 0.5, 0.22), Color(0.55, 0.38, 0.18, 0.0)], [0.6, 1.0])
	Effects.spawn(body, p, pos + Vector3(0, 0.1, 0))


func water_level(pos: Vector3) -> float:
	if frontier and frontier.valid(frontier.cell(pos)): return frontier.rules.sea_level
	return _water_y


func _splash(pos: Vector3, running: bool, q: float) -> void:
	var surface := Vector3(pos.x, water_level(pos) + 0.02, pos.z) + _to_camera(0.28)
	var p := CPUParticles3D.new()
	p.amount = maxi(3, int((12 if running else 7) * q + 0.5))
	p.lifetime = 0.55
	p.explosiveness = 0.95
	p.mesh = Effects.quad(0.24)
	p.material_override = Effects.material("drop", 0.3)
	p.emission_box_extents = Vector3(0.22, 0.02, 0.06)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.direction = (Vector3.UP * 2.0 + _back_dir() * 0.4).normalized()
	p.spread = 38.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 2.6 if running else 2.0
	p.gravity = Vector3(0, -11.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1
	p.color_ramp = Effects.ramp([Color(0.92, 0.98, 1.0, 0.95), Color(0.7, 0.86, 0.95, 0.85), Color(0.7, 0.86, 0.95, 0.0)], [0.0, 0.8, 1.0])
	Effects.spawn(body, p, surface + Vector3(0, 0.22, 0))
	# white foam kicked up around the shin
	var f := CPUParticles3D.new()
	f.amount = maxi(2, int((5 if running else 3) * q + 0.5))
	f.lifetime = 0.5
	f.explosiveness = 0.9
	f.mesh = Effects.quad(0.3 if running else 0.24)
	f.material_override = Effects.material("puff", 0.5)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.14
	f.direction = Vector3.UP
	f.spread = 70.0
	f.initial_velocity_min = 0.3
	f.initial_velocity_max = 0.8
	f.gravity = Vector3(0, -2.0, 0)
	f.color_ramp = Effects.ramp([Color(1, 1, 1, 0.75), Color(0.9, 0.97, 1.0, 0.0)])
	Effects.spawn(body, f, surface + Vector3(0, 0.22, 0))
	_ring(surface, 1.4 if running else 1.1, 0.85)


## Expanding ripple ring lying on the water surface.
func _ring(pos: Vector3, size: float, alpha: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 2
	p.lifetime = 0.9
	p.explosiveness = 0.55
	p.mesh = Effects.flat_quad(size)
	p.material_override = Effects.flat_material("ring", 0.5)
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	p.color_ramp = Effects.ramp([Color(0.9, 0.97, 1.0, alpha), Color(0.8, 0.92, 1.0, 0.0)])
	Effects.spawn(body, p, Vector3(pos.x, water_level(pos) + 0.015, pos.z))
