class_name PropBatch
extends RefCounted

const Grove := preload("res://scripts/world/grove.gd")

## Climate-tinted copies of the shared card materials, one per prop and climate.
static var _tinted := {}

static func is_tree(id: String, biome: int) -> bool:
	return id.begins_with("tree_") or (id=="corrupted_tree" and biome==6) or id=="blossom"

## Start background bakes for the tree meshes these batches will need.
static func request_trees(batches: Dictionary) -> void:
	for climate in batches:
		for id in batches[climate].trees:
			if is_tree(id,climate): Grove.request(id,climate)

static func trees_ready(batches: Dictionary) -> bool:
	for climate in batches:
		for id in batches[climate].trees:
			if is_tree(id,climate) and not Grove.ready(id,climate): return false
	return true

static func commit(parent: Node3D, _props: Dictionary, _decor: Dictionary, biome := -1) -> void:
	for pass_ in [[_props, false], [_decor, true]]:
		var dict: Dictionary = pass_[0]
		for id in dict:
			var list: Array = dict[id]
			var tree: bool = is_tree(id,biome)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			if tree:
				mm.mesh = Grove.mesh_for(id,biome)
			else:
				mm.mesh = _card(id,biome)
			mm.instance_count = list.size()
			for i in list.size():
				var sc := float(list[i][1])
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc if tree else 1.0)), list[i][0]))
			var mmi: MultiMeshInstance3D = DecorField.new() if pass_[1] else MultiMeshInstance3D.new()
			mmi.name = "Props_%s" % id
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pass_[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if tree: mmi.set_meta("grove",true)
			if biome>=0:
				mmi.set_meta("locations",list)
				mmi.visibility_range_end = 35.0 if pass_[1] else 85.0
				mmi.visibility_range_end_margin = 3.0
			parent.add_child(mmi)
	_props.clear()
	_decor.clear()

static func _card(id: String,biome: int) -> QuadMesh:
	var info := PixelProps.info(id)
	var ppm := float(info.get("pixels_per_meter", 48))
	var w := float(info.size[0]) / ppm
	var h := float(info.size[1]) / ppm
	var ax := float(info.anchor[0]) / ppm
	var ay := float(info.anchor[1]) / ppm
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	quad.center_offset = Vector3(w * 0.5 - ax, ay - h * 0.5, 0.0)
	quad.material = PixelProps.material_for(id, 0.05 if id.begins_with("grass") or id.begins_with("flower") else 0.0,
		false, 1.4 if id == "lantern_post" else 0.0)
	if biome in [1,2,4,6]:
		var key := "%s|%d|%d" % [id,biome,quad.material.get_instance_id()]
		if not _tinted.has(key):
			var tinted: ShaderMaterial = quad.material.duplicate()
			tinted.set_shader_parameter("climate",biome)
			_tinted[key] = tinted
		quad.material = _tinted[key]
	return quad
