class_name SpiritEnemy
extends Enemy
## Corrupted Forest Spirit: drifts along a patrol, keeps its distance, and casts a
## delayed blast on the spot where the player stood when the cast began. The danger
## circle fills while it charges, so moving out of it in time avoids all damage.

const KEEP_MIN := 3.0
const KEEP_MAX := 5.5
const BLAST_RADIUS := 1.7

var _strafe := 1.0
var _blasted := false


func _on_spawned() -> void:
	_strafe = 1.0 if _rng.randf() < 0.5 else -1.0


func _on_alert() -> void:
	Sound.play_at(&"enemy_attack", global_position, 1.3)


func _chase(_delta: float, p: Player) -> void:
	var to := dir_to(p.global_position)
	if _dist < KEEP_MIN:
		_steer(global_position - to * 2.0, def.chase_speed)
	elif _dist > KEEP_MAX:
		_steer(p.global_position, def.chase_speed)
	else:
		var side := to.cross(Vector3.UP) * _strafe
		_steer(global_position + side * 2.0, def.move_speed * 0.6)
		if _rng.randf() < 0.01:
			_strafe = -_strafe
	anim.face_screen(_to_screen(to))


func _wants_attack(p: Player) -> bool:
	return p != null and _dist <= def.attack_trigger_range


func _begin_prepare() -> void:
	_blasted = false
	_attack_point = target.global_position if target else global_position
	_face(_attack_point)
	_play(&"cast", true)
	Sound.play_at(&"enemy_attack", global_position, 1.4)
	telegraph.show_shape(Telegraph.Shape.CIRCLE, _attack_point, Vector2.ONE * BLAST_RADIUS * 2.0, Vector3.FORWARD,
		Color(0.75, 0.35, 1.0))


func _begin_attack() -> void:
	_play(&"attack", true)


func _attack_update(_delta: float, _p: Player) -> bool:
	if not _blasted:
		_blasted = true
		hitbox.global_position = _attack_point
		var a := def.attack_def
		for hb in hitbox.sweep(a, Vector3.FORWARD):
			var info := build_hit(a, hb)
			info.direction = (_flat(hb.global_position - _attack_point)).normalized()
			info.knockback = info.direction * a.knockback
			if hb.deliver(info):
				_on_hit_landed(hb)
		hitbox.position = Vector3.ZERO
		CombatFeel.ring(_attack_point + Vector3(0, 0.3, 0), 0.4)
		CombatFeel.spark(_attack_point + Vector3(0, 0.5, 0))
		CombatFeel.shake(Vector3.ZERO, 0.2)
		Sound.play_at(&"impact", _attack_point, 0.6)
	if state_t >= 0.45:
		if has_trait("blink") and target:
			_blink()
		return true
	return false


## Vanish and reappear on the far side of the player, at casting distance.
func _blink() -> void:
	var space := get_world_3d().direct_space_state
	var hit := {}
	var a0 := _rng.randf() * TAU
	for k in 8:
		var a := a0 + k * TAU / 8.0
		var to := target.global_position + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(KEEP_MIN + 0.5, KEEP_MAX)
		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 4.0, to + Vector3.DOWN * 6.0, 1))
		if not hit.is_empty() and _flat(Vector3(hit.position) - home).length() <= territory + 2.0:
			break
		hit = {}
	if hit.is_empty():
		return
	CombatFeel.ring(global_position + Vector3(0, 0.4, 0), 0.3)
	global_position = Vector3(hit.position) + Vector3.UP * 0.2
	CombatFeel.ring(global_position + Vector3(0, 0.4, 0), 0.3)
	Sound.play_at(&"dew", global_position, 1.6)
