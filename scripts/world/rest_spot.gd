class_name RestSpot
extends Interactable
## "Rest" interaction attached to every campfire: the player sits down, recovers,
## the campfire becomes the respawn checkpoint and the game saves
## (RestState -> Player.rest_completed -> Game). Refused while enemies threaten.


func _init() -> void:
	super._init()
	kind = Kind.INSTANT
	prompt_verb = "Rest at"
	display_name = "Campfire"
	focus_priority = 1


func _ready() -> void:
	add_to_group(&"rest_spots")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.9
	cs.shape = sh
	cs.position.y = 0.4
	add_child(cs)


func can_interact(player: Node) -> bool:
	return super.can_interact(player) and not (player is Player and (player as Player).threat_nearby(9.0))


func get_block_reason(player: Node) -> String:
	if player is Player and (player as Player).threat_nearby(9.0):
		return "You can't rest with enemies nearby!"
	return ""


## Late at night the campfire offers a full sleep (advances the clock to morning)
## instead of a short rest. Uses the same centralized sleep path as beds.
func is_sleep_time() -> bool:
	var wt := get_tree().get_first_node_in_group(&"world_time")
	if wt == null:
		return false
	var h := float(wt.get(&"hour"))
	return h >= 21.0 or h < 4.5


func get_prompt(player: Node) -> String:
	if is_sleep_time():
		return "Sleep by the %s" % display_name.to_lower()
	return super.get_prompt(player)


func begin(_player: Node) -> bool:
	return true  # instant: never latch busy


func complete(player: Node) -> void:
	if player is Player:
		if is_sleep_time():
			(player as Player).sleep_requested.emit(self)
			return
		(player as Player).machine.change(&"rest", {"spot": self})
