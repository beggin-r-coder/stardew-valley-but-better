class_name ToolState
extends PlayerState
## A short timed tool action: till, plant, water, harvest, hammer, refill.
## Plays an animation and runs the action callback once at the impact moment;
## moving or dodging before that cancels with no effect (nothing consumed twice,
## nothing granted early).
##
## data: {anim, duration, impact (0..1), action: Callable, face: Vector3, label}

var action: Callable
var duration := 0.5
var impact := 0.5
var elapsed := 0.0
var label := ""
var _fired := false


func enter(data: Dictionary) -> void:
	action = data.get("action", Callable())
	duration = maxf(float(data.get("duration", 0.5)), 0.1)
	impact = clampf(float(data.get("impact", 0.5)), 0.0, 1.0)
	label = str(data.get("label", ""))
	elapsed = 0.0
	_fired = false
	if data.has("face"):
		player.face_point(data.face)
	var a: StringName = data.get("anim", &"interact")
	if not player.anim.library.has_animation(a):
		a = &"interact"
	player.set_weapon_visual_for(&"interact")
	player.anim.play(a, true)


func exit() -> void:
	player.gather_progress.emit(0.0, false)


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)
	elapsed += delta
	if not _fired and elapsed > 0.12 and (player.read_move_input().length() > 0.6 or player.input_buffer.consume(&"dodge")):
		machine.change(&"idle")
		return
	if not _fired and elapsed >= duration * impact:
		_fired = true
		if action.is_valid():
			action.call()
	if elapsed >= duration:
		machine.change(&"idle")


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
