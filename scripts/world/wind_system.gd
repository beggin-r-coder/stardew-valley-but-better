class_name WindSystem
extends Node3D
## World wind: the shared gust wave plus occasional strong gust events.
##
## The grass and tree shaders compute the same rolling gust front from TIME
## (see grass_sprite.gdshader / pixel_sprite.gdshader); this node mirrors it on
## the CPU so falling leaves drift with the visible sway. Every 14-32 s a stronger
## gust sweeps through: the shader global `wind_gust` ramps up (grass and crowns
## lean further), wind streaks blow across the screen and trees shed extra leaves.

signal gust_started

## Direction the gust front travels (matches vec2(0.21, 0.09) in the shaders).
const DIRECTION := Vector3(0.919, 0.0, 0.394)

static var gust := 0.0  # 0..1 strength of the current gust event

@export var follow: Node3D

var _timer := 0.0
var _phase := 0  # 0 calm, 1 rising, 2 holding, 3 falling
var _hold := 0.0
var _streaks: CPUParticles3D


static func time() -> float:
	# shader TIME is seconds since start (wrapping at the rollover); wind_time_scale stays 1.0
	return fmod(Time.get_ticks_msec() / 1000.0, float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 3600.0)))


## 0..~2 wind strength at a world position: rolling gust wave + gust event.
static func strength_at(p: Vector3) -> float:
	var wave := sin(p.x * 0.21 + p.z * 0.09 - time() * 1.35) * 0.5 + 0.5
	return 0.2 + wave * wave + gust * 1.2


func _ready() -> void:
	_timer = randf_range(8.0, 16.0)
	gust = 0.0
	RenderingServer.global_shader_parameter_set(&"wind_gust", 0.0)
	_streaks = CPUParticles3D.new()
	_streaks.name = "WindStreaks"
	_streaks.mesh = Effects.quad(0.125, 6.0)  # matches the 24x4 texture
	_streaks.material_override = Effects.material("wind")
	_streaks.local_coords = false
	_streaks.lifetime = 1.6
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(9, 1.2, 7)
	_streaks.direction = DIRECTION
	_streaks.spread = 6.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = 5.0
	_streaks.initial_velocity_max = 7.5
	_streaks.scale_amount_min = 0.7
	_streaks.scale_amount_max = 1.3
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.color_ramp = Effects.ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0)])
	_streaks.emitting = false
	add_child(_streaks)
	Settings.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	_streaks.amount = maxi(1, int(7 * Settings.particle_quality))


## Start a gust now (used by visual tests; harmless in play).
func trigger_gust() -> void:
	if _phase == 0:
		_timer = 0.0


func _process(delta: float) -> void:
	match _phase:
		0:
			_timer -= delta
			if _timer <= 0.0:
				_phase = 1
				_hold = randf_range(1.5, 3.2)
				gust_started.emit()
		1:
			gust = minf(gust + delta / 1.2, 1.0)
			if gust >= 1.0:
				_phase = 2
		2:
			_hold -= delta
			if _hold <= 0.0:
				_phase = 3
		3:
			gust = maxf(gust - delta / 2.2, 0.0)
			if gust <= 0.0:
				_phase = 0
				_timer = randf_range(14.0, 32.0)
	RenderingServer.global_shader_parameter_set(&"wind_gust", gust)
	_streaks.emitting = gust > 0.35 and Settings.particle_quality > 0.0
	if follow:
		var p := follow.global_position
		_streaks.global_position = Vector3(p.x - 3.0, p.y + 1.6, p.z - 1.0)
