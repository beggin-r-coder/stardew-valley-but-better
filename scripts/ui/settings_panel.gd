class_name SettingsPanel
extends Control
## Graphics / Audio / Controls settings. Every widget writes straight into the
## Settings autoload (which persists to user://settings.cfg and broadcasts `changed`).

signal closed

var _panel: PanelContainer
var _tabs: TabContainer
var _refreshing := false
var _widgets := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = UIKit.panel(true)
	_panel.custom_minimum_size = Vector2(620, 470)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	v.add_child(UIKit.label("Settings", 26, UIKit.GOLD))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	_build_graphics()
	_build_audio()
	_build_controls()
	var back := UIKit.button("Back", 160)
	back.pressed.connect(close)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(back)
	get_viewport().size_changed.connect(_center)
	Settings.changed.connect(_sync)


func _page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	return v


func _row(parent: Control, text: String, widget: Control) -> void:
	var h := HBoxContainer.new()
	var l := UIKit.label(text, 17)
	l.custom_minimum_size.x = 230
	h.add_child(l)
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(widget)
	parent.add_child(h)


func _option(key: String, items: Array, setter: Callable) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	o.item_selected.connect(func(i: int) -> void:
		if not _refreshing:
			Sound.play(&"ui_click")
			setter.call(i))
	_widgets[key] = o
	return o


