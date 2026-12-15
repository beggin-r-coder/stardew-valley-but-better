class_name ProductionStation
extends Interactable
## Interaction for a processing station. All logic and data live in the station's
## ProductionState (ProductionService); this node just opens the station UI.

@export var station_id: StringName = &"furnace"
## Stable id of the ProductionState (construction record id or a world id).
var state_id := ""


func _ready() -> void:
	kind = Kind.INSTANT
	prompt_verb = "Use"
	focus_priority = 2
	add_to_group(&"production_stations")
	ProductionService.ensure(state_id, station_id)
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.9
	cs.shape = s
	add_child(cs)


func state() -> ProductionState:
	return ProductionService.ensure(state_id, station_id)


func get_prompt(_player: Node) -> String:
	var s := ProductionService.get_state(state_id)
	var extra := ""
	if s and not s.queue.is_empty():
		extra = "  (%s %d%%)" % [s.status.to_lower(), int(s.head_fraction() * 100.0)]
	elif s and s.output.used_slots() > 0:
		extra = "  (ready)"
	return "%s %s%s" % [prompt_verb, display_name, extra]


func begin(_player: Node) -> bool:
	return true


func complete(player: Node) -> void:
	if ProductionService.instance:
		ProductionService.instance.open_requested.emit(state(), self)
	interaction_completed.emit(player)
