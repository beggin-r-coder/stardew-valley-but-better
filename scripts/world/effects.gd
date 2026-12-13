class_name Effects
extends RefCounted
## Small pooled-free particle helpers built on CPUParticles3D (works on every
## renderer, cheap at the low counts used here). Counts scale with Settings.particle_quality.

const PARTICLE_SHADER := preload("res://assets/shaders/particle_pixel.gdshader")

static var _mats: Dictionary = {}
static var _mesh: QuadMesh


static func material(tex_name: String, glow := 0.0) -> ShaderMaterial:
	var key := "%s|%s" % [tex_name, glow]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PARTICLE_SHADER
		m.set_shader_parameter("tex", load("res://assets/particles/particle_%s.png" % tex_name))
		m.set_shader_parameter("glow", glow)
		_mats[key] = m
	return _mats[key]


static func quad(size := 0.17) -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(size, size)
	return _mesh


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