func _slider(key: String, lo: float, hi: float, step: float, setter: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(220, 28)
	s.value_changed.connect(func(x: float) -> void:
		if not _refreshing:
			setter.call(x))
	_widgets[key] = s
	return s


func _check(key: String, setter: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.toggled.connect(func(on: bool) -> void:
		if not _refreshing:
			Sound.play(&"ui_click")
			setter.call(on))
	_widgets[key] = c
	return c


func _build_graphics() -> void:
	var p := _page("Graphics")
	_row(p, "Quality preset", _option("quality", Settings.QUALITY_NAMES, func(i: int) -> void: Settings.set_quality(i)))
	_row(p, "Render scale", _slider("render_scale", 0.5, 1.0, 0.05, func(x: float) -> void: Settings.set_value("render_scale", x)))
	_row(p, "Shadows", _option("shadow_quality", ["Off", "Low", "High", "Ultra"],
		func(i: int) -> void: Settings.set_value("shadow_quality", i)))
	_row(p, "Vegetation density", _slider("vegetation_density", 0.2, 1.0, 0.05,
		func(x: float) -> void: Settings.set_value("vegetation_density", x)))
	_row(p, "Particles", _slider("particle_quality", 0.0, 1.0, 0.05,
		func(x: float) -> void: Settings.set_value("particle_quality", x)))
	_row(p, "Lighting effects (glow, fog)", _check("lighting_effects",
		func(on: bool) -> void: Settings.set_value("lighting_effects", on)))
	_row(p, "Depth of field", _check("depth_of_field",
		func(on: bool) -> void: Settings.set_value("depth_of_field", on)))
	_row(p, "Depth of field strength", _slider("dof_strength", 0.2, 1.5, 0.05,
		func(x: float) -> void: Settings.set_value("dof_strength", x)))
	_row(p, "Day / night cycle", _check("dynamic_lighting",
		func(on: bool) -> void: Settings.set_value("dynamic_lighting", on)))
	_row(p, "Frame rate limit", _option("fps_limit", ["30", "60", "Unlimited"],
		func(i: int) -> void: Settings.set_value("fps_limit", [30, 60, 0][i])))
	_row(p, "Performance overlay", _check("show_perf_overlay",
		func(on: bool) -> void: Settings.set_value("show_perf_overlay", on)))


func _build_audio() -> void:
	var p := _page("Audio")
	for bus in ["Master", "Music", "Ambience", "SFX", "UI"]:
		var b: String = bus
		_row(p, b, _slider("vol_" + b, 0.0, 1.0, 0.05, func(x: float) -> void:
			var vols: Dictionary = Settings.volumes.duplicate()
			vols[b] = x
			Settings.set_value("volumes", vols)))


func _build_controls() -> void:
	var p := _page("Controls")
	_row(p, "Touch controls on desktop", _check("force_touch_controls",
		func(on: bool) -> void: Settings.set_value("force_touch_controls", on)))
	_row(p, "Joystick dead zone", _slider("joystick_deadzone", 0.05, 0.4, 0.01,
		func(x: float) -> void: Settings.set_value("joystick_deadzone", x)))
	_row(p, "Camera shake on hits", _check("camera_shake",
		func(on: bool) -> void: Settings.set_value("camera_shake", on)))
	_row(p, "Damage numbers", _check("damage_numbers",
		func(on: bool) -> void: Settings.set_value("damage_numbers", on)))
	_row(p, "Southreach minimap", _check("show_minimap",
		func(on: bool) -> void: Settings.set_value("show_minimap", on)))
	_row(p, "Hunger and fatigue", _option("survival_mode", ["Off","Relaxed","Adventure","Survival"],
		func(i: int) -> void: Settings.set_value("survival_mode", i)))
	_row(p, "Wildlife", _slider("ambient_life", 0.0, 1.0, 0.05,
		func(x: float) -> void: Settings.set_value("ambient_life", x)))
	_row(p, "Death penalty", _option("death_penalty", ["None", "Light (10 %)", "Harsh (25 %)"],
		func(i: int) -> void: Settings.set_value("death_penalty", i)))
	var help := UIKit.label("Keyboard: WASD / arrows move, Shift sprint, E interact, Q use item,\n"
		+ "J / left click attack (hold = heavy), Space / K dodge, Tab inventory, I equipment, C crafting,\n"
		+ "1-6 hotbar, mouse wheel zoom, Esc pause.\n"
		+ "Controller: left stick move, A interact, X attack (hold = heavy), B dodge, RT sprint, Y inventory, Start pause.", 14, UIKit.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(help)


func _sync() -> void:
	_refreshing = true
	_widgets.quality.selected = Settings.quality
	_widgets.render_scale.value = Settings.render_scale
	_widgets.shadow_quality.selected = Settings.shadow_quality
	_widgets.vegetation_density.value = Settings.vegetation_density
	_widgets.particle_quality.value = Settings.particle_quality
	_widgets.lighting_effects.button_pressed = Settings.lighting_effects
	_widgets.dynamic_lighting.button_pressed = Settings.dynamic_lighting
	_widgets.depth_of_field.button_pressed = Settings.depth_of_field
	_widgets.dof_strength.value = Settings.dof_strength
	_widgets.fps_limit.selected = {30: 0, 60: 1}.get(Settings.fps_limit, 2)
	_widgets.show_perf_overlay.button_pressed = Settings.show_perf_overlay
	for bus in ["Master", "Music", "Ambience", "SFX", "UI"]:
		_widgets["vol_" + bus].value = Settings.volumes.get(bus, 1.0)
	_widgets.force_touch_controls.button_pressed = Settings.force_touch_controls
	_widgets.joystick_deadzone.value = Settings.joystick_deadzone
	_widgets.camera_shake.button_pressed = Settings.camera_shake
	_widgets.damage_numbers.button_pressed = Settings.damage_numbers
	_widgets.show_minimap.button_pressed = Settings.show_minimap
	_widgets.survival_mode.selected = Settings.survival_mode
	_widgets.ambient_life.value = Settings.ambient_life
	_widgets.death_penalty.selected = Settings.death_penalty
	_refreshing = false


func open() -> void:
	_sync()
	_center()
	Sound.play(&"ui_open")
	UIKit.show_animated(self, Vector2.ZERO)
	_tabs.get_tab_bar().grab_focus()


func close() -> void:
	Sound.play(&"ui_close")
	UIKit.hide_animated(self)
	closed.emit()


func _center() -> void:
	var vs := get_viewport().get_visible_rect().size
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = ((vs - _panel.size) * 0.5).floor()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
