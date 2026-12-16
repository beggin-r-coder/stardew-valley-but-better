class_name BuildMaterials
extends RefCounted
## Shared materials and meshes for construction pieces. One ShaderMaterial per
## texture and one BoxMesh per size are reused by every piece, so a house of 40
## pieces costs a handful of materials (the renderer can batch them) and no
## per-piece allocations beyond the MeshInstance itself.

const HOUSE_ART := preload("res://scripts/construction/house_art.gd")
const SHADER := preload("res://assets/shaders/build_piece.gdshader")
const GHOST_SHADER := preload("res://assets/shaders/build_ghost.gdshader")
const TEX_DIR := "res://assets/textures/structures/"
const VALID := Color(0.45, 1.0, 0.55, 0.42)
const INVALID := Color(1.0, 0.35, 0.3, 0.45)

static var _mats := {}
static var _boxes := {}
static var _quads := {}
static var _ghosts := {}


static func material(id: String) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var path := TEX_DIR + id + ".png"
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else load(TEX_DIR + "planks.png")
	m.set_shader_parameter(&"albedo_tex", tex)
	m.set_shader_parameter(&"tex_size", float(tex.get_width()))
	_mats[id] = m
	return m


static func ghost(valid: bool) -> ShaderMaterial:
	if _ghosts.has(valid):
		return _ghosts[valid]
	var m := ShaderMaterial.new()
	m.shader = GHOST_SHADER
	m.set_shader_parameter(&"color", VALID if valid else INVALID)
	m.render_priority = 2
	_ghosts[valid] = m
	return m


static func box(size: Vector3) -> BoxMesh:
	var key := "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if _boxes.has(key):
		return _boxes[key]
	var b := BoxMesh.new()
	b.size = size
	_boxes[key] = b
	return b


static func quad(size: Vector2) -> PlaneMesh:
	var key := "%.3f,%.3f" % [size.x, size.y]
	if _quads.has(key):
		return _quads[key]
	var q := PlaneMesh.new()
	q.size = size
	_quads[key] = q
	return q


