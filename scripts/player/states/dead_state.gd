class_name DeadState
extends PlayerState
## Death: input off, death animation holds its last frame, Game shows the death
## screen. Leaving this state only happens through Player.respawn().


func enter(_data: Dictionary) -> void:
	player.stats.invulnerable = true
	player.anim.play(&"death", true)
	player.input_buffer.clear()


func exit() -> void:
	player.stats.invulnerable = false


func physics_update(delta: float) -> void:
	player.velocity.x = lerpf(player.velocity.x, 0.0, 1.0 - exp(-8.0 * delta))
	player.velocity.z = lerpf(player.velocity.z, 0.0, 1.0 - exp(-8.0 * delta))
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	player.move_and_slide()


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
