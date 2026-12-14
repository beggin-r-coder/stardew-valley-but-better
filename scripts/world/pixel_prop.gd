@tool
class_name PixelProp
extends Node3D
## A pixel-art sprite placed in the 3D world (trees, rocks, decorations) with an
## optional simple collider. Visual children are generated at load time, so scenes
## only store the prop id + settings and art can be regenerated freely.

@export var prop_id := "tree_oak_round":
	set(v):
		prop_id = v
		_rebuild()
@export_range(0.0, 0.3) var wind := 0.0:
	set(v):
		wind = v
		_rebuild()
## Cut a see-through hole when this prop hides the player.
@export var occlude := false:
	set(v):
		occlude = v
		_rebuild()
@export var collision_radius := 0.0:
	set(v):
		collision_radius = v
		_rebuild()
@export var collision_height := 2.0
@export var cast_shadows := true:
	set(v):
		cast_shadows = v
		_rebuild()
@export var emission := 0.0
## Optional visibility range (m) for small props; 0 = always visible.
@export var visibility_range := 0.0

var sprite: Sprite3D
var body: StaticBody3D


func _ready() -> void:
	add_to_group(&"billboards")
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if sprite:
		sprite.queue_free()
		sprite = null
	if body:
		body.queue_free()
		body = null
	sprite = Sprite3D.new()
	sprite.name = "Sprite"
	PixelProps.configure(sprite, prop_id, wind, occlude, emission)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if visibility_range > 0.0:
		sprite.visibility_range_end = visibility_range
		sprite.visibility_range_end_margin = 2.0
	add_child(sprite)
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam:
		sprite.global_rotation.y = cam.global_rotation.y
	if collision_radius > 0.0:
		body = StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = collision_radius
		shape.height = collision_height
		cs.shape = shape
		cs.position.y = collision_height * 0.5
		body.add_child(cs)
		add_child(body)


func face_camera_yaw(yaw: float) -> void:
	if sprite:
		sprite.global_rotation.y = yaw
