class_name Campfire
extends Node3D
## Animated campfire: stone ring sprite, flame sprite sheet, flickering warm light,
## sparks and a positional crackle loop.

@export var light_energy := 2.2
@export var light_range := 7.0
@export var lit := true
## When set (player-built cooking fire), the campfire is also a cooking station
## whose ProductionState has this stable id.
var production_id := ""

var flames: Sprite3D
var light: OmniLight3D
var sparks: CPUParticles3D
var audio: AudioStreamPlayer3D
var _t := 0.0
var _frame_t := 0.0


func _ready() -> void:
	add_to_group(&"billboards")
	var rest := RestSpot.new()
	rest.name = "RestSpot"
	add_child(rest)
	if production_id != "":
		var ps := ProductionStation.new()
		ps.name = "Cooking"
		ps.station_id = &"campfire"
		ps.state_id = production_id
		ps.display_name = "Cooking Fire"
		ps.prompt_verb = "Cook at"
		ps.position = Vector3(0, 0.3, 0.95)
		add_child(ps)
	var base := Sprite3D.new()
	PixelProps.configure(base, "campfire")
	add_child(base)
	flames = Sprite3D.new()
	PixelProps.configure(flames, "campfire_flames", 0.0, false, 1.6)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.position = Vector3(0, 0.05, 0.12)
	add_child(flames)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.omni_range = light_range
	light.light_energy = light_energy
	light.position = Vector3(0, 0.8, 0.2)
	add_child(light)
	Settings.changed.connect(_apply_shadows)
	_apply_shadows()
	sparks = CPUParticles3D.new()
	sparks.mesh = Effects.quad(0.09)
	sparks.material_override = Effects.material("dust", 3.0)
	sparks.amount = 8
	sparks.lifetime = 1.4
	sparks.direction = Vector3.UP
	sparks.spread = 20
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.3
	sparks.gravity = Vector3(0.1, 0.3, 0)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.85, 0.4, 1), Color(1, 0.4, 0.1, 0)])
	sparks.color_ramp = g
	sparks.position = Vector3(0, 0.35, 0.1)
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	audio = AudioStreamPlayer3D.new()
	var s: AudioStream = load("res://assets/audio/ambience/campfire_loop.wav")
	Sound.make_loop(s)
	audio.stream = s
	audio.bus = "Ambience"
	audio.unit_size = 3.0
	audio.max_distance = 16.0
	audio.volume_db = -4.0
	audio.autoplay = true
	add_child(audio)
	var cs := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.45
	cyl.height = 0.5
	shape.shape = cyl
	shape.position.y = 0.25
	cs.add_child(shape)
	add_child(cs)
	Settings.changed.connect(_apply_quality)
	_apply_quality()
	face_camera_yaw(get_viewport().get_camera_3d().global_rotation.y if get_viewport().get_camera_3d() else 0.0)


func _apply_quality() -> void:
	light.visible = lit and (Settings.lighting_effects or Settings.quality >= Settings.Quality.MEDIUM)
	sparks.amount = maxi(2, int(8 * Settings.particle_quality))


func face_camera_yaw(yaw: float) -> void:
	for c in get_children():
		if c is Sprite3D:
			c.global_rotation.y = yaw


func _process(delta: float) -> void:
	_t += delta
	_frame_t += delta * 10.0
	if _frame_t >= 1.0:
		_frame_t = fmod(_frame_t, 1.0)
		flames.frame = (flames.frame + 1) % maxi(flames.hframes, 1)
	light.light_energy = light_energy * (0.86 + 0.1 * sin(_t * 13.0) + 0.06 * sin(_t * 31.0 + 1.3))


## Firelight casts real shadows (player, logs, tents flicker around it) on Ultra; the
## cubemap pass re-renders nearby geometry six times, too much for phones.
func _apply_shadows() -> void:
	light.shadow_enabled = Settings.shadow_quality >= 3
	light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	light.shadow_bias = 0.08
	light.shadow_normal_bias = 1.5
	light.shadow_blur = 1.5
	light.shadow_opacity = 0.9
