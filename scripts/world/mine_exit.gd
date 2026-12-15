class_name MineExit
extends Interactable
## Both ends of the mine shaft: the entrance on the surface ("Enter") and the
## ladder inside ("Climb out"). The transition itself is done by Game.

signal used(exit: MineExit)

## true = the surface entrance, false = the ladder inside the mine.
var surface := false


func _ready() -> void:
	kind = Kind.INSTANT
	focus_priority = 2
	if surface:
		prompt_verb = "Enter"
		display_name = "the Old Mine"
	else:
		prompt_verb = "Climb out of"
		display_name = "the mine"
	add_to_group(&"mine_exits")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.1
	cs.shape = sh
	cs.position.y = 0.6
	add_child(cs)


func can_interact(player: Node) -> bool:
	return not (player is Player and (player as Player).is_in_combat_action())


func begin(_player: Node) -> bool:
	return true


func complete(player: Node) -> void:
	used.emit(self)
	interaction_completed.emit(player)
