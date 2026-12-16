class_name MainMenu
extends Control
## Title menu drawn over the live world (the camera pans slowly between
## MenuCam markers while this is visible - see game.gd).

signal continue_pressed
signal new_game_pressed
signal settings_pressed
signal quit_pressed

var world_name := LineEdit.new()
var hunger := OptionButton.new()
var difficulty := OptionButton.new()
var seed_entry := LineEdit.new()
var extent := OptionButton.new()
var _continue: Button
var _box: VBoxContainer
var _col: Control
var _shade: TextureRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# soft vignette on the left so text reads over any time of day
	var grad := Gradient.new()
	grad.set_color(0, Color(0.05, 0.04, 0.04, 0.82))
	grad.set_color(1, Color(0.05, 0.04, 0.04, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_shade = shade
	_col = Control.new()
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_col)
	_col.set_anchor_and_offset(SIDE_RIGHT, 0.0, 520.0)
	_col.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0.0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.position = Vector2(84, 0)
	_col.add_child(_box)
	var studio := UIKit.label("DASHPANDA GAMES", 15, UIKit.TEXT_DIM, true)
	_box.add_child(studio)
	var title := UIKit.label("Verdant Wilds", 58, UIKit.GOLD, true)
	title.add_theme_constant_override("outline_size", 8)
	_box.add_child(title)
	var sub := UIKit.label("Southreach  ·  Beyond the Whispering Woods", 17, UIKit.TEXT, true)
	_box.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	_box.add_child(gap)
	_continue = UIKit.button("Continue", 260)
	_continue.pressed.connect(func() -> void: continue_pressed.emit())
	_box.add_child(_continue)
	var ng := UIKit.button("New Journey", 260)
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "Replace the current journey? Continue to keep playing your existing save."
	confirm.ok_button_text = "Replace journey"
	add_child(confirm)
	confirm.confirmed.connect(func() -> void: new_game_pressed.emit())
	ng.pressed.connect(func() -> void:
		if _continue.visible: confirm.popup_centered()
		else: new_game_pressed.emit())
	_box.add_child(ng)
	var config := HBoxContainer.new()
	world_name.placeholder_text = "World name"
	world_name.custom_minimum_size.x = 170
	world_name.max_length = 28
	config.add_child(world_name)
	for level in ["Relaxed","Standard","Veteran"]: difficulty.add_item(level)
	difficulty.select(1)
	config.add_child(difficulty)
	_box.add_child(config)
	var row := HBoxContainer.new()
	seed_entry.placeholder_text = "Random seed"
	seed_entry.max_length = 24
	seed_entry.custom_minimum_size.x = 170
	row.add_child(seed_entry)
	for size in [512,1024,2048]:
		extent.add_item("%d m"%size,size)
	row.add_child(extent)
	for mode in Survival.MODES: hunger.add_item("Food • "+str(mode.name))
	row.add_child(hunger)
	_box.add_child(row)
	var st := UIKit.button("Settings", 260)
	st.pressed.connect(func() -> void: settings_pressed.emit())
	_box.add_child(st)
	if Settings.can_quit():
		var q := UIKit.button("Quit", 260)
		q.pressed.connect(func() -> void: quit_pressed.emit())
		_box.add_child(q)
	var ver := UIKit.label("v%s" % ProjectSettings.get_setting("application/config/version", "0.1.0"), 13,
		UIKit.TEXT_DIM, true)
	_col.add_child(ver)
	ver.set_anchor_and_offset(SIDE_TOP, 1.0, -40.0)
	ver.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -16.0)
	ver.set_anchor_and_offset(SIDE_LEFT, 0.0, 84.0)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	_shade.position = Vector2.ZERO
	_shade.size = Vector2(640, vs.y)
	_box.reset_size()
	_box.position.y = floor((vs.y - _box.get_combined_minimum_size().y) * 0.5)


func open(has_save: bool) -> void:
	hunger.select(clampi(Settings.survival_mode,0,3))
	_continue.visible = has_save
	_layout()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.6)
	(_continue if has_save else _box.get_child(5) as Button).grab_focus()


func close() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void: visible = false)
