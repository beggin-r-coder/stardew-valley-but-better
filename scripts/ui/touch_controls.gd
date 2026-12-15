class_name TouchControls
extends CanvasLayer
## On-screen controls for touch devices. Everything is translated into InputMap
## actions (Input.action_press / action_release), so the player code has exactly
## one input path for keyboard, controller and touch.
##
## * Dynamic joystick: appears wherever the left thumb lands (left 45% of the screen)
##   and drives move_left/right/up/down with analogue strength.
## * Buttons on the right: Attack, Dodge, Interact, Sprint (hold), Use, Bag, Build, Pause.
## * Multi-touch: every finger is tracked by its touch index.
## * Safe area aware (notches / rounded corners).
## On desktop it can be forced on (Settings.force_touch_controls); the mouse then
## acts as a single finger so the layout can be tested without a device.

const SKIN := "res://assets/ui/skin/"
const JOY_RADIUS := 78.0
const MOUSE_INDEX := 64

## Returns true when a screen position belongs to other UI (e.g. the hotbar).
var exclusion_check: Callable

var _canvas: Control
var _buttons: Array[Dictionary] = []
var _joy_index := -1
var _joy_center := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_rest := Vector2.ZERO
var _touch_to_button := {}
var _tex := {}
var _safe := Rect2()


func _ready() -> void:
	layer = 5
	for n in ["joystick_base", "joystick_knob", "touch_button", "glyph_hand", "glyph_run", "glyph_bag",
			"glyph_pause", "glyph_craft", "glyph_sword", "glyph_dodge", "glyph_build"]:
		_tex[n] = load(SKIN + n + ".png")
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)
	# radius in px, glyph, action
	_buttons = [
		{"id": "attack", "action": &"attack", "glyph": "glyph_sword", "r": 60.0},
		{"id": "dodge", "action": &"dodge", "glyph": "glyph_dodge", "r": 42.0},
		{"id": "interact", "action": &"interact", "glyph": "glyph_hand", "r": 44.0},
		{"id": "sprint", "action": &"sprint", "glyph": "glyph_run", "r": 40.0},
		{"id": "use", "action": &"use_item", "glyph": "glyph_craft", "r": 36.0},
		{"id": "bag", "action": &"inventory", "glyph": "glyph_bag", "r": 32.0},
		{"id": "build", "action": &"build", "glyph": "glyph_build", "r": 30.0},
		{"id": "pause", "action": &"pause", "glyph": "glyph_pause", "r": 26.0},
	]
	for b in _buttons:
		b["down"] = false
	get_viewport().size_changed.connect(_layout)
	Settings.changed.connect(_update_enabled)
	_layout()
	_update_enabled()


func _update_enabled() -> void:
	visible = Settings.uses_touch_controls()
	if not visible:
		release_all()


func set_active(on: bool) -> void:
	_canvas.visible = on
	if not on:
		release_all()


func is_active() -> bool:
	return visible and _canvas.visible