static func v3(a: Variant, fallback := Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	if a is Vector3:
		return a
	return fallback


## Builds the visual (and optionally collision) children of a piece from its part
## list. Used by Structure (real pieces) and BuildMode (ghost preview).
static func build_parts(def: BuildableDefinition, parent: Node3D, ghost_valid: Variant = null,
		body: StaticBody3D = null) -> Dictionary:
	var out := {"meshes": [], "door": null, "door_shapes": [], "lights": [], "props": [], "scenes": []}
	var replace_roof := def.id in [&"roof",&"thatch_roof"]
	if replace_roof or def.id in [&"wall",&"window_wall",&"doorway"]:
		out.meshes.append(_detail(parent, String(def.id), Vector3.ZERO, ghost_valid))
	for p in def.parts:
		if not p is Dictionary:
			continue
		var part: Dictionary = p
		var at := v3(part.get("at"), Vector3.ZERO)
		var rot := float(part.get("rot", 0.0))
		if part.has("prop"):
			if ghost_valid == null:
				var spr := Sprite3D.new()
				PixelProps.configure(spr, str(part["prop"]))
				spr.position = at
				parent.add_child(spr)
				out.props.append(spr)
			else:
				var gm := MeshInstance3D.new()
				gm.mesh = box(Vector3(0.8, 0.6, 0.55))
				gm.position = at + Vector3(0, 0.3, 0)
				gm.material_override = ghost(bool(ghost_valid))
				gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(gm)
				out.meshes.append(gm)
			continue
		if part.has("scene"):
			if ghost_valid == null:
				var ps: PackedScene = load(str(part["scene"]))
				if ps:
					var inst := ps.instantiate() as Node3D
					inst.position = at
					out.scenes.append(inst)  # the owner configures, then adds it
			else:
				var sg := MeshInstance3D.new()
				sg.mesh = box(Vector3(0.95, 0.45, 0.95))
				sg.position = at + Vector3(0, 0.22, 0)
				sg.material_override = ghost(bool(ghost_valid))
				sg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(sg)
				out.meshes.append(sg)
			continue
		if part.has("ramp"):
			# walkable slope (stairs): collision only, rising toward -Z
			if body != null:
				var rp := v3(part["ramp"])
				var len := sqrt(rp.y * rp.y + rp.z * rp.z)
				var rcs := CollisionShape3D.new()
				var rsh := BoxShape3D.new()
				rsh.size = Vector3(rp.x, 0.12, len)
				rcs.shape = rsh
				rcs.position = at + Vector3(0, rp.y * 0.5, 0)
				rcs.rotation = Vector3(atan2(rp.y, rp.z), deg_to_rad(rot), 0)
				body.add_child(rcs)
			continue
		if part.has("light"):
			if ghost_valid == null:
				var l: Array = part["light"]
				var light := OmniLight3D.new()
				light.light_color = Color(float(l[0]), float(l[1]), float(l[2]))
				light.light_energy = float(l[3])
				light.omni_range = float(l[4])
				light.position = at
				light.shadow_enabled = false
				parent.add_child(light)
				out.lights.append(light)
			continue
		if replace_roof:
			# Preserve the original stepped support and rain collision volumes.
			if body and part.has("box") and part.get("collide", true):
				var collider := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = v3(part.box)
				collider.shape = shape
				collider.position = at + Vector3.UP * shape.size.y * 0.5
				collider.rotation_degrees.y = rot
				body.add_child(collider)
			continue
		var mi := MeshInstance3D.new()
		var holder: Node3D = parent
		if part.get("door", false):
			# the leaf swings around its hinge edge: pivot node at the hinge
			var pivot := Node3D.new()
			pivot.name = "DoorPivot"
			var size := v3(part.get("box"))
			pivot.position = at - Vector3(size.x * 0.5, 0, 0)
			parent.add_child(pivot)
			holder = pivot
			at = Vector3(size.x * 0.5, 0, 0)
			out.door = pivot
			if def.id == &"door":
				out.meshes.append(_detail(pivot, "door", at, ghost_valid))
		if part.has("quad"):
			var qs: Array = part["quad"]
			mi.mesh = quad(Vector2(float(qs[0]), float(qs[1])))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.mesh = box(v3(part.get("box"), Vector3.ONE))
		mi.position = at + (Vector3(0, v3(part.get("box"), Vector3.ZERO).y * 0.5, 0) if part.has("box") else Vector3(0, 0.01, 0))
		mi.rotation_degrees.y = rot
		if ghost_valid != null:
			mi.material_override = ghost(bool(ghost_valid))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.material_override = material(str(part.get("mat", "planks")))
			mi.visible = not part.get("hidden", false)  # collision-only part (sprite props)
		holder.add_child(mi)
		out.meshes.append(mi)
		if body != null and part.has("box") and part.get("collide", true):
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = v3(part.get("box"))
			cs.shape = sh
			# collision lives on the body (shapes must be direct children of it)
			var local := mi.position if holder == parent else (holder.position + mi.position)
			cs.position = local
			cs.rotation_degrees.y = rot
			body.add_child(cs)
			if part.get("door", false):
				out.door_shapes.append(cs)
	if ghost_valid == null:
		out.meshes = _merge_static(parent, out.meshes)
	return out


static func _detail(parent: Node3D, id: String, at: Vector3, ghost_valid: Variant) -> MeshInstance3D:
	var art := HOUSE_ART.new()
	if not HOUSE_ART.stock.has(id):
		art.panel(id)
	var detail := art.mount(parent, at, id)
	if ghost_valid != null:
		detail.material_override = ghost(bool(ghost_valid))
		detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return detail


## Static parts that share a material (and shadow mode) become one MeshInstance:
## a wall with a window frame is one draw call instead of five. Door leaves (on
## their pivot) and hidden collision-only parts stay separate.
static func _merge_static(parent: Node3D, meshes: Array) -> Array:
	var groups := {}
	var keep: Array = []
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi == null or mi.get_parent() != parent or not mi.visible or mi.material_override == null:
			keep.append(m)
			continue
		var key := "%d:%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	for key in groups:
		var list: Array = groups[key]
		if list.size() == 1:
			keep.append(list[0])
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi in list:
			st.append_from((mi as MeshInstance3D).mesh, 0, (mi as MeshInstance3D).transform)
		var merged := MeshInstance3D.new()
		merged.mesh = st.commit()
		merged.material_override = (list[0] as MeshInstance3D).material_override
		merged.cast_shadow = (list[0] as MeshInstance3D).cast_shadow
		for mi in list:
			parent.remove_child(mi)
			(mi as Node).free()
		parent.add_child(merged)
		keep.append(merged)
	return keep
