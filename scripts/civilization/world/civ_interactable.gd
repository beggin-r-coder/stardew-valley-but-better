class_name CivInteractable
extends Interactable
## Doors, the noticeboard, the guild contract board and the village road sign:
## an instant interactable that reports `action` / `arg` to Civilization, which owns
## what happens (area transitions, UI). Keeps world objects free of game logic.

signal activated(node: CivInteractable)

## enter | exit | leave_village | enter_village | noticeboard | contract_board
var action := ""
var arg := ""
var radius := 1.1


func _ready() -> void:
	kind = Kind.INSTANT
	focus_priority = 2
	add_to_group(&"civ_interactables")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	cs.position.y = 0.6
	add_child(cs)


func can_interact(player: Node) -> bool:
	return not (player is Player and ((player as Player).is_in_combat_action() or (player as Player).is_dead()))


func begin(_player: Node) -> bool:
	return true


func complete(player: Node) -> void:
	activated.emit(self)
	interaction_completed.emit(player)
