class_name PlayerStateMachine
extends Node
## Minimal finite-state machine for the player. States are plain RefCounted objects
## registered by name; transitions go through change() so enter/exit always pair.

signal state_changed(from: StringName, to: StringName)

var states: Dictionary = {}
var current: PlayerState
var current_name: StringName = &""


func register(state_name: StringName, state: PlayerState, player: Player) -> void:
	state.player = player
	state.machine = self
	states[state_name] = state


func change(state_name: StringName, data: Dictionary = {}) -> void:
	if not states.has(state_name):
		push_error("PlayerStateMachine: unknown state %s" % state_name)
		return
	var prev := current_name
	if current:
		current.exit()
	current = states[state_name]
	current_name = state_name
	current.enter(data)
	state_changed.emit(prev, state_name)


func physics_update(delta: float) -> void:
	if current:
		current.physics_update(delta)
