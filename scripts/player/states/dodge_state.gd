class_name DodgeState
extends PlayerState
## Quick roll: costs stamina, moves ~3 m with an ease-out curve and grants
## invulnerability frames in its middle. A buffered attack fires on exit.

const DURATION := 0.38
const DISTANCE := 3.1
const IFRAME_START := 0.03
const IFRAME_END := 0.3

var dir := Vector3.FORWARD
var start := Vector3.ZERO
var t := 0.0


func enter(data: Dictionary) -> void:
	dir = data.get("dir", player.facing_vector())
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else player.facing_vector()
	start = player.global_position
	t = 0.0
	player.anim.face_screen(player.movement.to_screen(dir))
	var lib_anim: Dictionary = player.anim.library.animations.get(&"dodge", {})
	var natural := float(lib_anim.get("frames", 6)) / maxf(float(lib_anim.get("fps", 18.0)), 1.0)
	player.anim.play(&"dodge", true, natural / DURATION)
	Sound.play_at(&"dodge", player.global_position)
	player.dust_puff(10)


func exit() -> void:
	player.stats.invulnerable = false


func physics_update(delta: float) -> void:
	var previous := t
	t += delta
	player.stats.invulnerable = t >= IFRAME_START and t <= IFRAME_END
	# speed curve integrates to DISTANCE over DURATION (2x average at start -> 0 at end)
	# Integral over this tick prevents short rolls at low tick rates.
	var before := maxf(0.,1.-previous/DURATION)
	var after := maxf(0.,1.-t/DURATION)
	var v := dir * DISTANCE * (before*before-after*after) / delta
	player.velocity.x = v.x
	player.velocity.z = v.z
	if not player.is_on_floor():
		player.velocity.y -= 22.0 * delta
	player.move_and_slide()
	player.stats.tick(delta)
	if t >= DURATION:
		player.dust_puff(5)
		player.velocity.x *= 0.2
		player.velocity.z *= 0.2
		if player.input_buffer.consume(&"light"):
			player.start_attack(player.next_combo_attack(0), 0, false)
			return
		if player.input_buffer.consume(&"heavy") and player.start_heavy():
			return
		var steer := player.movement.world_direction(player.read_move_input())
		if steer.dot(dir) > .48 and (player.global_position-start).dot(dir)>1.95 and player.is_on_floor():
			player.windstep.remaining = maxf(player.windstep.remaining,1.12)
			var launch := steer*(player.movement.run_speed*player.stats.speed+player.windstep.bonus())
			player.velocity.x = launch.x
			player.velocity.z = launch.z
			machine.change(&"run")
		else:
			machine.change(&"idle")


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
