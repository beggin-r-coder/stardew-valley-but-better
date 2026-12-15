class_name ProductionService
extends Node
## Registry + WorldSimulation system for every ProductionState, keyed by stable id
## (a construction record id, or a fixed id for world stations). States outlive
## their station nodes. One simulate() call advances all of them.

signal job_completed(state_id: String, recipe: CraftingRecipe)
signal open_requested(state: ProductionState, station: Node)

## Game hours between simulation passes (~4 real seconds at the default clock).
const INTERVAL_HOURS := 0.1

static var states := {}
static var instance: ProductionService


func _ready() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


static func get_state(id: String) -> ProductionState:
	return states.get(id)


static func ensure(id: String, station: StringName) -> ProductionState:
	if not states.has(id):
		states[id] = ProductionState.new(id, station)
	var s: ProductionState = states[id]
	s.station_id = station
	return s


static func remove_state(id: String) -> void:
	states.erase(id)


func simulate(from_h: float, to_h: float) -> void:
	var dh := to_h - from_h
	if dh <= 0.0:
		return
	for id in states.keys():
		var s: ProductionState = states[id]
		if s.queue.is_empty():
			continue
		for r in s.simulate(dh):
			job_completed.emit(id, r)


func to_dict() -> Dictionary:
	var d := {}
	for id in states:
		d[id] = (states[id] as ProductionState).to_dict()
	return d


func load_dict(d: Dictionary) -> void:
	states.clear()
	for id in d:
		if d[id] is Dictionary:
			var s := ProductionState.new(str(id), StringName(str(d[id].get("station", ""))))
			s.load_dict(d[id])
			states[str(id)] = s


static func clear_all() -> void:
	states.clear()
