class_name ResourceRegrowth
extends Node
## Centralised regrowth for depleted resource nodes (trees, rocks, ore, plants),
## replacing Phase 2's per-node countdown timers. Each depleted node is scheduled
## at an absolute game hour; one WorldSimulation pass checks them all.
## Occupancy rule: if a player-built piece now stands where the node would grow
## back, the building wins - the node stays dormant and is re-checked later.

const INTERVAL_HOURS := 0.05
const BLOCKED_RETRY_HOURS := 2.0

static var instance: ResourceRegrowth

var sim: WorldSimulation
var construction: ConstructionManager
var farm: FarmManager
var _pending := {}  # instance id -> ResourceNode


func _ready() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func now() -> float:
	return sim.now() if sim else 0.0


func hours_for(seconds: float) -> float:
	return seconds / (sim.seconds_per_hour() if sim else 40.0)


func schedule(node: ResourceNode) -> void:
	_pending[node.get_instance_id()] = node


func unschedule(node: ResourceNode) -> void:
	_pending.erase(node.get_instance_id())


func pending_count() -> int:
	return _pending.size()


func is_blocked(node: ResourceNode) -> bool:
	var p := node.global_position
	if construction and construction.is_occupied(p, 0.5):
		return true
	if farm and farm.plots.has(FarmManager.cell_of(p)):
		return true
	return false


func simulate(_from_h: float, to_h: float) -> void:
	for k in _pending.keys():
		var n: ResourceNode = _pending[k]
		if not is_instance_valid(n) or not n.is_depleted():
			_pending.erase(k)
			continue
		if n.regrow_at >= 0.0 and to_h >= n.regrow_at:
			if is_blocked(n):
				n.regrow_at = to_h + BLOCKED_RETRY_HOURS
			else:
				_pending.erase(k)
				n.respawn()


## Debug: every depleted node grows back now (still respecting buildings).
func regrow_all() -> int:
	var c := 0
	for k in _pending.keys():
		var n: ResourceNode = _pending[k]
		if is_instance_valid(n) and not is_blocked(n):
			n.respawn()
			_pending.erase(k)
			c += 1
	return c
