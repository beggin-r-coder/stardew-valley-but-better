class_name AttackState
extends PlayerState
## One attack move driven by an AttackDefinition: windup -> active -> recovery.
##
## * timings are seconds of game time scaled by the weapon's attack speed, so the move
##   lasts the same at 30, 60 or 120 FPS; the sprite animation is stretched to fit
## * the hitbox sweeps every physics frame of the active phase (one hit per target)
## * attack / dodge presses are buffered (Player.input_buffer) and consumed when the
##   move's cancel window opens: chained light attacks form the 3-hit combo, a dodge
##   cancels the recovery. Nothing restarts an attack mid-swing.

var attack: AttackDefinition
var step := 0
var heavy := false
var t := 0.0
var duration := 1.0
var _speed := 1.0
var _swung := false
var _impact_shown := false
var _forward := Vector3.FORWARD
var _hit_any := false


func enter(data: Dictionary) -> void:
	attack = data.attack
	step = int(data.get("step", 0))
	heavy = bool(data.get("heavy", false))
	t = 0.0
	_swung = false
	_impact_shown = false
	_hit_any = false
	var w := player.equipment.weapon()
	_speed = (w.attack_speed if w else 1.0)
	duration = attack.total_time() / _speed
	player.aim_for_attack(attack.attack_range + (w.range_bonus if w else 0.0))
	_forward = player.facing_vector()
	player.set_weapon_visual_for(attack.animation)
	var lib_anim: Dictionary = player.anim.library.animations.get(attack.animation, {})
	var natural := float(lib_anim.get("frames", 4)) / maxf(float(lib_anim.get("fps", 10.0)), 1.0)
	player.anim.play(attack.animation, true, natural / maxf(duration, 0.05))
	player.hitbox.begin_swing()


func exit() -> void:
	player.combo_step_hint = (step + 1) if _hit_any or step > 0 else 0


func physics_update(delta: float) -> void:
	t += delta
	var real_t := t * _speed  # time on the attack definition's own clock
	var phase := attack.phase_at(real_t)
	var push := Vector3.ZERO
	if phase == &"active":
		if not _swung:
			_swung = true
			Sound.play_at(attack.sfx, player.global_position)
			if attack.vfx != &"none":
				CombatFeel.slash(player.global_position + Vector3(0, 0.62, 0) + _forward * 0.55,
					player.anim.direction, attack.vfx == &"slash_wide", step == 1)
		var k := 1.0 - (real_t - attack.windup) / maxf(attack.active, 0.01)
		push = _forward * attack.lunge / maxf(attack.active, 0.05) * clampf(k, 0.0, 1.0) * 1.6
		_sweep()
	player.movement.step(delta, Vector2.ZERO, false)
	if push != Vector3.ZERO:
		player.velocity.x = push.x
		player.velocity.z = push.z
	player.stats.tick(delta)
	# cancel window: chain the combo or dodge out of the recovery
	if attack.can_cancel_at(real_t):
		if player.input_buffer.consume(&"dodge"):
			if player.try_dodge():
				return
		if not heavy and player.input_buffer.peek(&"light"):
			var next := player.next_combo_attack(step + 1)
			if next != null:
				player.input_buffer.consume(&"light")
				player.start_attack(next, step + 1, false)
				return
		if player.input_buffer.consume(&"heavy"):
			if player.start_heavy():
				return
	if phase == &"done":
		machine.change(&"idle")


func _sweep() -> void:
	var w := player.equipment.weapon()
	var hits := player.hitbox.sweep(attack, _forward, w.range_bonus if w else 0.0)
	for hb in hits:
		var info := player.build_hit(attack, hb)
		if hb.deliver(info):
			_hit_any = true
			player.on_attack_landed(attack, info)


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
