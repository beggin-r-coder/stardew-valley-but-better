class_name RestState
extends PlayerState
## Resting at a campfire: sit down, then recover health and stamina over a few
## seconds while time passes. Completing the rest sets the checkpoint and saves
## (Player.rest_completed). Moving, being hit or an enemy closing in ends it early.

const RECOVER_SECONDS := 3.0

var spot: Node3D
var t := 0.0
var _seated := false
var _done := false
var _heal_rate := 0.0


func enter(data: Dictionary) -> void:
	spot = data.get("spot")
	t = 0.0
	_seated = false
	_done = false
	if spot:
		player.face_point(spot.global_position)
	player.anim.play(&"sit", true)
	_heal_rate = (player.stats.max_health - player.stats.health) / RECOVER_SECONDS
	Sound.play(&"rest")


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	t += delta
	if not _seated and t > 0.5:
		_seated = true
		player.anim.play(&"rest", true)
	if _seated and not _done:
		player.stats.heal(_heal_rate * delta)
		player.stats.restore_stamina(player.stats.max_stamina * delta / RECOVER_SECONDS * 1.5)
		if t >= RECOVER_SECONDS + 0.5:
			_done = true
			player.stats.heal(player.stats.max_health)
			player.rest_completed.emit(spot)
	if player.threat_nearby(9.0):
		player.notify_text("You can't rest with enemies nearby!", true)
		machine.change(&"idle")
		return
	if player.read_move_input().length() > 0.5 or player.input_buffer.consume(&"dodge") \
			or player.input_buffer.consume(&"light"):
		machine.change(&"idle")


func on_interact_pressed() -> bool:
	machine.change(&"idle")
	return true


func allows_ui() -> bool:
	return false
