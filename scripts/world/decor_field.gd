class_name DecorField
extends MultiMeshInstance3D
## One chunk of instanced decorative sprites (grass tufts, flowers, pebbles).
## Thousands of decorations cost one draw call per chunk; density follows
## Settings.vegetation_density by trimming visible_instance_count (instances are
## stored pre-shuffled so trimming thins out evenly).


func _ready() -> void:
	Settings.changed.connect(_apply)
	_apply()


func _apply() -> void:
	# grass tufts throw little shadows on High / Ultra (one extra draw per chunk)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Settings.shadow_quality >= 2 \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if multimesh:
		multimesh.visible_instance_count = int(multimesh.instance_count * clampf(Settings.vegetation_density, 0.0, 1.0))
