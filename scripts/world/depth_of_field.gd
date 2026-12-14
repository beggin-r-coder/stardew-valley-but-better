class_name DepthOfField
extends CanvasLayer
## Post pass over the 3D view, see depth_of_field.gdshader:
## * HD-2D depth of field (tilt-shift). The sharp band tracks the player's rendered
##   screen row and eases after it, so the focus never jumps. Settings.depth_of_field
##   / dof_strength.
## * Colour grade (cool shadows, warm highlights, calmer greens) and light shafts that
##   pour through the canopy when the sun is low and the player is near trees. Both
##   follow Settings.lighting_effects. DayNightController feeds the sun via "post_fx".
## Sits under ScreenGrade (haze/vignette) and every UI layer.

var follow: Node3D           ## what stays in focus (the player)
var _rect: ColorRect
var _mat: ShaderMaterial
var _focus_y := 0.55
var _forest := -1.0   # < 0: not sampled yet
var _sun_low := 0.0
var _fx: GroundFX


func _ready() -> void:
	layer = 0
	add_to_group(&"post_fx")
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/depth_of_field.gdshader")
	_rect.material = _mat
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	visible = Settings.depth_of_field or Settings.lighting_effects
	_mat.set_shader_parameter("strength", clampf(Settings.dof_strength, 0.0, 1.5) if Settings.depth_of_field else 0.0)
	_mat.set_shader_parameter("grade", 1.0 if Settings.lighting_effects else 0.0)
	_mat.set_shader_parameter("taps", [8, 10, 16, 24][clampi(Settings.quality, 0, 3)])
	if not Settings.lighting_effects:
		_mat.set_shader_parameter("shafts", 0.0)


## Called by DayNightController: day progress 0 (6:00) .. 1 (20:00), night factor, sun colour.
func set_sun(day_t: float, night: float, sun_color: Color) -> void:
	_mat.set_shader_parameter("night", night)
	_mat.set_shader_parameter("shaft_dir", -1.0 if day_t < 0.5 else 1.0)
	_mat.set_shader_parameter("shaft_color", sun_color.lightened(0.15))
	# shafts read best with a low sun: morning and late afternoon, none at night
	var low := 1.0 - absf(day_t - 0.5) * 2.0
	_sun_low = (1.0 - smoothstep(0.35, 0.8, low)) * (1.0 - night) if day_t > 0.0 and day_t < 1.0 else 0.0


func _process(delta: float) -> void:
	if not visible or follow == null or not follow.is_inside_tree():
		return
	_update_shafts(delta)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := follow.get_global_transform_interpolated().origin + Vector3(0.0, 0.7, 0.0)
	if cam.is_position_behind(p):
		return
	var h := float(get_viewport().get_visible_rect().size.y)
	var y := clampf(cam.unproject_position(p).y / maxf(h, 1.0), 0.3, 0.75)
	_focus_y = lerpf(_focus_y, y, 1.0 - exp(-5.0 * delta))
	_mat.set_shader_parameter("focus_y", _focus_y)


## Current focus row (0 top .. 1 bottom), for tests.
func focus_row() -> float:
	return _focus_y


func _update_shafts(delta: float) -> void:
	if not Settings.lighting_effects:
		return
	if _fx == null:
		_fx = follow.get_node_or_null("GroundFX") as GroundFX
	var f := 0.0
	if _fx:
		var p := follow.global_position
		for o in [Vector3.ZERO, Vector3(4, 0, 0), Vector3(-4, 0, 0), Vector3(0, 0, -4), Vector3(0, 0, 4)]:
			f += _fx.sample(p + o).g
		f /= 5.0
	# a little light through open meadows too, full beams in the woods
	var goal := 0.25 + 0.75 * smoothstep(0.1, 0.6, f)
	_forest = goal if _forest < 0.0 else lerpf(_forest, goal, 1.0 - exp(-2.5 * delta))
	_mat.set_shader_parameter("shafts", _forest * _sun_low)
