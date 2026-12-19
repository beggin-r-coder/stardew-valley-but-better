class_name WeatherSystem
extends Node3D
## Clear / cloudy / light rain / heavy rain / fog, changing every few game hours
## through a weighted transition table (data below). Deterministic from a saved
## seed + step counter, so a reload continues the same forecast.
##
## Effects: rain waters every farm plot and makes fish bite sooner; cloud cover
## dims the sun (DayNightController.weather_dim); fog thickens the distance fog.
## Visuals are one CPUParticles3D rain sheet around the camera, sized by
## Settings.particle_quality (no rain particles underground).

signal weather_changed(kind: int)

enum Kind { CLEAR, CLOUDY, LIGHT_RAIN, HEAVY_RAIN, FOG }

const NAMES := ["Clear", "Cloudy", "Light rain", "Heavy rain", "Fog"]
## from -> weights of [clear, cloudy, light rain, heavy rain, fog]
const TRANSITIONS := [
	[5.0, 3.0, 1.0, 0.2, 0.8],
	[3.0, 2.0, 2.5, 0.8, 0.7],
	[2.0, 2.5, 1.5, 1.2, 0.5],
	[1.0, 2.0, 2.5, 0.8, 0.2],
	[4.0, 2.0, 0.8, 0.1, 1.0],
]
const MIN_HOURS := 3.0
const MAX_HOURS := 7.0
const INTERVAL_HOURS := 0.25

var kind: int = Kind.CLEAR
var next_change := 6.0
var seed_value := 1
var steps := 0
var follow: Node3D
var day_night: DayNightController
var farm: FarmManager
var underground := false
var _rain: CPUParticles3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"weather")
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.55)
	_rain.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.85, 0.95, 0.42)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_rain.material_override = m
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(16, 0.5, 14)
	_rain.direction = Vector3(0.12, -1, 0)
	_rain.spread = 3.0
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 15.0
	_rain.initial_velocity_max = 18.0
	_rain.lifetime = 0.9
	_rain.local_coords = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.emitting = false
	add_child(_rain)
	Settings.changed.connect(_apply)


## Rain where the player is (fishing bites, visuals).
func is_raining() -> bool:
	return not underground and local_kind() in [Kind.LIGHT_RAIN,Kind.HEAVY_RAIN]


## Rain on the surface (farm watering), even while the player is in the mine.
func raining_surface() -> bool:
	return kind in [Kind.LIGHT_RAIN, Kind.HEAVY_RAIN]


var climate := -1
## Season source (Seasons.SPRING..WINTER); unset keeps the unseasoned weights.
var season_now: Callable

func season() -> int:
	return int(season_now.call()) if season_now.is_valid() else -1

## Rain falls as snow in Frostpeak all year and everywhere but the desert in winter.
func snowing_climate() -> bool:
	if climate>=0 and Geography.BIOMES[climate].snow: return true
	return season() == Seasons.WINTER and climate != 3

func local_kind() -> int:
	return Geography.BIOMES[climate].forecast[kind] if climate>=0 else kind

func set_climate(b: int) -> void:
	if climate != b:
		climate = b
		_apply()
		weather_changed.emit(local_kind())

func display_name() -> String:
	return "Snow" if snowing_climate() and is_raining() else NAMES[local_kind()]


func _process(_delta: float) -> void:
	if follow and _rain.emitting:
		global_position = follow.global_position + Vector3(0, 9.0, 0)


func simulate(_from_h: float, to_h: float) -> void:
	var guard := 0
	while to_h >= next_change and guard < 200:
		guard += 1
		set_kind(_pick_next(), false)
		next_change += _step_rng().randf_range(MIN_HOURS, MAX_HOURS)


func _step_rng() -> RandomNumberGenerator:
	_rng.seed = hash([seed_value, steps])
	steps += 1
	return _rng


func _pick_next() -> int:
	var w: Array = (TRANSITIONS[kind] as Array).duplicate()
	var s := season()
	if s >= 0:
		for i in w.size():
			w[i] = float(w[i]) * float(Seasons.WEATHER[s][i])
	var total := 0.0
	for x in w:
		total += float(x)
	var r := _step_rng().randf() * total
	for i in w.size():
		r -= float(w[i])
		if r <= 0.0:
			return i
	return Kind.CLEAR


## Changes the weather now (debug / transitions). Rain starting soaks the fields.
func set_kind(k: int, reset_timer := true, now_h := -1.0) -> void:
	var was_rain := raining_surface()
	kind = clampi(k, 0, Kind.size() - 1)
	if reset_timer and now_h >= 0.0:
		next_change = now_h + MAX_HOURS
	if farm:
		farm.raining = raining_surface()
		if raining_surface() and not was_rain:
			farm.rain_watering()
	_apply()
	weather_changed.emit(kind)


func set_underground(on: bool) -> void:
	underground = on
	_apply()


func _apply() -> void:
	if not is_inside_tree():
		return
	var snow := snowing_climate()
	(_rain.mesh as QuadMesh).size = Vector2(0.075,0.075) if snow else Vector2(0.025,0.55)
	_rain.initial_velocity_min = 2.0 if snow else 15.0
	_rain.initial_velocity_max = 3.0 if snow else 18.0
	_rain.lifetime = 4.8 if snow else 0.9
	_rain.spread = 14.0 if snow else 3.0
	var heavy := local_kind() == Kind.HEAVY_RAIN
	var rain := local_kind() in [Kind.LIGHT_RAIN, Kind.HEAVY_RAIN] and not underground
	var amount := int((300 if heavy else 130) * clampf(Settings.particle_quality, 0.15, 1.0))
	if rain and _rain.amount != amount:
		_rain.amount = maxi(amount, 16)
	_rain.emitting = rain
	if day_night:
		day_night.weather_dim = {Kind.CLEAR: 0.0, Kind.CLOUDY: 0.45, Kind.LIGHT_RAIN: 0.6, Kind.HEAVY_RAIN: 0.85,
			Kind.FOG: 0.35}[local_kind()] if not underground else 0.0
		if climate>=0 and not underground: day_night.weather_dim = minf(1,day_night.weather_dim+Geography.BIOMES[climate].dim)
		day_night.weather_fog = (1.0 if local_kind() == Kind.FOG else (0.4 if heavy else 0.0)) if not underground else 0.0
		day_night.refresh()


func to_dict() -> Dictionary:
	return {"kind": kind, "next": next_change, "seed": seed_value, "steps": steps}


func load_dict(d: Dictionary, now_h: float) -> void:
	seed_value = int(d.get("seed", randi()))
	steps = maxi(int(d.get("steps", 0)), 0)
	next_change = float(d.get("next", now_h + MIN_HOURS))
	if next_change < now_h - 48.0:
		next_change = now_h + MIN_HOURS
	set_kind(clampi(int(d.get("kind", Kind.CLEAR)), 0, Kind.size() - 1), false)
