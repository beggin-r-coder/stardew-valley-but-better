class_name VillagerTalk
extends Interactable
## "E Talk: Mira". Instant interaction that asks Civilization to open the dialogue.
## Refuses (with a reason on the prompt) while the villager is asleep or away.

signal talk_requested(villager: Villager)

var villager: Villager
## Set by NPCManager: false while sleeping / away; reason shown on the prompt.
var available := true
var busy_reason := ""


func _ready() -> void:
	kind = Kind.INSTANT
	prompt_verb = "Talk:"
	focus_priority = 3
	display_name = villager.def.full_name() if villager and villager.def else "Villager"
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.0
	cs.shape = sh
	cs.position.y = 0.8
	add_child(cs)


func can_interact(player: Node) -> bool:
	if not available or not villager.visible:
		return false
	return not (player is Player and ((player as Player).is_in_combat_action() or (player as Player).is_dead()))


func get_block_reason(_player: Node) -> String:
	return busy_reason


func get_focus_point() -> Vector3:
	return villager.global_position


func begin(_player: Node) -> bool:
	return true


func complete(player: Node) -> void:
	talk_requested.emit(villager)
	interaction_completed.emit(player)
