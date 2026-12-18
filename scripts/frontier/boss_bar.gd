class_name BossBar
extends CanvasLayer
## A name and health bar across the top of the screen while a boss fights.
## Follows the enemy's stats and removes itself when the boss dies or leaves.

var boss: Enemy
var _fill: ColorRect
var _back: ColorRect
var _ghost: ColorRect
var _label: Label
var _shown := 0.0


func track(e: Enemy) -> void:
	boss = e
	layer = 5
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_TOP_WIDE)
	root.offset_top = 46
	root.offset_bottom = 96
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_label = Label.new()
	_label.text = e.def.display_name
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.12))
	_label.add_theme_constant_override("outline_size", 8)
	root.add_child(_label)
	_back = ColorRect.new()
	_back.color = Color(0.1, 0.07, 0.14, 0.85)
	root.add_child(_back)
	_ghost = ColorRect.new()
	_ghost.color = Color(1.0, 0.92, 0.7)
	root.add_child(_ghost)
	_fill = ColorRect.new()
	_fill.color = Color(0.74, 0.5, 1.0)
	root.add_child(_fill)
	_shown = 1.0
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var w := minf(get_viewport().get_visible_rect().size.x * 0.5, 560.0)
	var x := (get_viewport().get_visible_rect().size.x - w) * 0.5
	for r in [_back, _ghost, _fill]:
		(r as ColorRect).position = Vector2(x, 32)
		(r as ColorRect).size = Vector2(w, 12)
	_back.position -= Vector2(3, 3)
	_back.size += Vector2(6, 6)


func _process(delta: float) -> void:
	if boss == null or not is_instance_valid(boss) or boss.is_dead():
		queue_free()
		return
	var f := clampf(boss.stats.health / maxf(boss.stats.max_health, 1.0), 0.0, 1.0)
	var w := _back.size.x - 6.0
	_fill.size.x = w * f
	# The pale trail catches up a moment after each hit.
	_shown = move_toward(_shown, f, delta * 0.6)
	_ghost.size.x = w * maxf(_shown, f)
