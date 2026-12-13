extends SceneTree
## Generates assets/ui/theme/main_theme.tres (project-wide GUI theme).
## Run: godot --headless --path . --script res://tools/build/build_theme.gd
## Edit the colours here (or open the .tres in the editor's Theme editor).

const BG := Color(0.09, 0.075, 0.07, 0.92)
const BG_BTN := Color(0.19, 0.15, 0.13, 0.95)
const BG_BTN_HOVER := Color(0.27, 0.21, 0.17, 0.97)
const BG_BTN_PRESSED := Color(0.14, 0.11, 0.1, 0.97)
const BORDER := Color(0.48, 0.37, 0.27)
const GOLD := Color(0.86, 0.7, 0.45)
const TEXT := Color(0.94, 0.89, 0.8)
const TEXT_DIM := Color(0.68, 0.62, 0.55)


func box(bg: Color, border: Color, bw := 2, radius := 6, margin := 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin + 4
	s.content_margin_right = margin + 4
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s


func _init() -> void:
	var t := Theme.new()
	t.default_font_size = 17
	# Buttons
	t.set_stylebox("normal", "Button", box(BG_BTN, BORDER))
	t.set_stylebox("hover", "Button", box(BG_BTN_HOVER, GOLD))
	t.set_stylebox("pressed", "Button", box(BG_BTN_PRESSED, GOLD))
	t.set_stylebox("disabled", "Button", box(Color(0.12, 0.1, 0.09, 0.8), Color(0.3, 0.25, 0.2)))
	var focus := box(Color(0, 0, 0, 0), Color(1.0, 0.85, 0.55), 2, 7)
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.85))
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_focus_color", "Button", Color(1, 0.95, 0.85))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.45, 0.4))
	t.set_constant("outline_size", "Button", 0)
	# Option button / popup
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(k, "OptionButton", t.get_stylebox(k, "Button"))
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.12, 0.1, 0.09, 0.98), BORDER, 2, 4, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_stylebox("hover", "PopupMenu", box(BG_BTN_HOVER, BG_BTN_HOVER, 0, 3, 4))
	# Panels
	var panel := box(BG, BORDER, 2, 8, 14)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0, 3)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0.05, 0.04, 0.04, 0.9))
	# Progress bars
	t.set_stylebox("background", "ProgressBar", box(Color(0.05, 0.04, 0.04, 0.85), Color(0.3, 0.24, 0.19), 1, 3, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, GOLD, 0, 3, 0))
	t.set_color("font_color", "ProgressBar", TEXT)
	# Sliders
	var slider := box(Color(0.05, 0.04, 0.04, 0.9), Color(0.3, 0.24, 0.19), 1, 3, 0)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	var area := box(Color(GOLD, 0.85), GOLD, 0, 3, 0)
	area.content_margin_top = 3
	area.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	# Check buttons: no button frame, just the switch
	for k in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		t.set_stylebox(k, "CheckButton", StyleBoxEmpty.new())
	var cfocus := box(Color(0, 0, 0, 0), Color(1.0, 0.85, 0.55, 0.6), 1, 5)
	cfocus.draw_center = false
	t.set_stylebox("focus", "CheckButton", cfocus)
	# Tabs
	t.set_stylebox("tab_selected", "TabContainer", box(BG_BTN_HOVER, GOLD, 2, 5, 8))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.12, 0.1, 0.09, 0.9), Color(0.3, 0.24, 0.19), 1, 5, 8))
	t.set_stylebox("tab_hovered", "TabContainer", box(BG_BTN, BORDER, 1, 5, 8))
	t.set_stylebox("panel", "TabContainer", box(Color(0, 0, 0, 0.18), Color(0.3, 0.24, 0.19), 1, 6, 10))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color(1, 0.95, 0.85))
	t.set_color("font_color", "CheckBox", TEXT)
	# Scroll
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var grab := box(Color(0.48, 0.37, 0.27, 0.8), Color(0, 0, 0, 0), 0, 3, 0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(GOLD, GOLD, 0, 3, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, GOLD, 0, 3, 0))
	t.set_stylebox("scroll", "VScrollBar", box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0, 3, 0))
	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.1, 0.08, 0.07, 0.96), BORDER, 1, 4, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	var err := ResourceSaver.save(t, "res://assets/ui/theme/main_theme.tres")
	print("build_theme: saved (err=%d)" % err)
	quit()
