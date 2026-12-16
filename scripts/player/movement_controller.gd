class_name MovementController
extends Node
## Camera-relative 8-directional ground movement for a CharacterBody3D.
## Responsive but eased: velocity approaches its target exponentially, so starts,
## stops and turns flow instead of snapping, and the sprite animation never pops. All tuning values are exported.

@export var walk_speed := 3.1
@export var run_speed := 5.4
@export var acceleration := 38.0
@export var deceleration := 30.0
@export var turn_boost := 2.0  ## extra acceleration when reversing direction
## 1/s; ~63% of the speed change happens within 1/sharpness seconds
@export var accel_sharpness := 19.0
@export var stop_sharpness := 23.0
@export var gravity := 22.0
@export var max_fall_speed := 30.0
@export_range(0.0, 1.0) var input_deadzone := 0.12

var body: CharacterBody3D
var camera_basis := Basis.IDENTITY  ## yaw-only basis of the active camera
var speed_multiplier := 1.0  ## from CharacterStats.speed (equipment / level)


func setup(p_body: CharacterBody3D) -> void:
	body = p_body
	body.floor_max_angle = deg_to_rad(46.0)
	body.floor_snap_length = 0.35
	body.floor_constant_speed = true
	body.floor_stop_on_slope = true
	body.max_slides = 4


## Converts a 2D input vector (x right, y down) into a world-space XZ direction.
func world_direction(input: Vector2) -> Vector3:
	if input.length() < input_deadzone:
		return Vector3.ZERO
	var right := camera_basis.x
	right.y = 0.0
	var fwd := -camera_basis.z
	fwd.y = 0.0
	var dir := right.normalized() * input.x - fwd.normalized() * input.y
	# analog magnitude preserved, diagonals normalised
	return dir.normalized() * minf(input.length(), 1.0)


func step(delta: float, input: Vector2, running: bool, can_move := true, bonus := 0.0) -> void:
	var dir := world_direction(input) if can_move else Vector3.ZERO
	var target_speed := (run_speed if running else walk_speed) * speed_multiplier + bonus
	var target := dir * target_speed
	var hv := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var rate := acceleration if dir != Vector3.ZERO else deceleration
	if dir != Vector3.ZERO and hv.dot(target) < 0.0:
		rate *= turn_boost
	# eased response: exponential approach (soft start, soft stop, smooth arcs when
	# turning) plus a small linear term so the body still settles exactly
	var sharp := (accel_sharpness if dir != Vector3.ZERO else stop_sharpness)
	if dir != Vector3.ZERO and hv.dot(target) < 0.0:
		sharp *= turn_boost
	hv = hv.lerp(target, 1.0 - exp(-sharp * delta))
	hv = hv.move_toward(target, rate * 0.12 * delta)
	var vy := body.velocity.y
	if body.is_on_floor():
		vy = -0.5
	else:
		vy = maxf(vy - gravity * delta, -max_fall_speed)
	body.velocity = Vector3(hv.x, vy, hv.z)
	body.move_and_slide()


func horizontal_speed() -> float:
	return Vector2(body.velocity.x, body.velocity.z).length()


## World XZ vector -> screen space (x right, y down) for sprite facing.
func to_screen(v: Vector3) -> Vector2:
	var right := camera_basis.x
	var fwd := -camera_basis.z
	fwd.y = 0.0
	return Vector2(v.dot(right), -v.dot(fwd.normalized()))
