class_name InteractState
extends PlayerState
## Instant interaction: short reach animation, the target fires on the reach frame.

var target: Interactable
var fired := false


func enter(data: Dictionary) -> void:
	target = data.target
	fired = false
	player.face_point(target.get_focus_point())
	player.anim.play(&"interact", true)
	player.anim.animation_finished.connect(_on_finished)
	player.anim.frame_changed.connect(_on_frame)


func exit() -> void:
	for sig in [player.anim.animation_finished, player.anim.frame_changed]:
		for c in sig.get_connections():
			if c.callable.get_object() == self:
				sig.disconnect(c.callable)
	if not fired and is_instance_valid(target):
		target.cancel(player)


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)


func _on_frame(_anim: StringName, frame: int) -> void:
	if frame == 2 and not fired:
		_fire()


func _on_finished(_anim: StringName) -> void:
	if not fired:
		_fire()
	if machine.current == self:
		machine.change(&"idle")


func _fire() -> void:
	fired = true
	if is_instance_valid(target):
		target.complete(player)


func on_interact_pressed() -> bool:
	return true
