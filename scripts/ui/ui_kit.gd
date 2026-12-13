class_name UIKit
extends RefCounted
## Shared look for code-built UI. Colours and spacing live here and in the project
## Theme (assets/ui/theme/main_theme.tres) so every panel stays consistent.

const BG := Color(0.09, 0.075, 0.07, 0.9)
const BG_SOLID := Color(0.11, 0.09, 0.085, 0.97)
const BORDER := Color(0.48, 0.37, 0.27, 1.0)
const GOLD := Color(0.86, 0.7, 0.45)
const TEXT := Color(0.94, 0.89, 0.8)
const TEXT_DIM := Color(0.68, 0.62, 0.55)
const GOOD := Color(0.62, 0.86, 0.5)
const BAD := Color(0.92, 0.45, 0.4)
const HEALTH := Color(0.85, 0.32, 0.3)
const STAMINA := Color(0.5, 0.8, 0.45)


static func panel_style(solid := false, radius := 6, border := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG_SOLID if solid else BG
	s.border_color = BORDER
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(12)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	return s


static func panel(solid := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(solid))
	return p


static func label(text: String, size := 16, color := TEXT, outline := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_constant_override("outline_size", 4)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 0.9))
	return l


static func button(text: String, min_w := 180.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 44)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void: Sound.play(&"ui_click"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.create_tween().tween_property(b, "modulate", Color(1.08, 1.05, 1.0), 0.08))
	b.mouse_exited.connect(func() -> void: b.create_tween().tween_property(b, "modulate", Color.WHITE, 0.12))
	return b


## Slide/fade a panel in (use with show_animated/hide_animated for consistency).
static func show_animated(c: Control, offset := Vector2(0, 18)) -> void:
	c.visible = true
	c.modulate.a = 0.0
	var base := c.position
	c.position = base + offset
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.18)
	tw.tween_property(c, "position", base, 0.22)


static func hide_animated(c: Control) -> void:
	var tw := c.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func() -> void:
		c.visible = false
		c.modulate.a = 1.0)
