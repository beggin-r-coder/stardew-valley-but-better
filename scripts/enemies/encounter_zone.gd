class_name EncounterZone
extends Node3D
## Spawns and maintains a population of one enemy type inside a circular area.
##
## Rules (all data): max_alive, respawn delay after a kill, spawn probability per
## check, minimum distance from the player (no popping in next to them), time of day
## (any / day / night), a difficulty multiplier (health, damage, XP) and global safe
## zones: nothing ever spawns inside a SafeZone (the starting clearing).

enum TimeRule { ANY, DAY, NIGHT }

const CHECK_INTERVAL := 2.0
const ARCHETYPE_SCRIPTS := {
	EnemyDefinition.Archetype.SLIME: preload("res://scripts/enemies/slime_enemy.gd"),
	EnemyDefinition.Archetype.BOAR: preload("res://scripts/enemies/boar_enemy.gd"),
	EnemyDefinition.Archetype.SPIRIT: preload("res://scripts/enemies/spirit_enemy.gd"),
}

## Safe circles [Vector2 centre (x, z), radius] shared by all zones.
static var safe_zones: Array = []

@export var enemy: EnemyDefinition
@export var radius := 6.0
@export var max_alive := 2
@export var respawn_seconds := 90.0
@export_range(0.0, 1.0) var spawn_chance := 0.6
@export var min_player_distance := 9.0
@export var time_rule: TimeRule = TimeRule.ANY
@export var difficulty := 1.0
## Extra leash beyond the zone radius before enemies give up a chase.
@export var leash := 7.0
@export var zone_id := ""

var alive: Array[Enemy] = []
var _cooldowns: Array[float] = []   # one timer per killed enemy
var _check_t := 0.0
var _rng := RandomNumberGenerator.new()
var _initial_done := false


func _ready() -> void:
	if has_meta("population_seed"): _rng.seed = get_meta("population_seed")
	else: _rng.randomize()
	add_to_group(&"encounter_zones")
	_check_t = _rng.randf() * CHECK_INTERVAL


static func is_safe(p: Vector3) -> bool:
	for z in safe_zones:
		if Vector2(p.x, p.z).distance_to(z[0]) < float(z[1]):
			return true
	return false


func _physics_process(delta: float) -> void:
	for i in range(_cooldowns.size() - 1, -1, -1):
		_cooldowns[i] -= delta
		if _cooldowns[i] <= 0.0:
			_cooldowns.remove_at(i)
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = CHECK_INTERVAL
	_prune()
	if not _time_ok():
		return
	var free := max_alive - alive.size() - _cooldowns.size()
	if free <= 0:
		return
	# first fill happens at once (world start); later spawns roll the dice
	if not _initial_done:
		_initial_done = true
		for i in free:
			spawn_one()
		return
	if _rng.randf() < spawn_chance:
		spawn_one()


func cooldown_state(sim: WorldSimulation) -> Dictionary:
	var deadlines := []
	for left in _cooldowns: deadlines.append(sim.now()+left/sim.seconds_per_hour())
	return {"until":deadlines}

func restore_cooldowns(state: Dictionary,sim: WorldSimulation) -> void:
	_cooldowns.clear()
	if not state.get("until") is Array: return
	for deadline in state.until:
		if typeof(deadline) not in [TYPE_FLOAT,TYPE_INT]: continue
		var left := (float(deadline)-sim.now())*sim.seconds_per_hour()
		if left>0: _cooldowns.append(left)
		if _cooldowns.size()>=max_alive: break

func _time_ok() -> bool:
	if time_rule == TimeRule.ANY:
		return true
	var wt := get_tree().get_first_node_in_group(&"world_time")
	var night := wt != null and bool(wt.call("is_night"))
	return night if time_rule == TimeRule.NIGHT else not night


func _prune() -> void:
	for i in range(alive.size() - 1, -1, -1):
		if not is_instance_valid(alive[i]):
			alive.remove_at(i)


## Spawns one enemy at a valid point. Returns it, or null if no valid point was found.
func spawn_one() -> Enemy:
	if enemy == null:
		return null
	var p := _player_pos()
	for attempt in 8:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * radius
		var at := global_position + Vector3(cos(a) * r, 0, sin(a) * r)
		if is_safe(at):
			continue
		if p != Vector3.INF and _flat_dist(at, p) < min_player_distance:
			continue
		var ground := _ground(at)
		if ground == Vector3.INF:
			continue
		var e: Enemy = ARCHETYPE_SCRIPTS[enemy.archetype].new()
		e.force_direct = has_meta("frontier")
		e.setup(enemy, global_position, radius + leash, difficulty)
		e.name = "%s_%d" % [enemy.id, _rng.randi() % 100000]
		get_parent().add_child(e)
		e.global_position = ground + Vector3(0, 0.05, 0)
		e.defeated.connect(_on_defeated)
		alive.append(e)
		return e
	return null


func _on_defeated(e: Enemy) -> void:
	alive.erase(e)
	_cooldowns.append(respawn_seconds * _rng.randf_range(0.85, 1.2))


## Removes every enemy (new game / load) and resets timers so zones refill.
func reset() -> void:
	for e in alive:
		if is_instance_valid(e):
			e.queue_free()
	alive.clear()
	_cooldowns.clear()
	_initial_done = false
	_check_t = 0.5


func _player_pos() -> Vector3:
	var pl := get_tree().get_first_node_in_group(&"player") as Node3D
	return pl.global_position if pl else Vector3.INF


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 20.0, at + Vector3.DOWN * 20.0, 1))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.75 or (hit.position as Vector3).y < -0.45:
		return Vector3.INF  # steep, water, or nothing
	var name_l := String((hit.collider as Node).name).to_lower()
	if not name_l.contains("terrain"):
		return Vector3.INF  # landed on a rock / building, not open ground
	# room to stand
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, (hit.position as Vector3) + Vector3(0, 0.7, 0))
	q.collision_mask = 1
	if not space.intersect_shape(q, 1).is_empty():
		return Vector3.INF
	return hit.position
