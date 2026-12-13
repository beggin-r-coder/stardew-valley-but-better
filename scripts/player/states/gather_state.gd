class_name GatherState
extends PlayerState
## Timed interaction: player faces the target, loops the gather animation, shows a
## progress bar and receives the reward exactly once. Moving cancels (no reward).

const CANCEL_GRACE := 0.18

var target: Interactable
var duration := 1.0
var elapsed := 0.0


func enter(data: Dictionary) -> void:
	target = data.target
	duration = maxf(float(data.duration), 0.05)
	elapsed = 0.0
	player.face_point(target.get_focus_point())
	player.anim.play(target.player_animation if target.player_animation != &"" else &"gather", true)
	player.anim.frame_changed.connect(_on_frame)
	player.gather_progress.emit(0.0, true)


func exit() -> void:
	if player.anim.frame_changed.is_connected(_on_frame):
		player.anim.frame_changed.disconnect(_on_frame)
	player.gather_progress.emit(0.0, false)


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)
	if not is_instance_valid(target):
		machine.change(&"idle")
		return
	elapsed += delta
	if elapsed > CANCEL_GRACE and player.read_move_input().length() > 0.5:
		target.cancel(player)
		player.notify_text("Interrupted", true)
		machine.change(&"idle")
		return
	player.gather_progress.emit(clampf(elapsed / duration, 0.0, 1.0), true)
	if elapsed >= duration:
		var t := target
		target = null
		machine.change(&"idle")
		t.complete(player)


func _on_frame(_anim: StringName, frame: int) -> void:
	# impact beat of the gather swing
	if frame == 2 and is_instance_valid(target) and target.has_method("play_hit_feedback"):
		target.play_hit_feedback(player)


func on_interact_pressed() -> bool:
	return true  # swallow spam while gathering


func allows_ui() -> bool:
	return false
