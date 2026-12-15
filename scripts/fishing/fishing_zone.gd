class_name FishingZone
extends Area3D
## A volume of fishable water (river stretch, pond, underground lake). Lives on the
## "water" physics layer (4, value 8) and is only ever *queried* (point queries from
## the fishing state and the watering can), never monitored, so it costs nothing.

const LAYER := 8

@export var def: FishingZoneDefinition
## World height of the water surface (bobber float height). INF = node height.
var surface_y := INF


func surface() -> float:
	return surface_y if surface_y != INF else global_position.y


func _init() -> void:
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(&"fishing_zones")


func add_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = center - global_position if is_inside_tree() else center
	cs.rotation.y = yaw
	add_child(cs)


## Zone containing a world point, or null.
static func at(world: World3D, p: Vector3) -> FishingZone:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = LAYER
	for hit in world.direct_space_state.intersect_point(q, 4):
		if hit.collider is FishingZone:
			return hit.collider
	return null


## Nearest water point along a line (for "is there water in front of me").
static func water_ahead(world: World3D, from: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var d := 0.6
	while d <= max_dist:
		var p := from + dir * d
		for dy in [0.0, -0.4, -0.8]:
			var z := at(world, Vector3(p.x, p.y + dy, p.z))
			if z:
				return {"zone": z, "point": Vector3(p.x, p.y + dy, p.z), "dist": d}
		d += 0.4
	return {}
