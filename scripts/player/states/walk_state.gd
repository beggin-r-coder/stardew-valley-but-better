class_name WalkState
extends LocomotionState


func enter(_data: Dictionary) -> void:
	player.anim.play(&"walk")
