extends Node
## Autoload: user settings + graphics quality presets, persisted in user://settings.cfg.
## Global effects (frame cap, render scale, audio volumes) are applied here; scene
## components (sun, environment, vegetation, particles) listen to `changed` and apply
## their own part, keeping this script free of scene-tree dependencies.

signal changed

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]

const PRESETS := {
	Quality.LOW: {"render_scale": 0.75, "shadow_quality": 0, "vegetation_density": 0.45,
		"particle_quality": 0.35, "lighting_effects": false, "dynamic_lighting": false, "fps_limit": 30,
		"depth_of_field": false},
	Quality.MEDIUM: {"render_scale": 0.9, "shadow_quality": 1, "vegetation_density": 0.75,
		"particle_quality": 0.7, "lighting_effects": true, "dynamic_lighting": true, "fps_limit": 60,
		"depth_of_field": true},
	Quality.HIGH: {"render_scale": 1.0, "shadow_quality": 2, "vegetation_density": 1.0,
		"particle_quality": 1.0, "lighting_effects": true, "dynamic_lighting": true, "fps_limit": 0,
		"depth_of_field": true},
	Quality.ULTRA: {"render_scale": 1.0, "shadow_quality": 3, "vegetation_density": 1.0,
		"particle_quality": 1.0, "lighting_effects": true, "dynamic_lighting": true, "fps_limit": 0,
		"depth_of_field": true},
}

var quality: int = Quality.HIGH
var render_scale: float = 1.0
var shadow_quality: int = 2          # 0 off, 1 low, 2 high, 3 ultra
var vegetation_density: float = 1.0  # 0..1
var particle_quality: float = 1.0    # 0..1
var lighting_effects: bool = true    # glow / fog / extra local lights
var dynamic_lighting: bool = true    # false = static lighting (low-end), day/night frozen
var fps_limit: int = 0                # 0 = match the display (vsync), smooth on 90/120 Hz
var depth_of_field: bool = true      # HD-2D tilt-shift blur
var dof_strength: float = 1.0        # 0..1.5
var volumes := {"Master": 0.9, "Music": 0.55, "Ambience": 0.8, "SFX": 0.9, "UI": 0.8}
var force_touch_controls: bool = false
var show_minimap := true
var show_perf_overlay: bool = false
var camera_zoom: float = 1.0
var joystick_deadzone: float = 0.18
# ---- Phase 2 gameplay / accessibility
var camera_shake: bool = true        # directional impact shake (off = no camera motion on hits)
var damage_numbers: bool = true      # floating combat numbers
var ambient_life: float = 1.0        # butterflies / fireflies / critters density 0..1
var death_penalty: int = 1           # 0 none, 1 lose 10 % of carried materials, 2 lose 25 %
# ---- Phase 3 gameplay
var survival_mode: int = 1           # 0 off, 1 relaxed, 2 adventure, 3 survival (Survival.MODES)
var tool_durability: bool = true     # tools wear out and need repairs


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if is_mobile() or is_web():
		# Phones and browsers (WebGL2) default to Medium; players can raise it in Settings.
		_apply_preset_values(Quality.MEDIUM)
		quality = Quality.MEDIUM
	load_settings()
	apply()


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


## True when running as an HTML5 export (GitHub Pages test build).
static func is_web() -> bool:
	return OS.has_feature("web")


## True for the web build opened in a phone or tablet browser.
static func is_web_mobile() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")


## Web test builds: `?debug` in the page URL enables the F3 debug panel in a release export.
static func web_debug_requested() -> bool:
	if not is_web():
		return false
	return bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('debug')", true))


## Platforms where the app cannot (or should not) quit itself.
static func can_quit() -> bool:
	return not (is_mobile() or is_web())


func uses_touch_controls() -> bool:
	return force_touch_controls or is_mobile() or is_web_mobile() \
		or (is_web() and DisplayServer.is_touchscreen_available())


func set_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	_apply_preset_values(quality)
	apply()
	save_settings()


func _apply_preset_values(q: int) -> void:
	var p: Dictionary = PRESETS[q]
	render_scale = p.render_scale
	shadow_quality = p.shadow_quality
	vegetation_density = p.vegetation_density
	particle_quality = p.particle_quality
	lighting_effects = p.lighting_effects
	dynamic_lighting = p.dynamic_lighting
	fps_limit = p.fps_limit
	depth_of_field = p.depth_of_field


func set_value(key: String, value: Variant) -> void:
	if key == "volumes":
		volumes = value
	else:
		set(key, value)
	apply()
	save_settings()


func apply() -> void:
	Engine.max_fps = fps_limit
	var vp := get_tree().root.get_viewport() if is_inside_tree() else null
	if vp:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	for bus_name in volumes.keys():
		var idx := AudioServer.get_bus_index(bus_name)
		if idx >= 0:
			var v: float = clampf(volumes[bus_name], 0.0, 1.0)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.0001)))
			AudioServer.set_bus_mute(idx, v <= 0.001)
	changed.emit()


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in _keys():
		cf.set_value("settings", k, get(k))
	cf.save(PATH)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in _keys():
		if cf.has_section_key("settings", k):
			var v = cf.get_value("settings", k)
			if typeof(v) == typeof(get(k)) or (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(get(k)) in [TYPE_INT, TYPE_FLOAT]):
				set(k, v)


func to_dict() -> Dictionary:
	var d := {}
	for k in _keys():
		d[k] = get(k)
	return d


func _keys() -> PackedStringArray:
	return PackedStringArray(["quality", "render_scale", "shadow_quality", "vegetation_density", "particle_quality",
		"lighting_effects", "dynamic_lighting", "fps_limit", "volumes", "force_touch_controls", "show_minimap", "show_perf_overlay",
		"camera_zoom", "joystick_deadzone", "depth_of_field", "dof_strength", "camera_shake", "damage_numbers",
		"ambient_life", "death_penalty", "survival_mode", "tool_durability"])
