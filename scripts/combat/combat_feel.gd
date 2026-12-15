extends Node
## Autoload "CombatFeel": the game-feel layer shared by every combatant.
##
## * hitstop(): freezes game time for 40-80 ms on confirmed hits (Engine.time_scale),
##   measured in real time so it always ends; overlapping requests extend, never stack.
## * shake(): forwards a directional kick to the GameCamera (respects Settings.camera_shake).
## * damage_number(): pooled Label3D numbers that pop and float (Settings.damage_numbers).
## * slash() / spark() / ring(): pooled pixel-art sprite effects from assets/fx.
## Nothing here touches gameplay state, so disabling any of it cannot change outcomes.

const SLASH := preload("res://assets/fx/slash.png")
const SLASH_WIDE := preload("res://assets/fx/slash_wide.png")
const SPARK := preload("res://assets/fx/spark.png")
const RING := preload("res://assets/fx/ring.png")
const NUMBER_POOL := 14
const FX_POOL := 10
const HITSTOP_SCALE := 0.03

var _stop_until_ms := 0
var _numbers: Array[Label3D] = []
var _number_i := 0
var _fx: Array[Sprite3D] = []
var _fx_i := 0
var hitstop_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if _stop_until_ms > 0 and Time.get_ticks_msec() >= _stop_until_ms:
		_stop_until_ms = 0
		Engine.time_scale = 1.0


func hitstop(seconds: float) -> void:
	if not hitstop_enabled or seconds <= 0.0 or get_tree().paused:
		return
	var until := Time.get_ticks_msec() + int(clampf(seconds, 0.0, 0.12) * 1000.0)
	_stop_until_ms = maxi(_stop_until_ms, until)
	Engine.time_scale = HITSTOP_SCALE


func is_hitstopped() -> bool:
	return _stop_until_ms > 0


## Cancels any running hit-stop (pause menu, death, scene changes).
func clear_hitstop() -> void:
	_stop_until_ms = 0
	Engine.time_scale = 1.0


func shake(direction: Vector3, strength: float) -> void:
	if not Settings.camera_shake or strength <= 0.0:
		return
	for c in get_tree().get_nodes_in_group(&"game_camera"):
		c.call("add_shake", direction, strength)


# ------------------------------------------------------------------ damage numbers
func damage_number(at: Vector3, amount: float, crit := false, color := Color(1, 0.96, 0.86)) -> void:
	if not Settings.damage_numbers or not is_inside_tree():
		return
	var l := _next_number()
	if l == null:
		return
	l.text = str(int(round(amount))) + ("!" if crit else "")
	l.modulate = Color(1.0, 0.82, 0.3) if crit else color
	l.font_size = 40 if crit else 30
	l.global_position = at + Vector3(randf_range(-0.15, 0.15), 0, 0)
	l.visible = true
	l.scale = Vector3.ONE * 0.6
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE * (1.25 if crit else 1.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position:y", at.y + 0.75, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.5)
	tw.chain().tween_callback(func() -> void: l.visible = false)


func text_popup(at: Vector3, text: String, color := Color(0.75, 0.95, 0.6)) -> void:
	if not is_inside_tree():
		return
	var l := _next_number()
	if l == null:
		return
	l.text = text
	l.modulate = color
	l.font_size = 26
	l.global_position = at
	l.visible = true
	l.scale = Vector3.ONE
	var tw := l.create_tween()
	tw.tween_property(l, "global_position:y", at.y + 0.6, 0.9).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.6)
	tw.tween_callback(func() -> void: l.visible = false)


func _next_number() -> Label3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	if _numbers.is_empty() or not is_instance_valid(_numbers[0]) or not _numbers[0].is_inside_tree():
		_numbers.clear()
		for i in NUMBER_POOL:
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.fixed_size = false
			l.pixel_size = 0.012
			l.outline_size = 10
			l.outline_modulate = Color(0.08, 0.05, 0.04, 0.95)
			l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			l.render_priority = 10
			l.outline_render_priority = 9
			l.visible = false
			scene.add_child(l)
			_numbers.append(l)
	var lab := _numbers[_number_i % _numbers.size()]
	_number_i += 1
	var old := (lab.get_meta(&"tw") as Tween) if lab.has_meta(&"tw") else null
	if old and old.is_valid():
		old.kill()
	return lab


# ------------------------------------------------------------------ sprite effects
## Swing trail. screen_dir: 0..7 facing (E, SE, S, ...); mirrored for back-hand swings.
func slash(at: Vector3, screen_dir: int, wide := false, mirrored := false, duration := 0.16) -> void:
	_play_fx(at, SLASH_WIDE if wide else SLASH, 4, duration, -deg_to_rad(screen_dir * 45.0), mirrored, 1.0)


func spark(at: Vector3) -> void:
	_play_fx(at, SPARK, 4, 0.14, 0.0, false, 1.0)


func ring(at: Vector3, duration := 0.45) -> void:
	_play_fx(at, RING, 4, duration, 0.0, false, 1.0)


func _play_fx(at: Vector3, tex: Texture2D, frames: int, duration: float, rot_z: float, flip: bool, scale_k: float) -> void:
	var s := _next_fx()
	if s == null:
		return
	s.texture = tex
	s.hframes = frames
	s.frame = 0
	s.flip_v = flip
	s.global_position = at
	var cam := get_viewport().get_camera_3d()
	var yaw := cam.global_rotation.y if cam else 0.0
	s.global_rotation = Vector3(0, yaw, rot_z)
	s.scale = Vector3.ONE * scale_k
	s.visible = true
	var old := (s.get_meta(&"tw") as Tween) if s.has_meta(&"tw") else null
	if old and old.is_valid():
		old.kill()
	var tw := s.create_tween()
	s.set_meta(&"tw", tw)
	tw.tween_property(s, "frame", frames - 1, duration).from(0)
	tw.tween_callback(func() -> void: s.visible = false)


func _next_fx() -> Sprite3D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	if _fx.is_empty() or not is_instance_valid(_fx[0]) or not _fx[0].is_inside_tree():
		_fx.clear()
		for i in FX_POOL:
			var s := Sprite3D.new()
			s.pixel_size = 1.0 / 48.0
			s.shaded = false
			s.double_sided = true
			s.no_depth_test = false
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.render_priority = 5
			s.visible = false
			scene.add_child(s)
			_fx.append(s)
	var s2 := _fx[_fx_i % _fx.size()]
	_fx_i += 1
	return s2
