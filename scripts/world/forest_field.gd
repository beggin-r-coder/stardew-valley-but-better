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
	if tree_ids.is_empty() or DisplayServer.get_name()=="headless": return
	# Preserve the baked atlas entries for rocks and shrubs. The builder
	# stores a tree's root separately from its bottom-aligned sprite offset.
	var roots := {}
	var trees := {}
	for i in tree_ids.size():
		var p := tree_bases[i]
		var id := tree_ids[i]
		roots[Vector2(p.x,p.z).snapped(Vector2.ONE*.001)] = true
		if not trees.has(id): trees[id] = []
		trees[id].append([p,tree_scales[i]])
	var keep := []
	for i in multimesh.instance_count:
		var p := multimesh.get_instance_transform(i).origin
		if not roots.has(Vector2(p.x,p.z).snapped(Vector2.ONE*.001)):
			keep.append(i)
	if keep.size()+tree_ids.size()!=multimesh.instance_count:
		push_warning("Tree anchors changed in "+name)
		return
	var other := MultiMesh.new()
	other.transform_format = MultiMesh.TRANSFORM_3D
	other.use_colors = true
	other.use_custom_data = true
	other.mesh = multimesh.mesh
	other.instance_count = keep.size()
	for i in keep.size():
		other.set_instance_transform(i,multimesh.get_instance_transform(keep[i]))
		other.set_instance_custom_data(i,multimesh.get_instance_custom_data(keep[i]))
		other.set_instance_color(i,multimesh.get_instance_color(keep[i]))
	multimesh = other
	PropBatch.commit(self,trees,{})