func button_pos(id: String) -> Vector2:
	for b in _buttons:
		if b.id == id:
			return b.pos
	return Vector2.INF


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	_safe = Rect2(Vector2.ZERO, vs)
	var sa := DisplayServer.get_display_safe_area()
	var ws := DisplayServer.window_get_size()
	if sa.size.x > 0 and ws.x > 0 and Settings.is_mobile():
		var k := vs / Vector2(ws)
		_safe = Rect2(Vector2(sa.position) * k, Vector2(sa.size) * k).intersection(_safe)
	var br := _safe.end - Vector2(40, 40)
	# right thumb fights: attack is the big resting-thumb button, dodge and interact
	# sit one short reach away, utility buttons further out
	var pos := {
		"attack": br + Vector2(-70, -70),
		"dodge": br + Vector2(-195, -30),
		"interact": br + Vector2(-60, -200),
		"sprint": br + Vector2(-300, -30),
		"use": br + Vector2(-175, -170),
		"bag": br + Vector2(-80, -310),
		"build": br + Vector2(-190, -300),
		"pause": Vector2(_safe.end.x - 46, _safe.position.y + 96),
	}
	for b in _buttons:
		b["pos"] = pos[b.id]
	_joy_rest = Vector2(_safe.position.x + 150, _safe.end.y - 150)
	if _joy_index < 0:
		_joy_center = _joy_rest
	_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_active():
		return
	var ev := event
	# Mouse events synthesised from real touches (emulate_mouse_from_touch) would be
	# handled twice; only genuine mouse input stands in for a finger.
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev is InputEventMouseButton and not Settings.is_mobile():
		if ev.button_index != MOUSE_BUTTON_LEFT:
			return
		var t := InputEventScreenTouch.new()
		t.index = MOUSE_INDEX
		t.position = ev.position
		t.pressed = ev.pressed
		ev = t
	elif ev is InputEventMouseMotion and not Settings.is_mobile():
		if not (ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
			return
		var d := InputEventScreenDrag.new()
		d.index = MOUSE_INDEX
		d.position = ev.position
		ev = d
	if ev is InputEventScreenTouch:
		_on_touch(ev)
	elif ev is InputEventScreenDrag:
		_on_drag(ev)


func _on_touch(t: InputEventScreenTouch) -> void:
	if t.pressed:
		for b in _buttons:
			if t.position.distance_to(b.pos) <= b.r * 1.25:
				_touch_to_button[t.index] = b
				_press(b)
				get_viewport().set_input_as_handled()
				return
		if exclusion_check.is_valid() and exclusion_check.call(t.position):
			return
		if _joy_index < 0 and t.position.x < _safe.position.x + _safe.size.x * 0.45 \
				and t.position.y > _safe.position.y + 90:
			_joy_index = t.index
			_joy_center = t.position
			_joy_vec = Vector2.ZERO
			get_viewport().set_input_as_handled()
			_canvas.queue_redraw()
	else:
		if _touch_to_button.has(t.index):
			_release(_touch_to_button[t.index])
			_touch_to_button.erase(t.index)
			get_viewport().set_input_as_handled()
		elif t.index == _joy_index:
			_end_joystick()
			get_viewport().set_input_as_handled()


func _on_drag(d: InputEventScreenDrag) -> void:
	if d.index != _joy_index:
		return
	var v := (d.position - _joy_center) / JOY_RADIUS
	if v.length() > 1.0:
		# let the base trail the thumb a little for comfort
		_joy_center += (d.position - _joy_center).normalized() * (v.length() - 1.0) * JOY_RADIUS * 0.5
		v = v.normalized()
	_joy_vec = v
	var dz := Settings.joystick_deadzone
	var m := v.length()
	var s := 0.0 if m < dz else clampf((m - dz) / (1.0 - dz), 0.0, 1.0)
	var dir := v.normalized() * s if m > 0.0 else Vector2.ZERO
	_set_axis(&"move_left", &"move_right", dir.x)
	_set_axis(&"move_up", &"move_down", dir.y)
	get_viewport().set_input_as_handled()
	_canvas.queue_redraw()


func _set_axis(neg: StringName, pos: StringName, v: float) -> void:
	if v < 0.0:
		Input.action_press(neg, -v)
		Input.action_release(pos)
	elif v > 0.0:
		Input.action_press(pos, v)
		Input.action_release(neg)
	else:
		Input.action_release(neg)
		Input.action_release(pos)


func _end_joystick() -> void:
	_joy_index = -1
	_joy_vec = Vector2.ZERO
	_joy_center = _joy_rest
	for a in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(a)
	_canvas.queue_redraw()


func _press(b: Dictionary) -> void:
	b.down = true
	# parse_input_event so _unhandled_input listeners (player, menus) see a real press
	var e := InputEventAction.new()
	e.action = b.action
	e.pressed = true
	Input.parse_input_event(e)
	_canvas.queue_redraw()


func _release(b: Dictionary) -> void:
	b.down = false
	var e := InputEventAction.new()
	e.action = b.action
	e.pressed = false
	Input.parse_input_event(e)
	_canvas.queue_redraw()


func release_all() -> void:
	for b in _buttons:
		if b.get("down", false):
			_release(b)
	_touch_to_button.clear()
	if _joy_index >= 0 or _joy_vec != Vector2.ZERO:
		_end_joystick()


func _draw_controls() -> void:
	var base: Texture2D = _tex.joystick_base
	var knob: Texture2D = _tex.joystick_knob
	var active := _joy_index >= 0
	var a := 0.85 if active else 0.4
	var bs := Vector2(JOY_RADIUS * 2.1, JOY_RADIUS * 2.1)
	_canvas.draw_texture_rect(base, Rect2(_joy_center - bs * 0.5, bs), false, Color(1, 1, 1, a))
	var ks := Vector2(66, 66)
	var kp := _joy_center + _joy_vec * JOY_RADIUS
	_canvas.draw_texture_rect(knob, Rect2(kp - ks * 0.5, ks), false, Color(1, 1, 1, a + 0.1))
	for b in _buttons:
		var r: float = b.r
		var down: bool = b.down
		var c := Color(1, 0.92, 0.75, 0.95) if down else Color(1, 1, 1, 0.7)
		var s := Vector2(r, r) * (2.0 if not down else 1.9)
		_canvas.draw_texture_rect(_tex.touch_button, Rect2(b.pos - s * 0.5, s), false, c)
		var g: Texture2D = _tex[b.glyph]
		var gs := Vector2(r, r) * 0.95
		_canvas.draw_texture_rect(g, Rect2(b.pos - gs * 0.5, gs), false, Color(1, 1, 1, 0.9 if not down else 1.0))
