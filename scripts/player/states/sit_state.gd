class_name SitState
extends PlayerState
## Sitting on a chair or bench: no healing, no checkpoint (that is the campfire's
## rest). Any movement, attack or interact stands back up.

var spot: Node3D
var _t := 0.0


func enter(data: Dictionary) -> void:
	spot = data.get("spot")
	_t = 0.0
	if spot:
		player.global_position = Vector3(spot.global_position.x, player.global_position.y, spot.global_position.z)
		player.reset_physics_interpolation()
	player.anim.play(&"sit", true)


func physics_update(delta: float) -> void:
	_t += delta
	player.velocity = Vector3.ZERO
	player.stats.tick(delta)
	if _t > 0.5 and player.anim.current != &"rest":
		player.anim.play(&"rest", true)
	if _t > 0.25 and (player.read_move_input().length() > 0.5 or player.input_buffer.consume(&"dodge")
			or player.input_buffer.consume(&"light")):
		machine.change(&"idle")


func on_interact_pressed() -> bool:
	machine.change(&"idle")
	return true


func allows_ui() -> bool:
	return false
