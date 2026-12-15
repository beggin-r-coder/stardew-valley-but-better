class_name SlimeEnemy
extends Enemy
## Forest Slime: wanders, notices, hops closer, squashes down (telegraph) and lunges
## a short distance in a locked direction, then backs off for a moment.

var _retreat := 0.0


func _on_alert() -> void:
	Sound.play_at(&"slime", global_position)


func _chase(delta: float, p: Player) -> void:
	if _retreat > 0.0:
		_retreat -= delta
		_steer(global_position - dir_to(p.global_position) * 2.0, def.move_speed)
		return
	super._chase(delta, p)


func _attack_update(delta: float, p: Player) -> bool:
	var done := super._attack_update(delta, p)
	if done:
		_retreat = 0.9
	return done
