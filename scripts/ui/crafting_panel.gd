class_name CraftingPanel
extends Control
## Crafting interface. Recipes come from Registry (data-driven); the actual
## transaction is performed by CraftingService (atomic, no ingredient loss).

signal closed
signal crafted(recipe: CraftingRecipe)

var player: Player
var station: StringName = &""
var _list: VBoxContainer
var _recipes: Array[CraftingRecipe] = []
var _sel := 0
var _out_icon: TextureRect
var _out_name: Label
var _out_desc: Label
var _ing_box: VBoxContainer
var _craft_btn: Button
var _status: Label
var _progress: ProgressBar
var _title: Label
var _panel: PanelContainer
var _busy := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = UIKit.panel(true)
	add_child(_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_panel.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	h.add_child(left)
	_title = UIKit.label("Crafting", 22, UIKit.GOLD)
	left.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(290, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	right.add_theme_constant_override("separation", 10)
	h.add_child(right)
	var close_btn := UIKit.button("✕", 44)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_btn.pressed.connect(close)
	right.add_child(close_btn)
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 12)
	right.add_child(orow)
	_out_icon = TextureRect.new()
	_out_icon.custom_minimum_size = Vector2(80, 80)
	_out_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_out_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	orow.add_child(_out_icon)
	var ov := VBoxContainer.new()
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orow.add_child(ov)
	_out_name = UIKit.label("", 19)
	ov.add_child(_out_name)
	_out_desc = UIKit.label("", 13, UIKit.TEXT_DIM)
	_out_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_out_desc.custom_minimum_size = Vector2(200, 0)
	ov.add_child(_out_desc)
	right.add_child(UIKit.label("Requires", 13, UIKit.TEXT_DIM))
	_ing_box = VBoxContainer.new()
	_ing_box.add_theme_constant_override("separation", 4)
	right.add_child(_ing_box)
	_status = UIKit.label("", 14, UIKit.TEXT_DIM)
	right.add_child(_status)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 8)
	_progress.modulate.a = 0.0
	right.add_child(_progress)
	_craft_btn = UIKit.button("Craft", 300)
	_craft_btn.custom_minimum_size = Vector2(300, 52)
	_craft_btn.pressed.connect(_craft)
	right.add_child(_craft_btn)
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p: Player) -> void:
	player = p
	p.inventory.changed.connect(func() -> void:
		if visible:
			_refresh())


func open(p_station: StringName = &"") -> void:
	station = p_station
	_title.text = station_title(station) if station != &"" else "Crafting"
	# timed recipes (smelting, cooking, sawing) belong to ProductionStations
	_recipes = []
	for r in Registry.recipes:
		if not r.is_processing():
			_recipes.append(r)
	_sel = clampi(_sel, 0, maxi(_recipes.size() - 1, 0))
	_rebuild_list()
	_refresh()
	_center()
	visible = true
	UIKit.show_animated(_panel)
	Sound.play(&"ui_open")


func close() -> void:
	if not visible or _busy:
		return
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


func _center() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = (get_viewport_rect().size - _panel.size) * 0.5 + Vector2(0, -30)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("crafting") or event.is_action_pressed("inventory")):
		close()
		get_viewport().set_input_as_handled()


func _rebuild_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	for i in _recipes.size():
		var r := _recipes[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(270, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = r.output_item.icon
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 34)
		b.text = "  " + r.display_name
		b.pressed.connect(func() -> void:
			_sel = i
			Sound.play(&"ui_click")
			_refresh())
		_list.add_child(b)


func _refresh() -> void:
	if _recipes.is_empty() or player == null:
		return
	var inv := player.inventory
	for i in _list.get_child_count():
		var b := _list.get_child(i) as Button
		var r := _recipes[i]
		var res := CraftingService.check(r, inv, station)
		b.modulate = Color.WHITE if res == CraftingService.Result.OK else Color(0.72, 0.68, 0.64)
		b.add_theme_color_override("font_color", UIKit.GOLD if i == _sel else UIKit.TEXT)
		b.button_pressed = i == _sel
	var rec := _recipes[_sel]
	_out_icon.texture = rec.output_item.icon
	_out_name.text = "%s  ×%d" % [rec.output_item.display_name, rec.output_quantity]
	_out_name.add_theme_color_override("font_color", rec.output_item.rarity_color())
	_out_desc.text = rec.output_item.description
	for c in _ing_box.get_children():
		c.queue_free()
	for ing in rec.ingredients:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = ing.item.icon if ing.item else null
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(32, 32)
		row.add_child(ic)
		var have := ing.count_in(inv)
		var name_l := UIKit.label(ing.label(), 15)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		row.add_child(UIKit.label("%d / %d" % [have, ing.quantity], 15, UIKit.GOOD if have >= ing.quantity else UIKit.BAD))
		_ing_box.add_child(row)
	if rec.required_station != &"":
		var st_ok := rec.can_use_station(station)
		_ing_box.add_child(UIKit.label("Station: %s" % station_title(rec.required_station), 14, UIKit.GOOD if st_ok else UIKit.BAD))
	var res2 := CraftingService.check(rec, inv, station)
	_craft_btn.disabled = res2 != CraftingService.Result.OK or _busy
	_status.text = "Ready to craft" if res2 == CraftingService.Result.OK else CraftingService.result_message(res2)
	_status.add_theme_color_override("font_color", UIKit.GOOD if res2 == CraftingService.Result.OK else UIKit.TEXT_DIM)


static func station_title(id: StringName) -> String:
	return {&"workbench": "Workbench", &"anvil": "Anvil", &"furnace": "Furnace", &"campfire": "Cooking Fire",
		&"cooking_pot": "Cooking Pot", &"stove": "Kitchen Stove", &"sawmill": "Sawmill"}.get(id, String(id).capitalize())


func _craft() -> void:
	if _busy or player == null:
		return
	var rec := _recipes[_sel]
	if CraftingService.check(rec, player.inventory, station) != CraftingService.Result.OK:
		Sound.play(&"ui_error")
		return
	_busy = true
	_craft_btn.disabled = true
	_progress.modulate.a = 1.0
	_progress.value = 0.0
	var tw := create_tween()
	tw.tween_property(_progress, "value", 100.0, maxf(rec.crafting_duration, 0.05))
	await tw.finished
	# re-validate at completion: the transaction itself is atomic
	var res := CraftingService.craft(rec, player.inventory, station)
	_busy = false
	_progress.modulate.a = 0.0
	if res == CraftingService.Result.OK:
		Sound.play(&"craft")
		player.notify_text("Crafted %s ×%d" % [rec.output_item.display_name, rec.output_quantity], false, rec.output_item.icon)
		_out_icon.pivot_offset = _out_icon.size * 0.5
		_out_icon.scale = Vector2(1.25, 1.25)
		create_tween().tween_property(_out_icon, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		crafted.emit(rec)
	else:
		Sound.play(&"ui_error")
		player.notify_text(CraftingService.result_message(res), true)
	_refresh()
