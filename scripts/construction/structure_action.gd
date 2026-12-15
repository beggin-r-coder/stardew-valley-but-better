class_name StructureAction
extends Interactable
## Interaction for simple furniture behaviours: doors (open/close), beds (sleep),
## seats (sit). Containers, crafting and production stations use their own
## Interactable classes.

var structure: Structure


func _ready() -> void:
	kind = Kind.INSTANT
	var B := BuildableDefinition.Behaviour
	match structure.def.behaviour:
		B.DOOR:
			focus_priority = 1
		B.BED:
			prompt_verb = "Sleep in"
			focus_priority = 2
		B.SEAT:
			prompt_verb = "Sit on"
	display_name = structure.def.display_name
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.8
	cs.shape = sh
	add_child(cs)


func get_prompt(_player: Node) -> String:
	if structure.def.behaviour == BuildableDefinition.Behaviour.DOOR:
		return "%s Door" % ("Close" if structure.is_open() else "Open")
	return "%s %s" % [prompt_verb, display_name]


func can_interact(player: Node) -> bool:
	if structure.def.behaviour == BuildableDefinition.Behaviour.BED and player is Player:
		return not (player as Player).threat_nearby(10.0)
	return true


func get_block_reason(player: Node) -> String:
	if not can_interact(player):
		return "You can't sleep with enemies nearby!"
	return ""


func begin(_player: Node) -> bool:
	return true


func complete(player: Node) -> void:
	var B := BuildableDefinition.Behaviour
	match structure.def.behaviour:
		B.DOOR:
			structure.toggle_door()
		B.BED:
			if player is Player:
				(player as Player).sleep_requested.emit(structure)
		B.SEAT:
			if player is Player:
				(player as Player).machine.change(&"sit", {"spot": structure})
	interaction_completed.emit(player)
