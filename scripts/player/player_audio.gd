class_name PlayerAudio
extends Node
## Footsteps synced to the contact frames of the walk/run cycles; the sound
## follows the ground under the player (grass, dirt, water) via GroundFX.

@export var animation: AnimationController
@export var body: Node3D
## Frames on which a foot touches the ground for each looping locomotion animation.
@export var contact_frames := {&"walk": [0, 4], &"run": [0, 4]}


func _ready() -> void:
	if animation:
		animation.frame_changed.connect(_on_frame)


func _on_frame(anim: StringName, frame: int) -> void:
	var frames: Array = contact_frames.get(anim, [])
	if frame in frames and body:
		var ground := body.get_node_or_null("GroundFX") as GroundFX
		var ev: StringName = ground.footstep_event() if ground else &"footstep"
		Sound.play_at(ev, body.global_position, 1.15 if anim == &"run" else 1.0)
