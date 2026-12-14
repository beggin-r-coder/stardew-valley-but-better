class_name Effects
extends RefCounted
## Small pooled-free particle helpers built on CPUParticles3D (works on every
## renderer, cheap at the low counts used here). Counts scale with Settings.particle_quality.

const PARTICLE_SHADER := preload("res://assets/shaders/particle_pixel.gdshader")
const FLAT_SHADER := preload("res://assets/shaders/particle_flat.gdshader")

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


## Billboard pixel-particle material. tumble > 0 makes leaves flip as they fall.
static func material(tex_name: String, glow := 0.0, tumble := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s" % [tex_name, glow, tumble]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PARTICLE_SHADER
		m.set_shader_parameter("tex", load("res://assets/particles/particle_%s.png" % tex_name))
		m.set_shader_parameter("glow", glow)
		m.set_shader_parameter("tumble", tumble)
		_mats[key] = m
	return _mats[key]


## Material for particles lying flat on the ground / water (use with flat_quad()).
static func flat_material(tex_name: String, glow := 0.0) -> ShaderMaterial:
	var key := "flat|%s|%s" % [tex_name, glow]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = FLAT_SHADER
		m.set_shader_parameter("tex", load("res://assets/particles/particle_%s.png" % tex_name))
		m.set_shader_parameter("glow", glow)
		_mats[key] = m
	return _mats[key]


## Shared camera-facing quad (meshes are cached per size). aspect = width / height.
static func quad(size := 0.17, aspect := 1.0) -> QuadMesh:
	var key := "q%.3f|%.2f" % [size, aspect]
	if not _meshes.has(key):
		var m := QuadMesh.new()
		m.size = Vector2(size * aspect, size)
		_meshes[key] = m
	return _meshes[key]


## Horizontal quad (lies on the XZ plane) for ripples and ground marks.
static func flat_quad(size := 0.5) -> QuadMesh:
	var key := "f%.3f" % size
	if not _meshes.has(key):
		var m := QuadMesh.new()
		m.size = Vector2(size, size)
		m.orientation = PlaneMesh.FACE_Y
		_meshes[key] = m
	return _meshes[key]


## Fire-and-forget: parent a configured one-shot emitter to the current scene at `at`.
static func spawn(owner: Node, p: CPUParticles3D, at: Vector3) -> void:
	if owner == null or not owner.is_inside_tree():
		p.free()
		return
	p.one_shot = true
	# CPUParticles3D starts with emitting = true: a one-shot burst would fire the
	# moment it enters the tree, before it is moved to `at` (i.e. at the origin)
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


static func ramp(colors: Array, offsets: Array = []) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	if offsets.is_empty():
		var o := PackedFloat32Array()
		for i in colors.size():
			o.append(float(i) / maxf(colors.size() - 1, 1))
		g.offsets = o
	else:
		g.offsets = PackedFloat32Array(offsets)
	return g


## One-shot burst of chips (gathering feedback).
static func burst(owner: Node, at: Vector3, color: Color, amount := 10) -> void:
	if owner == null or not owner.is_inside_tree():
		return
	var n := maxi(2, int(amount * Settings.particle_quality))
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = n
	p.lifetime = 0.55
	p.explosiveness = 0.95
	p.mesh = quad()
	p.material_override = material("chip")
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var g := Gradient.new()
	g.set_color(0, color.lightened(0.15))
	g.set_color(1, Color(color.darkened(0.3), 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
