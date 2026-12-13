class_name IdleState
extends LocomotionState


func enter(_data: Dictionary) -> void:
	player.anim.play(&"idle")
