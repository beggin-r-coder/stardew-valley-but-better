extends Node
## Bakes the region's NavigationMesh from its static colliders and saves it to
## scenes/world/regions/verdant_wilds_data/navmesh.res (loaded by WorldRegion).
##   godot --headless --path . res://tools/build/bake_navmesh.tscn
## Re-run after rebuilding the region (tools/build/build_region.tscn).

const REGION := "res://scenes/world/regions/verdant_wilds.tscn"
const OUT := "res://scenes/world/regions/verdant_wilds_data/navmesh.res"


func _ready() -> void:
	var region: Node3D = load(REGION).instantiate()
	add_child(region)
	await get_tree().physics_frame
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.4
	nm.agent_height = 1.2
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	nm.filter_baking_aabb = AABB(Vector3(-40, -4, -38), Vector3(84, 16, 76))
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, region)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("navmesh: %d polygons, %d vertices, %d ms" % [nm.get_polygon_count(), nm.get_vertices().size(), Time.get_ticks_msec() - t0])
	var err := ResourceSaver.save(nm, OUT, ResourceSaver.FLAG_COMPRESS)
	print("navmesh saved: ", err == OK)
	get_tree().quit()
