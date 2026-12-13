class_name RunState
extends LocomotionState


func enter(_data: Dictionary) -> void:
	player.anim.play(&"run")
