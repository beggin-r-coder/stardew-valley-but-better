class_name WorldRegion
extends Node3D
## Root of a handcrafted region scene (built by tools/build/build_region.gd and
## editable in the editor). Provides spawn point, bounds and persistence helpers.

@export var region_id: StringName = &"verdant_wilds"
@export var display_name := "The Verdant Wilds"
@export var camera_bounds := Rect2(-38, -36, 80, 72)

@onready var spawn_point: Marker3D = get_node_or_null("Markers/Spawn")

## Baked by tools/build/bake_navmesh.tscn from the region's static colliders.
const NAVMESH_PATH := "res://scenes/world/regions/verdant_wilds_data/navmesh.res"

var content: RegionContent


func _ready() -> void:
	if ResourceLoader.exists(NAVMESH_PATH):
		var nr := NavigationRegion3D.new()
		nr.name = "Navigation"
		nr.navigation_mesh = load(NAVMESH_PATH)
		add_child(nr)
	content = RegionContent.new()
	add_child(content)


func get_spawn_transform() -> Transform3D:
	return spawn_point.global_transform if spawn_point else Transform3D.IDENTITY


func menu_camera_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var m := get_node_or_null("Markers")
	if m:
		for c in m.get_children():
			if c.name.begins_with("MenuCam"):
				out.append(c.global_position)
	return out


func persistent_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for n in get_tree().get_nodes_in_group(&"persistent"):
		if is_ancestor_of(n):
			out.append(n)
	return out


func collect_state() -> Dictionary:
	var nodes := {}
	for n in persistent_nodes():
		var id: String = n.get("persistent_id")
		if id != "":
			nodes[id] = n.call("get_save_state")
	var placed: Array = []
	for n in get_tree().get_nodes_in_group(&"placed_objects"):
		var p: Vector3 = n.global_position
		var e := {"item": String(n.get_meta("item_id", "")), "pos": [p.x, p.y, p.z]}
		if n.has_method("get_save_state"):
			e["state"] = n.call("get_save_state")
		placed.append(e)
	return {"nodes": nodes, "placed": placed}


func apply_state(d: Dictionary) -> void:
	var nodes: Dictionary = d.get("nodes", {})
	for n in persistent_nodes():
		var id: String = n.get("persistent_id")
		if nodes.has(id) and nodes[id] is Dictionary:
			n.call("apply_save_state", nodes[id])
		else:
			n.call("reset_state")


func reset_state() -> void:
	for n in persistent_nodes():
		n.call("reset_state")
	if content:
		content.reset_encounters()
	for n in get_tree().get_nodes_in_group(&"placed_objects"):
		n.queue_free()
