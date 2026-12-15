class_name BuildPanel
extends Control
## Construction UI. Pure presentation: every action is forwarded to BuildMode,
## which forwards to ConstructionManager (the only code that changes the world).
## Docked at the top centre so it never covers the touch joystick (left) or the
## action buttons (right); all targets are at least 52 px tall for thumbs.

const CATEGORIES := [
	[BuildableDefinition.Category.STRUCTURE, "Structure"],
	[BuildableDefinition.Category.FURNITURE, "Furniture"],
	[BuildableDefinition.Category.STATION, "Stations"],
	[BuildableDefinition.Category.STORAGE, "Storage"],
	[BuildableDefinition.Category.DECOR, "Decor"],
]

var build_mode: BuildMode
var player: Player
var _panel: PanelContainer
var _tabs: HBoxContainer
var _modes: HBoxContainer
var _list: HBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _cost: Label
var _place_btn: Button
var _category := BuildableDefinition.Category.STRUCTURE
var _dirty := true
var _refresh_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UIKit.panel()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	v.add_child(top)
	_modes = HBoxContainer.new()
	_modes.add_theme_constant_override("separation", 4)
	top.add_child(_modes)
	for m in [[BuildMode.Mode.PLACE, "Build"], [BuildMode.Mode.MOVE, "Move"],
			[BuildMode.Mode.DEMOLISH, "Remove"], [BuildMode.Mode.REPAIR, "Repair"]]:
		var b := _small_button(m[1], 92)
		var mode_id: int = m[0]
		b.pressed.connect(func() -> void:
			Sound.play(&"ui_click")
			if mode_id == BuildMode.Mode.PLACE:
				build_mode.select(build_mode.def)
			else:
				build_mode.set_mode(mode_id))
		b.set_meta(&"mode", mode_id)
		_modes.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var close_btn := _small_button("✕", 52)
	close_btn.pressed.connect(func() -> void: build_mode.close())
	top.add_child(close_btn)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	v.add_child(_tabs)
	for c in CATEGORIES:
		var b := _small_button(c[1], 104)
		var cat: int = c[0]
		b.pressed.connect(func() -> void:
			Sound.play(&"ui_click")
			_category = cat
			_dirty = true)
		b.set_meta(&"cat", cat)
		_tabs.add_child(b)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(600, 64)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_scroll)
	_list = HBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(info)
	_cost = UIKit.label("", 14, UIKit.TEXT, true)
	info.add_child(_cost)
	_status = UIKit.label("", 13, UIKit.TEXT_DIM, true)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(330, 0)
	info.add_child(_status)
	var rot := _small_button("⟳ Rotate", 110)
	rot.pressed.connect(func() -> void: build_mode.rotate_step())
	bottom.add_child(rot)
	_place_btn = _small_button("Place", 120)
	_place_btn.pressed.connect(func() -> void: build_mode.confirm())
	bottom.add_child(_place_btn)
	visible = false
	get_viewport().size_changed.connect(_layout)


