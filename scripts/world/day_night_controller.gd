class_name DayNightController
extends Node
## Interpolates sun, ambient light, fog and sky colour across the day using
## keyframes (morning / afternoon / sunset / night), notifies `night_listeners`
## (lanterns, fireflies) and applies graphics-quality settings to the lighting.

@export var world_time: WorldTime
@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment

# hour, sun colour, sun energy, ambient colour, ambient energy, fog/background colour, night factor
const KEYS := [
	[0.0, Color(0.55, 0.66, 1.0), 0.38, Color(0.26, 0.31, 0.52), 0.62, Color(0.07, 0.09, 0.17), 1.0],
	[5.0, Color(0.55, 0.66, 1.0), 0.38, Color(0.26, 0.31, 0.52), 0.62, Color(0.07, 0.09, 0.17), 1.0],
	[6.5, Color(1.0, 0.72, 0.56), 0.85, Color(0.6, 0.52, 0.62), 0.62, Color(0.62, 0.55, 0.62), 0.25],
	[9.0, Color(1.0, 0.94, 0.82), 1.3, Color(0.62, 0.68, 0.76), 0.72, Color(0.6, 0.72, 0.76), 0.0],
	[13.0, Color(1.0, 0.97, 0.9), 1.4, Color(0.66, 0.72, 0.78), 0.76, Color(0.64, 0.76, 0.8), 0.0],
	[17.0, Color(1.0, 0.86, 0.66), 1.25, Color(0.7, 0.64, 0.62), 0.7, Color(0.74, 0.68, 0.62), 0.0],
	[19.0, Color(1.0, 0.66, 0.46), 0.95, Color(0.58, 0.5, 0.6), 0.64, Color(0.78, 0.56, 0.5), 0.2],
	[20.5, Color(0.62, 0.56, 0.9), 0.45, Color(0.32, 0.32, 0.54), 0.58, Color(0.2, 0.18, 0.32), 0.85],
	[24.0, Color(0.55, 0.66, 1.0), 0.38, Color(0.26, 0.31, 0.52), 0.62, Color(0.07, 0.09, 0.17), 1.0],
]

var night_factor := 0.0


func _ready() -> void:
	if world_time:
		world_time.time_changed.connect(apply_time)
	Settings.changed.connect(apply_quality)
	apply_quality()
	apply_time(world_time.hour if world_time else 9.0)


func _sample(h: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= a[0] and h <= b[0]:
			var t := smoothstep(0.0, 1.0, (h - a[0]) / maxf(b[0] - a[0], 0.001))
			return [a[1].lerp(b[1], t), lerpf(a[2], b[2], t), a[3].lerp(b[3], t), lerpf(a[4], b[4], t),
				a[5].lerp(b[5], t), lerpf(a[6], b[6], t)]
	var k: Array = KEYS[0]
	return [k[1], k[2], k[3], k[4], k[5], k[6]]


func apply_time(h: float) -> void:
	var s := _sample(h)
	night_factor = s[5]
	if sun:
		sun.light_color = s[0]
		sun.light_energy = s[1]
		# daytime: sun sweeps from front-left (morning) to front-right (evening);
		# night: fixed cool moonlight from the upper left.
		var day_t := clampf((h - 6.0) / 14.0, 0.0, 1.0)
		var az := lerpf(-62.0, 58.0, day_t)
		# a fairly low sun all day: long, readable shadows are a big part of the HD-2D depth
		var elev := lerpf(24.0, 50.0, sin(day_t * PI))
		if night_factor > 0.6:
			az = -40.0
			elev = 50.0
		# light travels along -Z of the basis: negative yaw = light from the left
		sun.basis = Basis.from_euler(Vector3(deg_to_rad(-elev), deg_to_rad(az), 0.0), EULER_ORDER_YXZ)
		sun.shadow_opacity = lerpf(0.96, 0.55, night_factor)
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.ambient_light_color = s[2]
		env.ambient_light_energy = s[3]
		env.background_color = s[4]
		env.fog_light_color = s[4]
	get_tree().call_group(&"night_listeners", &"set_night", night_factor)
	get_tree().call_group(&"screen_grade", &"set_haze", s[4])
	# post grade + light shafts: sun direction (screen side), how low it is, its colour
	var dt := clampf((h - 6.0) / 14.0, 0.0, 1.0)
	get_tree().call_group(&"post_fx", &"set_sun", dt, night_factor, s[0])
	# drifting cloud shadows only by day (they read as noise under moonlight)
	RenderingServer.global_shader_parameter_set(&"cloud_strength",
		0.42 * (1.0 - night_factor) if Settings.lighting_effects else 0.0)


func apply_quality() -> void:
	if sun:
		var q := Settings.shadow_quality
		sun.shadow_enabled = q > 0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q < 3 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		# the low perspective camera sits 17-29 m from its focus and sees far past it:
		# shadows reach well beyond the player (fog and far blur cover the fade-out)
		sun.directional_shadow_max_distance = [40.0, 44.0, 56.0, 72.0][clampi(q, 0, 3)]
		# phones / WebGL keep the atlas at <= 4096; desktop Ultra gets 8192
		var big := not (Settings.is_mobile() or Settings.is_web())
		var sizes := [1024, 2048, 4096, 8192 if big else 4096]
		q = clampi(q, 0, 3)
		RenderingServer.directional_shadow_atlas_set_size(sizes[q], true)
		var filters := [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM]
		RenderingServer.directional_soft_shadow_filter_set_quality(filters[q])
		RenderingServer.positional_soft_shadow_filter_set_quality(filters[q])
		sun.shadow_blur = [0.0, 0.4, 0.5, 0.45][q]
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.glow_enabled = Settings.lighting_effects
		env.fog_enabled = Settings.lighting_effects
		env.adjustment_enabled = Settings.quality >= Settings.Quality.MEDIUM
	if world_time:
		apply_time(world_time.hour)
