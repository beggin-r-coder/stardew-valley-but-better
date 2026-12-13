class_name LocomotionState
extends PlayerState
## Shared logic for Idle / Walk / Run: movement, facing, animation selection.

var running := false


func physics_update(delta: float) -> void:
	var input := player.read_move_input()
	var wants_run := Input.is_action_pressed("sprint") and input.length() > 0.2 and player.stats.can_sprint()
	player.movement.step(delta, input, wants_run)
	if wants_run and player.movement.horizontal_speed() > player.movement.walk_speed * 0.8:
		player.stats.drain_sprint(delta)
	else:
		player.stats.tick(delta)
	var v := player.velocity
	var hv := Vector3(v.x, 0, v.z)
	if hv.length() > 0.25:
		player.anim.set_facing_screen(player.movement.to_screen(hv))
	var speed := player.movement.horizontal_speed()
	var next := &"idle"
	if speed > player.movement.walk_speed + 0.4:
		next = &"run"
	elif speed > 0.35:
		next = &"walk"
	if next != machine.current_name:
		machine.change(next)
	else:
		_update_anim_speed(speed)


func _update_anim_speed(speed: float) -> void:
	if machine.current_name == &"walk":
		player.anim.speed_scale = clampf(speed / player.movement.walk_speed, 0.6, 1.3)
	elif machine.current_name == &"run":
		player.anim.speed_scale = clampf(speed / player.movement.run_speed, 0.7, 1.2)


func on_interact_pressed() -> bool:
	return player.try_begin_interaction()
