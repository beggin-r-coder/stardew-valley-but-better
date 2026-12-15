class_name GatherState
extends PlayerState
## Gathering. Two modes, chosen by the target:
##
## * timed (plants, branches): one short animation + progress bar, reward once at the end
## * strikes (trees, rocks, ore; ResourceNode.uses_strikes()): the chop / mine swing
##   repeats and every impact frame strikes the node (shake, chips, its health drops);
##   the harvest is granted by the node on the strike that empties it
##
## Moving, attacking or dodging cancels (timed: no reward; strikes: damage dealt so far
## stays on the node for a while, so the player can come back to it).

const CANCEL_GRACE := 0.18
const IMPACT_FRAME := 3

var target: Interactable
var duration := 1.0
var elapsed := 0.0
var strikes := false
var _anim: StringName = &"gather"


func enter(data: Dictionary) -> void:
	target = data.target
	duration = maxf(float(data.duration), 0.05)
	elapsed = 0.0
	strikes = target is ResourceNode and (target as ResourceNode).uses_strikes()
	player.face_point(target.get_focus_point())
	_anim = target.player_animation if target.player_animation != &"" else &"gather"
	if not player.anim.library.has_animation(_anim):
		_anim = &"gather"
	player.set_weapon_visual_for(_anim)
	player.anim.play(_anim, true)
	player.anim.frame_changed.connect(_on_frame)
	player.anim.animation_finished.connect(_on_finished)
	if strikes:
		player.gather_progress.emit(1.0 - (target as ResourceNode).strike_fraction(), true)
	else:
		player.gather_progress.emit(0.0, true)


func exit() -> void:
	if player.anim.frame_changed.is_connected(_on_frame):
		player.anim.frame_changed.disconnect(_on_frame)
	if player.anim.animation_finished.is_connected(_on_finished):
		player.anim.animation_finished.disconnect(_on_finished)
	player.gather_progress.emit(0.0, false)
	if strikes and is_instance_valid(target):
		target.cancel(player)  # release the busy latch; strike damage stays on the node


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)
	if not is_instance_valid(target):
		machine.change(&"idle")
		return
	elapsed += delta
	var buf := player.input_buffer
	if elapsed > CANCEL_GRACE and (player.read_move_input().length() > 0.5 or buf.peek(&"dodge") or buf.peek(&"light")
			or buf.peek(&"heavy")):
		if not strikes:
			target.cancel(player)
			player.notify_text("Interrupted", true)
		machine.change(&"idle")
		return
	if strikes:
		return
	player.gather_progress.emit(clampf(elapsed / duration, 0.0, 1.0), true)
	if elapsed >= duration:
		var t := target
		target = null
		machine.change(&"idle")
		t.complete(player)


func _on_frame(_anim_name: StringName, frame: int) -> void:
	if not is_instance_valid(target):
		return
	if strikes:
		if frame == IMPACT_FRAME:
			var node := target as ResourceNode
			var done := node.strike(player)
			CombatFeel.hitstop(0.035)
			CombatFeel.shake(player.facing_vector(), 0.12)
			player.gather_progress.emit(1.0 - node.strike_fraction() if not done else 1.0, true)
			if done:
				strikes = false  # harvest granted by the node; finish the swing, then stop
				target = null
	elif frame == 2 and target.has_method("play_hit_feedback"):
		target.play_hit_feedback(player)


func _on_finished(_anim_name: StringName) -> void:
	if machine.current != self:
		return
	if strikes and is_instance_valid(target) and not (target as ResourceNode).is_depleted():
		var p := player.stats.gather_power
		if p > 0.0:
			player.anim.play(_anim, true)  # next swing
			return
	if target == null or not strikes:
		if target == null:
			machine.change(&"idle")


func on_interact_pressed() -> bool:
	return true  # swallow spam while gathering


func allows_ui() -> bool:
	return false
