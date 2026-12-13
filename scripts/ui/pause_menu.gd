class_name PauseMenu
extends Control
## Pause overlay. The world keeps rendering (paused) underneath.

signal resume_pressed
signal settings_pressed
signal save_pressed
signal menu_pressed

var _panel: PanelContainer
var _first: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.05, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = UIKit.panel(true)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	var t := UIKit.label("Paused", 28, UIKit.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_first = UIKit.button("Resume", 240)
	_first.pressed.connect(func() -> void: resume_pressed.emit())
	v.add_child(_first)
	var s := UIKit.button("Save Game", 240)
	s.pressed.connect(func() -> void: save_pressed.emit())
	v.add_child(s)
	var st := UIKit.button("Settings", 240)
	st.pressed.connect(func() -> void: settings_pressed.emit())
	v.add_child(st)
	var m := UIKit.button("Save & Main Menu", 240)
	m.pressed.connect(func() -> void: menu_pressed.emit())
	v.add_child(m)
	get_viewport().size_changed.connect(_center)


func _center() -> void:
	var vs := get_viewport().get_visible_rect().size
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = ((vs - _panel.size) * 0.5).floor()


func open() -> void:
	_center()
	Sound.play(&"ui_open")
	UIKit.show_animated(self, Vector2.ZERO)
	_first.grab_focus()


func close() -> void:
	Sound.play(&"ui_close")
	UIKit.hide_animated(self)
