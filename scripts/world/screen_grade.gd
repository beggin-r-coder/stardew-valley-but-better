class_name ScreenGrade
extends CanvasLayer
## Full-screen atmosphere overlay (aerial haze + vignette), see screen_grade.gdshader.
## DayNightController feeds it the sky colour and night factor via the
## "screen_grade" / "night_listeners" groups. Disabled with lighting effects off.

var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	layer = 1
	add_to_group(&"night_listeners")
	add_to_group(&"screen_grade")
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/screen_grade.gdshader")
	_rect.material = _mat
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Settings.changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	visible = Settings.lighting_effects


func set_night(f: float) -> void:
	_mat.set_shader_parameter("night", f)


func set_haze(c: Color) -> void:
	_mat.set_shader_parameter("haze_color", c)
