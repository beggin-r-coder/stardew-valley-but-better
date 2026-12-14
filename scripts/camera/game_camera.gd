class_name GameCamera
extends Node3D
## Cinematic fixed-angle orthographic 3/4 camera.
##
## * Frame-rate independent exponential smoothing (no jitter at any FPS)
## * Dead zone + velocity look-ahead, separate (slower) vertical smoothing
## * Orthographic size chosen so one sprite texel = an integer number of screen
##   pixels (crisp pixel art at every resolution); zoom steps between integer scales
## * Follows the *interpolated* target transform, so with physics interpolation the
##   camera and the rendered player move in lock-step at any refresh rate (no judder
##   on 90/120 Hz screens or when frame times wobble)
## * Soft dead zone (follow strength eases in) - no stop/start snaps at its edge
## * Optional pixel snapping of the camera position: whole *screen* pixels, so the
##   world never shimmers but the camera glides in 1 px steps instead of 1 texel
## * World bounds clamp; no free orbit (fixed view preserves the 2D sprite read)

signal zoom_changed(level: int)

@export var target: Node3D
@export_range(20.0, 70.0) var pitch_deg := 40.0:
	set(v):
		pitch_deg = v
		_update_rig()
@export_range(-180.0, 180.0) var yaw_deg := 0.0:
	set(v):
		yaw_deg = v
		_update_rig()
@export var distance := 24.0
## Desired visible world height (m) at zoom level 1 before integer pixel snapping.
@export var base_view_height := 9.5
@export var zoom_levels: PackedFloat32Array = PackedFloat32Array([0.75, 1.0, 1.3])
@export var zoom_level := 1
@export var pixels_per_meter := 48.0
@export var integer_pixel_scale := true
@export var follow_sharpness := 6.5
@export var vertical_sharpness := 3.5
@export var dead_zone := 0.25
@export var look_ahead := 1.1
@export var look_ahead_sharpness := 2.2
@export var zoom_sharpness := 8.0
@export var texel_snap := true
## XZ rectangle the focus point is clamped to (size 0 = unbounded).
@export var bounds := Rect2(-60, -60, 120, 120)

@onready var cam: Camera3D = $Camera3D

var focus := Vector3.ZERO
var _look := Vector3.ZERO
var _size := 10.0
var _target_size := 10.0
var cinematic := false  ## when true the caller drives `focus` directly (menu pan)


func _ready() -> void:
	# driven every rendered frame from interpolated data; must not be interpolated again
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.5
	cam.far = distance * 3.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_update_rig()
	get_viewport().size_changed.connect(_recompute_size)
	Settings.changed.connect(_recompute_size)
	_recompute_size()
	_size = _target_size
	cam.size = _size
	if target:
		snap_to_target()


func _update_rig() -> void:
	if not is_inside_tree() or cam == null:
		return
	var b := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0), EULER_ORDER_YXZ)
	cam.basis = b
	cam.position = b.z * distance
	RenderingServer.global_shader_parameter_set(&"sprite_stretch", 1.0 / cos(deg_to_rad(pitch_deg)))
	get_tree().call_group(&"billboards", &"face_camera_yaw", deg_to_rad(yaw_deg))


func set_zoom(level: int) -> void:
	zoom_level = clampi(level, 0, zoom_levels.size() - 1)
	_recompute_size()
	zoom_changed.emit(zoom_level)


func _recompute_size() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var h := float(vp.get_visible_rect().size.y)
	var want := base_view_height / zoom_levels[zoom_level] / clampf(Settings.camera_zoom, 0.5, 2.0)
	if integer_pixel_scale and h > 0.0:
		# screen pixels per sprite texel, snapped to a whole number
		var k := maxf(1.0, roundf(h / (want * pixels_per_meter)))
		_target_size = h / (k * pixels_per_meter)
	else:
		_target_size = want


func snap_to_target() -> void:
	if target:
		focus = _target_position()
		_look = Vector3.ZERO
		_apply_position()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		set_zoom(zoom_level + 1)
	elif event.is_action_pressed("zoom_out"):
		set_zoom(zoom_level - 1)


func _process(delta: float) -> void:
	_size = lerpf(_size, _target_size, 1.0 - exp(-zoom_sharpness * delta))
	cam.size = _size
	if cinematic or target == null:
		_apply_position()
		return
	var goal := _target_position()
	var vel := Vector3.ZERO
	if target is CharacterBody3D:
		vel = (target as CharacterBody3D).velocity
		vel.y = 0.0
	var look_goal := vel.limit_length(6.0) / 6.0 * look_ahead
	_look = _look.lerp(look_goal, 1.0 - exp(-look_ahead_sharpness * delta))
	goal += _look
	# dead zone on the ground plane
	# soft dead zone: follow strength ramps in over the zone instead of switching on
	var off := Vector2(goal.x - focus.x, goal.z - focus.z)
	var w := smoothstep(0.0, dead_zone, off.length())
	if w > 0.0:
		var t := 1.0 - exp(-follow_sharpness * w * delta)
		focus.x = lerpf(focus.x, goal.x, t)
		focus.z = lerpf(focus.z, goal.z, t)
	focus.y = lerpf(focus.y, goal.y, 1.0 - exp(-vertical_sharpness * delta))
	if bounds.size != Vector2.ZERO:
		focus.x = clampf(focus.x, bounds.position.x, bounds.end.x)
		focus.z = clampf(focus.z, bounds.position.y, bounds.end.y)
	_apply_position()


## Rendered (interpolated) target position; falls back to the raw transform.
func _target_position() -> Vector3:
	if target.is_inside_tree() and get_tree().physics_interpolation:
		return target.get_global_transform_interpolated().origin
	return target.global_position


## World size of one rendered 3D pixel (vertical camera extent / 3D buffer height).
func screen_pixel_size() -> float:
	var vp := get_viewport()
	if vp == null:
		return 1.0 / pixels_per_meter
	var rows := float(vp.get_visible_rect().size.y)
	if vp == get_tree().root:
		rows = float(get_tree().root.size.y)
	rows *= vp.scaling_3d_scale
	return _size / maxf(rows, 1.0)


func _apply_position() -> void:
	var p := focus + Vector3(0.0, 0.6, 0.0)
	if texel_snap:
		# snap in camera-plane coordinates to the screen-pixel grid: a static world
		# shifted by whole pixels cannot shimmer, and 1 px steps read as smooth motion
		var b := cam.global_basis if cam.is_inside_tree() else cam.basis
		var tex := screen_pixel_size()
		var x := snappedf(p.dot(b.x), tex)
		var y := snappedf(p.dot(b.y), tex)
		var z := p.dot(b.z)
		p = b.x * x + b.y * y + b.z * z
	global_position = p
