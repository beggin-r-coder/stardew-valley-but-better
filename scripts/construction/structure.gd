class_name Structure
extends StaticBody3D
## The instantiated view of one construction record. Holds no state of its own:
## everything persistent (position, rotation, health, door state, container
## contents, production queue) lives in ConstructionManager's records / services
## and is re-applied whenever the node is (re)built, so freeing and recreating
## a Structure (region streaming, load) can never lose or duplicate anything.

var def: BuildableDefinition
var record: Dictionary
var manager: Node  # ConstructionManager
var meshes: Array = []
var door_pivot: Node3D
var door_shapes: Array = []
var lights: Array = []
var action: Interactable
var _night := 0.0


func setup(p_def: BuildableDefinition, p_record: Dictionary, p_manager: Node) -> void:
	def = p_def
	record = p_record
	manager = p_manager
	name = "S_%s" % record.id
	collision_layer = 1
	collision_mask = 0
	add_to_group(&"structures")
	var parts := BuildMaterials.build_parts(def, self, null, self)
	meshes = parts.meshes
	door_pivot = parts.door
	door_shapes = parts.door_shapes
	lights = parts.lights
	for spr in parts.props:
		add_to_group(&"billboards")
		(spr as Sprite3D).set_meta(&"prop", true)
	var cut := 0.0
	if def.placement == BuildableDefinition.Placement.CELL_UPPER and not def.provides_floor:
		cut = 2.0  # roofs vanish while the player is inside
	elif def.placement in [BuildableDefinition.Placement.EDGE, BuildableDefinition.Placement.DOOR]:
		cut = 1.0  # walls on the camera side are cut above head height
	for m in meshes:
		(m as GeometryInstance3D).set_instance_shader_parameter(&"cut_mode", cut)
	if not lights.is_empty():
		add_to_group(&"night_listeners")
		Settings.changed.connect(_apply_lights)
		_apply_lights()
	for sc in parts.scenes:
		var inst := sc as Node3D
		if inst is Campfire:
			(inst as Campfire).production_id = String(record.id) if def.behaviour == BuildableDefinition.Behaviour.PRODUCTION else ""
		add_child(inst)
	_add_behaviour()
	if def.behaviour == BuildableDefinition.Behaviour.DOOR:
		_apply_door(bool(record.get("open", false)), false)


func face_camera_yaw(yaw: float) -> void:
	for c in get_children():
		if c is Sprite3D and c.has_meta(&"prop"):
			(c as Sprite3D).global_rotation.y = yaw


func _add_behaviour() -> void:
	var B := BuildableDefinition.Behaviour
	match def.behaviour:
		B.DOOR, B.BED, B.SEAT:
			var a := StructureAction.new()
			a.structure = self
			a.position = Vector3(0, 0.6, 0)
			action = a
			add_child(a)
		B.CONTAINER:
			var chest := StorageChest.new()
			var inv: Inventory = manager.call(&"container_for", String(record.id))
			chest.configure(inv, def.display_name, _has_prop(), String(record.id))
			action = chest
			add_child(chest)
			manager.call(&"hook_container", chest)
		B.STATION:
			var st := CraftingStation.new()
			st.station_id = def.station_id
			st.display_name = def.display_name
			action = st
			add_child(st)
			manager.call(&"hook_station", st)
		B.PRODUCTION:
			# campfire-type stations carry their own ProductionStation (scene part)
			if parts_have_scene():
				return
			var ps := ProductionStation.new()
			ps.station_id = def.station_id
			ps.state_id = String(record.id)
			ps.display_name = def.display_name
			ps.position = Vector3(0, 0.5, 0)
			action = ps
			add_child(ps)


func parts_have_scene() -> bool:
	for p in def.parts:
		if p is Dictionary and (p as Dictionary).has("scene"):
			return true
	return false


func _has_prop() -> bool:
	for p in def.parts:
		if p is Dictionary and (p as Dictionary).has("prop"):
			return true
	return false


# ------------------------------------------------------------------ door
func is_open() -> bool:
	return bool(record.get("open", false))


func toggle_door() -> void:
	_apply_door(not is_open(), true)


func _apply_door(open: bool, animate: bool) -> void:
	record["open"] = open
	for cs in door_shapes:
		(cs as CollisionShape3D).disabled = open
	if door_pivot:
		var target := -88.0 if open else 0.0
		if animate:
			var tw := create_tween()
			tw.tween_property(door_pivot, "rotation_degrees:y", target, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			door_pivot.rotation_degrees.y = target
	if animate:
		Sound.play_at(&"chop" if open else &"stone", global_position, 1.6)


# ------------------------------------------------------------------ visuals
func set_highlight(c: Color) -> void:
	for m in meshes:
		(m as GeometryInstance3D).set_instance_shader_parameter(&"highlight", c)


func set_night(f: float) -> void:
	_night = f
	_apply_lights()


func _apply_lights() -> void:
	var at := global_position if is_inside_tree() else BuildMaterials.v3(record.pos)
	var on: bool = _night > 0.3 or bool(manager.call(&"is_underground_at", at))
	var allowed := Settings.lighting_effects or Settings.quality >= Settings.Quality.MEDIUM
	for l in lights:
		(l as OmniLight3D).visible = on and allowed


func world_aabb() -> AABB:
	var b := AABB(global_position - Vector3(def.footprint.x, 0, def.footprint.z) * 0.5, def.footprint)
	return b
