class_name GameCamera
extends Node3D
## Cinematic fixed-angle, low 3/4 perspective camera (HD-2D diorama view).
##
## * Low pitch + narrow field of view: the ground recedes into the distance (depth,
##   aerial haze, far blur) while sprites still read flat-on like 2D art
## * The focus plane keeps one sprite texel = an integer number of screen pixels:
##   zoom dollies the camera so the view height *at the player* is a whole-pixel scale
## * Frame-rate independent exponential smoothing (no jitter at any FPS)
## * Dead zone + velocity look-ahead, separate (slower) vertical smoothing
## * Orthographic size chosen so one sprite texel = an integer number of screen
##   pixels (crisp pixel art at every resolution); zoom steps between integer scales
## * Follows the *interpolated* target transform, so with physics interpolation the
##   camera and the rendered player move in lock-step at any refresh rate (no judder
##   on 90/120 Hz screens or when frame times wobble)
## * Soft dead zone (follow strength eases in) - no stop/start snaps at its edge
## * Orthographic mode is kept (perspective = false) with optional screen-pixel
##   snapping; snapping is meaningless under perspective (parallax), so it is skipped
## * World bounds clamp; no free orbit (fixed view preserves the 2D sprite read)

signal zoom_changed(level: int)

@export var target: Node3D
@export var perspective := true
## Vertical field of view (perspective). Narrow = little distortion, long depth.
@export_range(10.0, 60.0) var fov_deg := 30.0
@export_range(15.0, 70.0) var pitch_deg := 22.0:
	set(v):
		pitch_deg = v
		_update_rig()
@export_range(-180.0, 180.0) var yaw_deg := 0.0:
	set(v):
		yaw_deg = v
		_update_rig()
## Orthographic camera distance; in perspective the distance follows the zoom.
@export var distance := 24.0
## Desired visible world height (m) at the focus plane, zoom level 1, before
## integer pixel snapping.
@export var base_view_height := 9.5
@export var zoom_levels: PackedFloat32Array = PackedFloat32Array([0.75, 1.0, 1.3])
@export var zoom_level := 1
@export var pixels_per_meter := 48.0
@export var integer_pixel_scale := true
@export var follow_sharpness := 6.5
@export var vertical_sharpness := 3.5
@export var dead_zone := 0.25
## Aim this far (m) ahead of the focus along the view direction on the ground, so
## the player stands a little below centre and more of the land ahead shows.
@export var frame_lead := 1.0
## Trees closer to the lens than these fractions of the focus distance dissolve
## (start, fully opaque again), so a foreground crown never fills the screen.
@export var near_fade := Vector2(0.45, 0.68)
@export var look_ahead := 0.83
@export var look_ahead_sharpness := 4.8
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
var _shake_trauma := 0.0
var _shake_dir := Vector2.ZERO
var _shake_t := 0.0


func _ready() -> void:
	# driven every rendered frame from interpolated data; must not be interpolated again
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group(&"game_camera")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE if perspective else Camera3D.PROJECTION_ORTHOGONAL
	cam.fov = fov_deg
	cam.near = 0.5
	# perspective looks far across the land (the region's backdrop ring ends ~70 m out)
	cam.far = 160.0 if perspective else distance * 3.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_update_rig()
	get_viewport().size_changed.connect(_recompute_size)
	Settings.changed.connect(_recompute_size)
	_recompute_size()
	_size = _target_size
	_apply_lens()
	if target:
		snap_to_target()


func _update_rig() -> void:
	if not is_inside_tree() or cam == null:
		return
	var b := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0), EULER_ORDER_YXZ)
	cam.basis = b
	cam.position = b.z * camera_distance()
	RenderingServer.global_shader_parameter_set(&"sprite_stretch", 1.0 / cos(deg_to_rad(pitch_deg)))
	get_tree().call_group(&"billboards", &"face_camera_yaw", deg_to_rad(yaw_deg))


## Distance from the focus point to the lens.
func camera_distance() -> float:
	if perspective:
		return _size / (2.0 * tan(deg_to_rad(fov_deg) * 0.5))
	return distance


func _apply_lens() -> void:
	if perspective:
		var d := camera_distance()
		cam.position = cam.basis.z * d
		RenderingServer.global_shader_parameter_set(&"camera_near_fade", Vector2(d * near_fade.x, d * near_fade.y))
	else:
		cam.size = _size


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
		focus = target.global_position
		_look = Vector3.ZERO
		_apply_position()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		set_zoom(zoom_level + 1)
	elif event.is_action_pressed("zoom_out"):
		set_zoom(zoom_level - 1)


## Directional impact kick (world direction of the hit) + a short decaying tremble.
## Strength 0..1. Settings.camera_shake = false turns every shake off.
func add_shake(direction: Vector3, strength: float) -> void:
	if not Settings.camera_shake:
		return
	var d := Vector2(direction.dot(cam.global_basis.x), -direction.dot(cam.global_basis.y))
	_shake_dir = d.normalized() if d.length() > 0.01 else Vector2.ZERO
	_shake_trauma = clampf(maxf(_shake_trauma, strength), 0.0, 1.0)


func _shake_offset(delta: float) -> Vector3:
	if _shake_trauma <= 0.0:
		return Vector3.ZERO
	_shake_t += delta
	_shake_trauma = maxf(_shake_trauma - delta * 3.2, 0.0)
	var k := _shake_trauma * _shake_trauma * 0.16 * (_size / base_view_height)
	var kick := _shake_dir * k * 1.4
	var tremble := Vector2(sin(_shake_t * 71.0), cos(_shake_t * 53.0)) * k * 0.5
	var o := kick + tremble
	return cam.global_basis.x * o.x + cam.global_basis.y * -o.y


func _process(delta: float) -> void:
	_size = lerpf(_size, _target_size, 1.0 - exp(-zoom_sharpness * delta))
	_apply_lens()
	if cinematic or target == null:
		_apply_position()
		return
	var goal := _target_position()
	var vel := Vector3.ZERO
	# The normal follow target is a marker on the player.
	var body := target as CharacterBody3D
	if not body: body = target.get_parent() as CharacterBody3D
	if body:
		vel = body.velocity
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


## World size of one rendered 3D pixel at the focus plane
## (vertical view extent there / 3D buffer height).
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
	if perspective:
		var fwd := -cam.basis.z
		fwd.y = 0.0
		if fwd.length() > 0.01:
			p += fwd.normalized() * frame_lead * (_size / base_view_height)
	if texel_snap and not perspective:
		# snap in camera-plane coordinates to the screen-pixel grid: a static world
		# shifted by whole pixels cannot shimmer, and 1 px steps read as smooth motion
		var b := cam.global_basis if cam.is_inside_tree() else cam.basis
		var tex := screen_pixel_size()
		var x := snappedf(p.dot(b.x), tex)
		var y := snappedf(p.dot(b.y), tex)
		var z := p.dot(b.z)
		p = b.x * x + b.y * y + b.z * z
	global_position = p + _shake_offset(get_process_delta_time())
