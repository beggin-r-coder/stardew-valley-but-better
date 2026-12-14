class_name DepthOfField
extends CanvasLayer
## HD-2D depth of field (tilt-shift) over the 3D view, see depth_of_field.gdshader.
## The sharp band tracks the player's rendered screen row and eases after it, so
## the focus never jumps. Sits under ScreenGrade (haze/vignette) and every UI layer.
## Toggled by Settings.depth_of_field; strength follows Settings.dof_strength.

var follow: Node3D           ## what stays in focus (the player)
var _rect: ColorRect
var _mat: ShaderMaterial
var _focus_y := 0.55


func _ready() -> void:
	layer = 0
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
	visible = Settings.depth_of_field
	_mat.set_shader_parameter("strength", clampf(Settings.dof_strength, 0.0, 1.5))
	_mat.set_shader_parameter("taps", [8, 10, 16, 24][clampi(Settings.quality, 0, 3)])


func _process(delta: float) -> void:
	if not visible or follow == null or not follow.is_inside_tree():
		return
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
