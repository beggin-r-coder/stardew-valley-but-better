class_name Interactable
extends Area3D
## Base class for anything the player can interact with. Lives on physics layer 3
## ("interactable") and is discovered by the player's InteractionDetector.
##
## TIMED interactions (gathering) run through the player's Gather state with a progress
## bar and can be cancelled; INSTANT interactions (stations, signs) fire immediately.

enum Kind { TIMED, INSTANT }

signal interaction_completed(by: Node)

@export var kind: Kind = Kind.INSTANT
@export var prompt_verb := "Use"
@export var display_name := "Object"
@export var focus_priority := 0
## Animation the player plays while interacting.
@export var player_animation: StringName = &"interact"

var _busy := false


func _init() -> void:
	collision_layer = 4  # layer 3: interactable
	collision_mask = 0
	monitoring = false
	monitorable = true


func can_interact(_player: Node) -> bool:
	return not _busy


## Short reason shown when can_interact() is false (e.g. "Requires an axe").
func get_block_reason(_player: Node) -> String:
	return ""


func get_prompt(_player: Node) -> String:
	return "%s %s" % [prompt_verb, display_name]


func get_duration(_player: Node) -> float:
	return 0.0


## Ground point the player should face.
func get_focus_point() -> Vector3:
	return global_position


func begin(_player: Node) -> bool:
	if _busy:
		return false
	_busy = true
	return true


func cancel(_player: Node) -> void:
	_busy = false


## Called when a timed interaction finishes or an instant one triggers.
## Must be idempotent per begin(): rewards are granted at most once.
func complete(player: Node) -> void:
	if not _busy:
		return
	_busy = false
	_on_completed(player)
	interaction_completed.emit(player)


func _on_completed(_player: Node) -> void:
	pass
