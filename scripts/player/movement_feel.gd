class_name MovementFeel
extends Node
## Small, purely cosmetic reactions to how the player moves. Reads the body;
## never changes gameplay state.
##
## * a damped spring squashes and stretches VisualRoot: a stretch when a run
##   starts, a squash on landing, a lean-in on sharp turns, and a slow breath
##   while standing still
## * a dust puff and an airy swish on run starts and quick reversals
## * a soft thud scaled by fall speed on landings

const RUN_START := 3.0
const TURN_SPEED := 2.6
const BREATH_RATE := 1.9
const BREATH_DEPTH := 0.014

var player: Player
var spring := 0.0          ## >0 stretches tall, <0 squashes wide
var _spring_v := 0.0
var _air := 0.0
var _fall_speed := 0.0
var _prev_dir := Vector2.ZERO
var _slow_t := 1.0
var _cool := 0.0
var _breath := 0.0


func setup(p: Player) -> void:
	player = p
	name = "MovementFeel"


## Adds energy to the squash spring (positive stretches).
func kick(amount: float) -> void:
	_spring_v += amount


func _physics_process(delta: float) -> void:
	if player == null or player.is_dead():
		return
	_cool = maxf(_cool - delta, 0.0)
	var v := player.velocity
	var hv := Vector2(v.x, v.z)
	var speed := hv.length()
	var floor := player.is_on_floor()
	if not floor:
		_air += delta
		_fall_speed = minf(_fall_speed, v.y)
	else:
		if _air > 0.2 and _fall_speed < -2.5:
			var hard := clampf(-_fall_speed / 9.0, 0.25, 1.0)
			kick(-5.5 * hard)
			player.dust_puff(int(4 + 6 * hard))
			Sound.play_at(&"land", player.global_position, 1.1 - hard * 0.2, -6.0 + hard * 6.0)
		_air = 0.0
		_fall_speed = 0.0
	if speed < 0.8:
		_slow_t += delta
	elif speed > RUN_START and _slow_t > 0.18 and floor and _cool <= 0.0:
		# A start from rest: lean into it.
		kick(3.2)
		player.dust_puff(3)
		Sound.play_at(&"swish", player.global_position, 1.15)
		_cool = 0.5
		_slow_t = 0.0
	if speed > 0.8:
		_slow_t = 0.0 if speed > RUN_START else _slow_t
		var dir := hv / speed
		if speed > TURN_SPEED and _prev_dir != Vector2.ZERO and dir.dot(_prev_dir) < -0.35 and floor and _cool <= 0.0:
			kick(-2.6)
			player.dust_puff(4)
			Sound.play_at(&"swish", player.global_position, 0.85)
			_cool = 0.35
		_prev_dir = _prev_dir.lerp(dir, clampf(delta * 10.0, 0.0, 1.0)).normalized() if _prev_dir != Vector2.ZERO else dir
	# Critically damped-ish spring back to rest.
	_spring_v += (-spring * 260.0 - _spring_v * 18.0) * delta
	spring = clampf(spring + _spring_v * delta, -0.22, 0.22)


func _process(delta: float) -> void:
	if player == null or player.visual_root == null:
		return
	var still := Vector2(player.velocity.x, player.velocity.z).length() < 0.1 and player.is_on_floor()
	_breath = move_toward(_breath, 1.0 if still else 0.0, delta * 1.5)
	var breathe := sin(Time.get_ticks_msec() * 0.001 * TAU / BREATH_RATE) * BREATH_DEPTH * _breath
	var s := spring + breathe
	# Keep the area roughly constant: taller is narrower.
	player.visual_root.scale = Vector3(1.0 - s * 0.6, 1.0 + s, 1.0)
