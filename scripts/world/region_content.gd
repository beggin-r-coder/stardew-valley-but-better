class_name RegionContent
extends Node3D
## Phase 2 gameplay content for the Verdant Wilds, placed on top of the baked region
## scene at startup: discovery locations, encounter zones, the shrine and corrupted
## grove landmarks, the ruin reward cache and iron veins. Kept as data here (not in
## the 25-minute region bake) so encounters can be tuned without rebuilding terrain.
## Everything snaps to the ground with a raycast once physics is ready.

signal ready_built

const RES_SCENE := preload("res://scenes/world/resources/resource_node.tscn")

## Safe circles where nothing hostile spawns: [x, z, radius].
const SAFE := [[0.5, 4.5, 11.0]]

## [id, title, subtitle, x, z, radius, xp]
const DISCOVERIES := [
	["adventurers_clearing", "Adventurer's Clearing", "Where every journey begins", 0.5, 4.5, 6.0, 10],
	["whispering_woods", "Whispering Woods", "The trees murmur when the wind is still", 1.0, 22.0, 7.0, 40],
	["abandoned_campsite", "Abandoned Campsite", "Someone left in a hurry", -17.0, 16.0, 5.0, 40],
	["river_crossing", "Forest River Crossing", "Cold water, old planks", 11.8, -2.0, 5.0, 30],
	["stone_ruins", "Forgotten Stone Ruins", "Older than any map", 28.5, -22.0, 7.0, 60],
	["forest_shrine", "Ancient Forest Shrine", "A quiet light that never goes out", -30.5, -21.0, 6.0, 60],
	["corrupted_grove", "Corrupted Grove", "Something here is wrong", 30.0, 26.0, 8.0, 80],
]

## [id, enemy, x, z, radius, max_alive, respawn_s, chance, time_rule, difficulty]
const ZONES := [
	["slimes_south", "forest_slime", 2.0, 21.0, 6.0, 3, 70.0, 0.6, 0, 1.0],
	["slimes_west", "forest_slime", -14.0, -6.0, 5.0, 2, 80.0, 0.5, 0, 1.0],
	["slimes_camp", "forest_slime", -22.0, 22.0, 5.0, 2, 80.0, 0.5, 0, 1.0],
	["boar_meadow", "wild_boar", 20.0, -8.0, 6.0, 1, 150.0, 0.5, 0, 1.0],
	["boar_ruins", "wild_boar", 23.5, -15.0, 5.0, 1, 180.0, 0.5, 0, 1.15],
	["slimes_east_night", "forest_slime", 34.0, 8.0, 5.0, 2, 90.0, 0.5, 2, 1.2],
	["spirit_grove", "corrupted_spirit", 30.0, 26.0, 6.0, 1, 240.0, 0.6, 0, 1.0],
	["spirit_shrine_night", "corrupted_spirit", -27.0, -16.0, 5.0, 1, 300.0, 0.5, 2, 1.2],
]

## [id, x, z]
const IRON := [["iron_deposit_00", 33.0, -19.5], ["iron_deposit_01", 22.5, -26.5], ["iron_deposit_02", 35.5, 21.0]]

var built := false


func _ready() -> void:
	name = "Phase2Content"
	add_to_group(&"billboards")
	EncounterZone.safe_zones.clear()
	for s in SAFE:
		EncounterZone.safe_zones.append([Vector2(s[0], s[1]), s[2]])
	_build.call_deferred()


func _build() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	for d in DISCOVERIES:
		var a := DiscoveryArea.new()
		a.persistent_id = "discover_" + d[0]
		a.name = a.persistent_id
		a.title = d[1]
		a.subtitle = d[2]
		a.radius = d[5]
		a.xp = d[6]
		add_child(a)
		a.global_position = ground(d[3], d[4])
	_build_shrine()
	_build_grove()
	_build_cache()
	var iron: ResourceNodeData = load("res://data/world/resource_nodes/iron_deposit.tres")
	for e in IRON:
		var n: ResourceNode = RES_SCENE.instantiate()
		n.data = iron
		n.persistent_id = e[0]
		n.name = e[0]
		add_child(n)
		n.global_position = ground(e[1], e[2])
	for z in ZONES:
		var zone := EncounterZone.new()
		zone.zone_id = z[0]
		zone.name = "Zone_" + z[0]
		zone.enemy = load("res://data/enemies/%s.tres" % z[1])
		zone.radius = z[4]
		zone.max_alive = z[5]
		zone.respawn_seconds = z[6]
		zone.spawn_chance = z[7]
		zone.time_rule = z[8]
		zone.difficulty = z[9]
		add_child(zone)
		zone.global_position = ground(z[2], z[3])
	built = true
	ready_built.emit()


