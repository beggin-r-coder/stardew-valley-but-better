class_name BoarEnemy
extends Enemy
## Wild Boar: alert snort, scrapes the ground while a charge lane is telegraphed,
## then commits to a straight charge (direction locked: side-step or dodge through
## it). Hitting a tree or wall stuns it, which is the best moment to strike.

const CHARGE_SPEED := 9.5
const CHARGE_TIME := 0.85
const STUN_TIME := 2.2

var _stunned := false
## double_charge: whether the follow-up charge is still owed.
var _second := false
var _charges := 0


func _on_alert() -> void:
	_charges = 0
	Sound.play_at(&"enemy_attack", global_position, 0.8)


func _wants_attack(p: Player) -> bool:
	# The follow-up charge turns on the spot, from wherever the first one ended.
	var reach := def.attack_trigger_range * (2.0 if _charges % 2 == 1 and has_trait("double_charge") else 1.0)
	return p != null and _dist <= reach and _dist >= 1.6


func _chase(delta: float, p: Player) -> void:
	if _dist < 1.6:
		# too close to build up a charge: back off a little
		_steer(global_position - dir_to(p.global_position) * 2.0, def.move_speed)
		return
	super._chase(delta, p)


func _begin_prepare() -> void:
	_stunned = false
	_charges += 1
	_attack_dir = dir_to(target.global_position) if target else Vector3.FORWARD
	anim.face_screen(_to_screen(_attack_dir))
	_play(&"windup", true)
	Sound.play_at(&"enemy_attack", global_position)
	telegraph.show_shape(Telegraph.Shape.RECT, global_position, Vector2(1.2, CHARGE_SPEED * CHARGE_TIME), _attack_dir)


func _begin_attack() -> void:
	_play(&"charge", true)


func _attack_update(_delta: float, _p: Player) -> bool:
	_desired = _attack_dir * CHARGE_SPEED
	velocity.x = _desired.x
	velocity.z = _desired.z
	_sweep(def.attack_def, _attack_dir)
	if state_t > 0.12 and is_on_wall():
		_stunned = true
		_desired = Vector3.ZERO
		velocity = Vector3.ZERO
		CombatFeel.shake(_attack_dir, 0.25)
		CombatFeel.spark(global_position + _attack_dir * 0.6 + Vector3(0, 0.5, 0))
		Sound.play_at(&"impact", global_position, 0.7)
		CombatFeel.text_popup(global_position + Vector3(0, 1.3, 0), "Stunned!", Color(1.0, 0.9, 0.5))
		return true
	if state_t >= CHARGE_TIME:
		_desired = Vector3.ZERO
		_second = has_trait("double_charge") and _charges % 2 == 1
		return true
	return false


func _next_cooldown() -> float:
	if _second:
		_second = false
		return 0.0
	return super._next_cooldown()


func _recover_time() -> float:
	if _stunned:
		_charges = 0
		return STUN_TIME
	return 0.25 if has_trait("double_charge") and _charges % 2 == 1 else def.recover_time


func receive_hit(hit: HitInfo) -> bool:
	var ok := super.receive_hit(hit)
	if ok and _stunned and state == State.HURT:
		state = State.RECOVER  # a stunned boar stays stunned when hit
	return ok
