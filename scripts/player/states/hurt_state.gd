class_name HurtState
extends PlayerState
## Hit reaction: short stagger with knockback that decays; control returns quickly.
## A dodge buffered during the stagger fires the moment it ends.

const DURATION := 0.3

var t := 0.0
var knock := Vector3.ZERO


func enter(data: Dictionary) -> void:
	t = 0.0
	knock = data.get("knockback", Vector3.ZERO)
	player.anim.play(&"hurt", true)


func physics_update(delta: float) -> void:
	t += delta
	knock = knock.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
	player.velocity.x = knock.x
	player.velocity.z = knock.z
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	player.move_and_slide()
	player.stats.tick(delta)
	if t >= DURATION:
		if player.input_buffer.consume(&"dodge") and player.try_dodge():
			return
		machine.change(&"idle")


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
