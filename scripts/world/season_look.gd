class_name SeasonLook
extends Node
## The world's seasonal colours. Drives the season_grade / season_snow shader
## globals (season.gdshaderinc) and falling leaves, easing between seasons
## over a few seconds when one turns and jumping straight there on load.
##
## Sprite materials opt in with the pixel_sprite "seasonal" flag: PixelProps
## sets it for every prop; baked forest and decor MultiMeshes are flagged at
## runtime by mark_foliage().

const SPRITE_SHADER := preload("res://assets/shaders/pixel_sprite.gdshader")
## rgb: foliage target colour (times luminance), a: how far foliage turns.
const GRADES := [
	Vector4(1.0, 1.0, 1.0, 0.0),     # spring: as painted
	Vector4(1.05, 1.32, 0.55, 0.14), # summer: deep, sunny green
	Vector4(1.95, 1.18, 0.42, 0.58), # autumn: gold and rust
	Vector4(0.95, 1.03, 1.14, 0.42), # winter: frosted, cool
]
const SNOW := [0.0, 0.0, 0.0, 0.55]
const BLEND_SECONDS := 6.0

var season := -1
var grade := Vector4(1, 1, 1, 0)
var snow := 0.0
var _tween: Tween


func _ready() -> void:
	_push()


func set_season(s: int, instant := false) -> void:
	s = clampi(s, 0, 3)
	var first := season < 0
	season = s
	LeafFall.season = s
	for lf in get_tree().get_nodes_in_group(&"leaf_fall"):
		lf.call(&"apply_season")
	if _tween:
		_tween.kill()
	if instant or first or not is_inside_tree():
		grade = GRADES[s]
		snow = SNOW[s]
		_push()
		return
	var g0 := grade
	var s0 := snow
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void:
		grade = g0.lerp(GRADES[s], t)
		snow = lerpf(s0, SNOW[s], t)
		_push(), 0.0, 1.0, BLEND_SECONDS).set_trans(Tween.TRANS_SINE)


func _push() -> void:
	RenderingServer.global_shader_parameter_set(&"season_grade", grade)
	RenderingServer.global_shader_parameter_set(&"season_snow", snow)


## Flags every baked sprite MultiMesh under root (forest fields, decor) as
## seasonal. Characters never use MultiMeshes, so none of them change.
static func mark_foliage(root: Node) -> int:
	var n := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MultiMeshInstance3D:
			var mm := (node as MultiMeshInstance3D).multimesh
			var mats: Array = [(node as GeometryInstance3D).material_override]
			if mm and mm.mesh:
				for i in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(i))
			for m in mats:
				if m is ShaderMaterial and (m as ShaderMaterial).shader == SPRITE_SHADER:
					(m as ShaderMaterial).set_shader_parameter(&"seasonal", true)
					n += 1
		stack.append_array(node.get_children())
	return n
