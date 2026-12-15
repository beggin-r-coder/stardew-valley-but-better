class_name Telegraph
extends MeshInstance3D
## Ground danger marker shown while an enemy prepares an attack. The fill grows with
## the windup so the player can read exactly when the hit lands.

enum Shape { CIRCLE, RECT, CONE }

const SHADER := preload("res://assets/shaders/telegraph.gdshader")

var _mat: ShaderMaterial


func _init() -> void:
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2.ONE
	mesh = q
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	top_level = true


## size: diameter (circle/cone radius*2) or width x length (rect, length along -Z).
func show_shape(shape: Shape, at: Vector3, size: Vector2, facing: Vector3, color := Color(1.0, 0.32, 0.22)) -> void:
	_mat.set_shader_parameter(&"shape", shape)
	_mat.set_shader_parameter(&"color", color)
	_mat.set_shader_parameter(&"progress", 0.0)
	_mat.set_shader_parameter(&"px_count", Vector2(maxf(size.x * 24.0, 8.0), maxf(size.y * 24.0, 8.0)))
	var f := Vector3(facing.x, 0, facing.z)
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var basis := Basis.looking_at(f, Vector3.UP)
	var center := at
	if shape == Shape.RECT:
		center = at + f * size.y * 0.5
	global_transform = Transform3D(basis.scaled_local(Vector3(size.x, 1.0, size.y)), center + Vector3(0, 0.06, 0))
	visible = true


func set_progress(p: float) -> void:
	_mat.set_shader_parameter(&"progress", clampf(p, 0.0, 1.0))


func hide_shape() -> void:
	visible = false
