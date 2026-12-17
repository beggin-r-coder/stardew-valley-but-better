class_name MeshBatch
extends RefCounted
## Collects static geometry per material and commits it as one MeshInstance per
## (material, shadow, cut mode): a whole village of boxes, slabs and gables becomes
## a handful of draw calls. Uses the construction piece shader (world-space pixel
## texturing, cloud shadows, indoor cut-away) so village and player buildings match.

const TERRAIN_DIR := "res://assets/textures/terrain/"

var _groups := {}   # key -> {"st": SurfaceTool, "mat": Material, "shadow": bool, "cut": float}
static var _tinted := {}


## Material by texture id (structures dir, or "terrain/<name>"), optionally tinted.
static func mat(id: String, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s|%s" % [id, tint.to_html()]
	if _tinted.has(key):
		return _tinted[key]
	var m: ShaderMaterial
	if id.begins_with("terrain/"):
		m = ShaderMaterial.new()
		m.shader = BuildMaterials.SHADER
		var tex: Texture2D = load(TERRAIN_DIR + id.trim_prefix("terrain/") + ".png")
		m.set_shader_parameter(&"albedo_tex", tex)
		m.set_shader_parameter(&"tex_size", float(tex.get_width()))
		m.set_shader_parameter(&"meadow", id == "terrain/grass")
	elif tint == Color.WHITE:
		m = BuildMaterials.material(id)
	else:
		m = BuildMaterials.material(id).duplicate() as ShaderMaterial
	if tint != Color.WHITE:
		m.set_shader_parameter(&"tint", tint)
	_tinted[key] = m
	return m


func _group(m: Material, shadow := true, cut := 0.0) -> SurfaceTool:
	var key := "%d|%s|%.0f" % [m.get_instance_id(), shadow, cut]
	if not _groups.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_groups[key] = {"st": st, "mat": m, "shadow": shadow, "cut": cut}
	return _groups[key].st


func box(m: Material, center: Vector3, size: Vector3, basis := Basis.IDENTITY, shadow := true, cut := 0.0) -> void:
	_group(m, shadow, cut).append_from(BuildMaterials.box(size), 0, Transform3D(basis, center))


func plane(m: Material, center: Vector3, size: Vector2, shadow := false, cut := 0.0) -> void:
	_group(m, shadow, cut).append_from(BuildMaterials.quad(size), 0, Transform3D(Basis.IDENTITY, center))


## Signed offsets and half extents let the shader weather all four edges,
## even on diagonals and at the ends of lanes of different lengths.
func dirt_lane(m: Material, center: Vector3, size: Vector2, basis: Basis) -> void:
	var st := _group(m, false)
	var half_size := size * 0.5
	var extent := half_size + Vector2.ONE * 0.55
	for corner: Vector2 in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1),
			Vector2(-1,-1), Vector2(1,1), Vector2(-1,1)]:
		var offset := extent * corner
		st.set_normal(Vector3.UP)
		st.set_uv(offset)
		st.set_uv2(half_size)
		st.add_vertex(center + basis * Vector3(offset.x, 0, offset.y))


## One flat triangle (both faces when double is true).
func tri(m: Material, a: Vector3, b: Vector3, c: Vector3, double := true, shadow := true, cut := 0.0) -> void:
	var st := _group(m, shadow, cut)
	var n := (b - a).cross(c - a).normalized()
	for v in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)
	if double:
		for v in [a, c, b]:
			st.set_normal(-n)
			st.set_uv(Vector2(v.x, v.y))
			st.add_vertex(v)


func commit(parent: Node3D, name_prefix := "Batch") -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var i := 0
	for key in _groups:
		var g: Dictionary = _groups[key]
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [name_prefix, i]
		i += 1
		mi.mesh = (g.st as SurfaceTool).commit()
		mi.material_override = g.mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		if float(g.cut) > 0.0:
			mi.set_instance_shader_parameter(&"cut_mode", float(g.cut))
		out.append(mi)
	_groups.clear()
	return out