func _small_button(text: String, w: float) -> Button:
	var b := UIKit.button(text, w)
	b.custom_minimum_size = Vector2(w, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	return b


func bind(p_mode: BuildMode, p_player: Player) -> void:
	build_mode = p_mode
	player = p_player
	p_mode.opened.connect(_on_opened)
	p_mode.closed.connect(func() -> void: visible = false)
	p_mode.state_changed.connect(_refresh)
	p_player.inventory.changed.connect(func() -> void: _dirty = true)


## Screen rect blocked for touch-controls (so a tap on the panel is not a joystick).
func blocks_point(p: Vector2) -> bool:
	return visible and _panel.get_global_rect().has_point(p)


func _on_opened() -> void:
	if build_mode.def:
		_category = build_mode.def.category
	_dirty = true
	visible = true
	_refresh()
	_layout()
	UIKit.show_animated(_panel, Vector2(0, -18))


func _layout() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	var vs := get_viewport_rect().size
	_panel.position = Vector2((vs.x - _panel.size.x) * 0.5, 8)


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_t -= delta
	if _dirty and _refresh_t <= 0.0:
		_refresh_t = 0.3
		_dirty = false
		_rebuild()
		_refresh()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	var inv := player.inventory
	for d: BuildableDefinition in Registry.buildables_sorted():
		if d.category != _category:
			continue
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(118, 60)
		b.icon = d.icon
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 30)
		b.add_theme_font_size_override("font_size", 12)
		b.clip_text = true
		b.text = d.display_name
		b.tooltip_text = "%s\n%s\n%s" % [d.display_name, d.description, d.cost_text()]
		var affordable := build_mode.construction.free_build or build_mode.construction.can_afford(d, inv)
		var locked := player.progression.level < d.required_level and not build_mode.construction.free_build
		b.modulate = Color.WHITE if affordable and not locked else Color(0.62, 0.58, 0.55)
		if locked:
			b.text = "%s (Lv %d)" % [d.display_name, d.required_level]
		elif build_mode.construction.blueprint_check.is_valid() and not build_mode.construction.free_build \
				and str(build_mode.construction.blueprint_check.call(d.id)) != "":
			b.modulate = Color(0.62, 0.58, 0.55)
			b.text = "%s (Blueprint)" % d.display_name
		b.toggle_mode = true
		b.button_pressed = build_mode.def == d and build_mode.mode == BuildMode.Mode.PLACE
		b.pressed.connect(func() -> void:
			Sound.play(&"ui_click")
			build_mode.select(d)
			_dirty = true)
		_list.add_child(b)
	for t in _tabs.get_children():
		(t as Button).add_theme_color_override("font_color", UIKit.GOLD if t.get_meta(&"cat") == _category else UIKit.TEXT)
	_layout()


func _refresh() -> void:
	if not visible or build_mode == null:
		return
	for m in _modes.get_children():
		(m as Button).add_theme_color_override("font_color",
			UIKit.GOLD if m.get_meta(&"mode") == build_mode.mode else UIKit.TEXT)
	var inv := player.inventory
	match build_mode.mode:
		BuildMode.Mode.PLACE:
			var d := build_mode.def
			if d == null:
				_cost.text = "Choose a piece"
				_status.text = ""
				_place_btn.disabled = true
				return
			_cost.text = "%s — %s" % [d.display_name, _have_text(d, inv)]
			var val: Dictionary = build_mode.validation
			var ok: bool = val.get("ok", false) and (build_mode.construction.free_build or build_mode.construction.can_afford(d, inv))
			_status.text = "Ready to place  ·  [R] rotate" if ok else String(val.get("reason", "Aim at a spot"))
			_status.add_theme_color_override("font_color", UIKit.GOOD if ok else UIKit.BAD)
			_place_btn.text = "Place"
			_place_btn.disabled = not ok
		BuildMode.Mode.MOVE:
			_cost.text = "Move: pick a piece, then a new spot" if build_mode.move_id == "" else "Moving — choose a new spot"
			_status.text = build_mode.target_description() if build_mode.move_id == "" else String(build_mode.validation.get("reason", ""))
			_status.add_theme_color_override("font_color", UIKit.TEXT_DIM)
			_place_btn.text = "Pick up" if build_mode.move_id == "" else "Put down"
			_place_btn.disabled = build_mode.move_id == "" and build_mode.target_id == ""
		BuildMode.Mode.DEMOLISH:
			_cost.text = "Remove: aim at a piece (partial refund)"
			_status.text = build_mode.target_description()
			_status.add_theme_color_override("font_color", UIKit.TEXT_DIM)
			_place_btn.text = "Remove"
			_place_btn.disabled = build_mode.target_id == ""
		BuildMode.Mode.REPAIR:
			_cost.text = "Repair: aim at a damaged piece"
			_status.text = build_mode.target_description()
			_status.add_theme_color_override("font_color", UIKit.TEXT_DIM)
			_place_btn.text = "Repair"
			_place_btn.disabled = build_mode.target_id == ""


func _have_text(d: BuildableDefinition, inv: Inventory) -> String:
	if d.materials.is_empty():
		return "free"
	var parts: PackedStringArray = []
	for ing: RecipeIngredient in d.materials:
		parts.append("%s %d/%d" % [ing.label(), ing.count_in(inv), ing.quantity])
	return ", ".join(parts)