func ground(x: float, z: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -20, z), 1)
	var hit := space.intersect_ray(q)
	return hit.position if hit else Vector3(x, 0, z)


func _prop(id: String, at: Vector3, collide_r := 0.0, emission := 0.0) -> Sprite3D:
	var holder := Node3D.new()
	holder.name = id
	add_child(holder)
	holder.global_position = at
	var s := Sprite3D.new()
	PixelProps.configure(s, id, 0.0, false, emission)
	holder.add_child(s)
	if collide_r > 0.0:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = collide_r
		cyl.height = 2.0
		cs.shape = cyl
		cs.position.y = 1.0
		b.add_child(cs)
		holder.add_child(b)
	var cam := get_viewport().get_camera_3d()
	if cam:
		s.global_rotation.y = cam.global_rotation.y
	_billboards.append(s)
	return s


var _billboards: Array[Sprite3D] = []


## Keeps runtime-placed prop sprites facing the camera like the baked ones.
func face_camera_yaw(yaw: float) -> void:
	for s in _billboards:
		if is_instance_valid(s):
			s.global_rotation.y = yaw


var _lights: Array[OmniLight3D] = []


## Landmark lights follow the campfire rule (off on Low without lighting effects)
## and fade out with distance, so they cost no extra light passes when far away.
func _landmark_light(color: Color, rng: float, energy: float, at: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = rng
	l.light_energy = energy
	l.distance_fade_enabled = true
	l.distance_fade_begin = 22.0
	l.distance_fade_length = 6.0
	add_child(l)
	l.global_position = at
	_lights.append(l)
	if _lights.size() == 1:
		Settings.changed.connect(_apply_light_quality)
	_apply_light_quality()
	return l


func _apply_light_quality() -> void:
	for l in _lights:
		l.visible = Settings.lighting_effects or Settings.quality >= Settings.Quality.MEDIUM


func _build_shrine() -> void:
	var c := ground(-30.5, -22.0)
	var shrine := _prop("forest_shrine", c, 1.0, 0.0)
	shrine.hide()
	preload("res://scripts/world/sanctuary.gd").new().build(self,c,"watcher")
	preload("res://scripts/world/sanctuary.gd").new().build(self,ground(-30.5,-23.1),"arch")
	_landmark_light(Color(0.55, 0.95, 0.85), 4.5, 0.9, c + Vector3(0, 0.7, 0.5))
	var fire: Node3D = load("res://scenes/world/structures/campfire.tscn").instantiate()
	fire.name = "ShrineCampfire"
	add_child(fire)
	fire.global_position = ground(-28.6, -19.6)


func _build_grove() -> void:
	var spots := [[27.0, 23.5], [33.5, 24.0], [29.5, 29.5], [25.5, 28.0], [34.0, 29.0]]
	for p in spots:
		_prop("corrupted_tree", ground(p[0], p[1]), 0.35)
	_landmark_light(Color(0.7, 0.35, 1.0), 7.0, 0.7, ground(30.0, 26.5) + Vector3(0, 1.5, 0))


func _build_cache() -> void:
	var cache := RewardCache.new()
	cache.name = "RuinCache"
	cache.persistent_id = "ruin_cache"
	cache.title = "Ruin Cache"
	cache.xp = 60
	var t := LootTable.new()
	var rows := [["stone_sword", 1, 1, 1.0, true], ["healing_potion", 2, 2, 1.0, true], ["iron_ore", 2, 3, 1.0, true],
		["rope", 2, 3, 1.0, true]]
	var arr: Array[LootEntry] = []
	for r in rows:
		var e := LootEntry.new()
		e.item = load("res://data/items/%s.tres" % r[0])
		e.min_quantity = r[1]
		e.max_quantity = r[2]
		e.chance = r[3]
		e.guaranteed = r[4]
		arr.append(e)
	t.entries = arr
	cache.loot = t
	add_child(cache)
	cache.global_position = ground(26.6, -22.6)


## New game: every enemy goes, zones refill from scratch.
func reset_encounters() -> void:
	for z in get_children():
		if z is EncounterZone:
			(z as EncounterZone).reset()
