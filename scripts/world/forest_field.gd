class_name ForestField
extends MultiMeshInstance3D
## A chunk of the region's static vegetation (trees, bushes, rocks) baked by the
## region builder into one MultiMesh: one draw call per chunk instead of one per
## sprite. Instances use pixel_sprite.gdshader with an atlas rect in
## INSTANCE_CUSTOM and their look (sway, wind, player cut-out, tint) in COLOR.
##
## The trees' ground positions, scales and ids are kept for gameplay effects that
## need them (falling leaves).

@export var tree_bases := PackedVector3Array()
@export var tree_scales := PackedFloat32Array()
@export var tree_ids := PackedStringArray()


func _ready() -> void:
	add_to_group(&"forest_fields")
