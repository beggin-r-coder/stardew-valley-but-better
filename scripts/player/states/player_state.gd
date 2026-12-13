class_name PlayerState
extends RefCounted
## Base class for player states. Future states (attack, dodge, cast, swim, climb,
## hurt, death) slot in by subclassing and registering in PlayerStateMachine.

var player: Player
var machine: PlayerStateMachine


func enter(_data: Dictionary) -> void:
	pass


func exit() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass


## Return true if the state consumed the interact request.
func on_interact_pressed() -> bool:
	return false


func allows_ui() -> bool:
	return true
