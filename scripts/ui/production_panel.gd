class_name ProductionPanel
extends Control
## UI for a ProductionState (furnace, cooking fire, pot, stove, sawmill).
## Left: recipes this station can process. Right: queue with progress / cancel,
## fuel, output. Every action calls a ProductionState method (atomic); the panel
## never touches item counts itself. While open it flushes the WorldSimulation
## twice a second so the progress bar moves smoothly.

signal closed

var player: Player
var state: ProductionState
var _panel: PanelContainer
var _title: Label
var _recipes: Array[CraftingRecipe] = []
var _sel := 0
var _list: VBoxContainer
var _detail: Label
var _ings: VBoxContainer
var _start_btn: Button
var _queue_box: VBoxContainer
var _status: Label
var _fuel_row: HBoxContainer
var _fuel_label: Label
var _fuel_btn: Button
var _fuel_slots: Array[ItemSlot] = []
var _out_grid: GridContainer
var _out_slots: Array[ItemSlot] = []
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close())
	add_child(dim)
	_panel = UIKit.panel(true)
	add_child(_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_panel.add_child(h)
	# ---- left: recipes
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	h.add_child(left)
	_title = UIKit.label("Furnace", 22, UIKit.GOLD)
	left.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(270, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_detail = UIKit.label("", 13, UIKit.TEXT_DIM)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(270, 0)
	left.add_child(_detail)
	_ings = VBoxContainer.new()
	left.add_child(_ings)
	_start_btn = UIKit.button("Add to queue", 270)
	_start_btn.custom_minimum_size = Vector2(270, 52)
	_start_btn.pressed.connect(_enqueue)
	left.add_child(_start_btn)
	# ---- right: queue / fuel / output
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(330, 0)
	right.add_theme_constant_override("separation", 8)
	h.add_child(right)
	var top := HBoxContainer.new()
	_status = UIKit.label("", 15, UIKit.TEXT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_status)
	var close_btn := UIKit.button("✕", 44)
	close_btn.pressed.connect(close)
	top.add_child(close_btn)
	right.add_child(top)
	right.add_child(UIKit.label("Queue", 13, UIKit.TEXT_DIM))
	_queue_box = VBoxContainer.new()
	_queue_box.add_theme_constant_override("separation", 4)
	_queue_box.custom_minimum_size = Vector2(0, 120)
	right.add_child(_queue_box)
	_fuel_row = HBoxContainer.new()
	_fuel_row.add_theme_constant_override("separation", 6)
	right.add_child(_fuel_row)
	_fuel_label = UIKit.label("Fuel", 13, UIKit.TEXT_DIM)
	_fuel_label.custom_minimum_size = Vector2(90, 0)
	_fuel_row.add_child(_fuel_label)
	_fuel_btn = UIKit.button("Add fuel", 110)
	_fuel_btn.custom_minimum_size = Vector2(110, 52)
	_fuel_btn.pressed.connect(_add_fuel)
	right.add_child(UIKit.label("Output", 13, UIKit.TEXT_DIM))
	_out_grid = GridContainer.new()
	_out_grid.columns = 6
	_out_grid.add_theme_constant_override("h_separation", 6)
	right.add_child(_out_grid)
	var collect := UIKit.button("Collect all", 200)
	collect.custom_minimum_size = Vector2(200, 52)
	collect.pressed.connect(_collect)
	right.add_child(collect)
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p: Player) -> void:
	player = p
	p.inventory.changed.connect(func() -> void:
		if visible:
			_refresh())


func open(s: ProductionState) -> void:
	state = s
	_title.text = CraftingPanel.station_title(s.station_id)
	_recipes.assign(Registry.processing_recipes_for(s.station_id))
	_sel = clampi(_sel, 0, maxi(_recipes.size() - 1, 0))
	_rebuild_slots()
	_rebuild_list()
	_flush()
	_refresh()
	visible = true
	_center.call_deferred()
	UIKit.show_animated(_panel)
	Sound.play(&"ui_open")


func close() -> void:
	if not visible:
		return
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


func _center() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = (get_viewport_rect().size - _panel.size) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("inventory") or event.is_action_pressed("crafting")):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		_flush()
		_refresh()


func _flush() -> void:
	var sim := get_tree().get_first_node_in_group(&"world_simulation") as WorldSimulation
	if sim:
		sim.flush()


func _rebuild_slots() -> void:
	for s in _fuel_slots:
		s.queue_free()
	_fuel_slots.clear()
	for s in _out_slots:
		s.queue_free()
	_out_slots.clear()
	if _fuel_btn.get_parent():
		_fuel_row.remove_child(_fuel_btn)
	var fuel := ProductionState.uses_fuel(state.station_id)
	_fuel_row.visible = fuel
	if fuel:
		for i in state.fuel.capacity:
			var s := ItemSlot.new(state.fuel, i)
			s.clicked.connect(func(sl: ItemSlot) -> void: _take_back(state.fuel, sl.index))
			_fuel_row.add_child(s)
			_fuel_slots.append(s)
		_fuel_row.add_child(_fuel_btn)
	for i in state.output.capacity:
		var s := ItemSlot.new(state.output, i)
		s.clicked.connect(func(sl: ItemSlot) -> void: _take_back(state.output, sl.index))
		_out_grid.add_child(s)
		_out_slots.append(s)


func _rebuild_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	for i in _recipes.size():
		var r := _recipes[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(250, 50)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = r.output_item.icon
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 32)
		b.text = "  " + r.display_name
		b.pressed.connect(func() -> void:
			_sel = i
			Sound.play(&"ui_click")
			_refresh())
		_list.add_child(b)
	if _recipes.is_empty():
		_list.add_child(UIKit.label("No recipes for this station yet", 14, UIKit.TEXT_DIM))


func _refresh() -> void:
	if state == null or player == null:
		return
	var inv := player.inventory
	for i in mini(_list.get_child_count(), _recipes.size()):
		var b := _list.get_child(i) as Button
		if b == null:
			continue
		b.add_theme_color_override("font_color", UIKit.GOLD if i == _sel else UIKit.TEXT)
		b.modulate = Color.WHITE if _has_all(_recipes[i], inv) else Color(0.72, 0.68, 0.64)
	for c in _ings.get_children():
		c.queue_free()
	if _recipes.is_empty():
		_detail.text = ""
		_start_btn.disabled = true
	else:
		var r := _recipes[_sel]
		var hours := r.processing_hours
		_detail.text = "%s ×%d — %s%s\n%s" % [r.output_item.display_name, r.output_quantity,
			_duration_text(hours), "  · uses fuel" if r.requires_fuel else "", r.output_item.description]
		for ing: RecipeIngredient in r.ingredients:
			var have := ing.count_in(inv)
			_ings.add_child(UIKit.label("%s  %d / %d" % [ing.label(), have, ing.quantity], 14,
				UIKit.GOOD if have >= ing.quantity else UIKit.BAD))
		_start_btn.disabled = not _has_all(r, inv) or state.queue.size() >= ProductionState.MAX_QUEUE
	# queue
	for c in _queue_box.get_children():
		c.queue_free()
	if state.queue.is_empty():
		_queue_box.add_child(UIKit.label("Nothing queued", 13, UIKit.TEXT_DIM))
	for qi in state.queue.size():
		var job: Dictionary = state.queue[qi]
		var rec := Registry.get_recipe(StringName(str(job.r)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var name_l := UIKit.label(rec.display_name if rec else str(job.r), 14)
		name_l.custom_minimum_size = Vector2(130, 0)
		row.add_child(name_l)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 10)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 1.0
		bar.value = clampf(float(job.p) / maxf(rec.processing_hours, 0.001), 0.0, 1.0) if rec else 0.0
		row.add_child(bar)
		var cancel := UIKit.button("Cancel", 72)
		cancel.custom_minimum_size = Vector2(72, 40)
		cancel.focus_mode = Control.FOCUS_NONE
		var idx := qi
		cancel.pressed.connect(func() -> void:
			var why := state.cancel(idx, player.inventory)
			if why != "":
				player.notify_text(why, true)
				Sound.play(&"ui_error")
			else:
				Sound.play(&"ui_click")
			_refresh())
		row.add_child(cancel)
		_queue_box.add_child(row)
	var st_col := UIKit.GOOD if state.status == "Working" else (UIKit.TEXT_DIM if state.status == "Idle" else UIKit.BAD)
	_status.text = state.status
	_status.add_theme_color_override("font_color", st_col)
	if _fuel_row.visible:
		_fuel_label.text = "Fuel  %.1f h" % state.fuel_hours_left()
		_fuel_btn.disabled = _best_fuel_slot() < 0
	for s in _fuel_slots:
		s.refresh()
	for s in _out_slots:
		s.refresh()


static func _duration_text(hours: float) -> String:
	if hours >= 1.0:
		return "%.1f h" % hours
	return "%d min" % int(round(hours * 60.0))


func _has_all(r: CraftingRecipe, inv: Inventory) -> bool:
	for ing: RecipeIngredient in r.ingredients:
		if ing.count_in(inv) < ing.quantity:
			return false
	return true


func _enqueue() -> void:
	if _recipes.is_empty():
		return
	var why := state.enqueue(_recipes[_sel], player.inventory)
	if why != "":
		player.notify_text(why, true)
		Sound.play(&"ui_error")
	else:
		Sound.play(&"craft", 0.9)
		if state.requires_fuel_now() and state.fuel_hours_left() <= 0.0:
			player.notify_text("Add fuel to start", true)
	_refresh()


## The bag slot holding the longest-burning fuel (charcoal > coal > planks > wood).
func _best_fuel_slot() -> int:
	var best := -1
	var best_h := 0.0
	for i in player.inventory.capacity:
		var st := player.inventory.get_slot(i)
		if st and st.item.fuel_hours > best_h:
			best_h = st.item.fuel_hours
			best = i
	return best


func _add_fuel() -> void:
	var slot := _best_fuel_slot()
	if slot < 0:
		player.notify_text("No fuel in your pack (wood, planks, coal, charcoal)", true)
		Sound.play(&"ui_error")
		return
	var why := state.add_fuel(player.inventory, slot)
	if why != "":
		player.notify_text(why, true)
		Sound.play(&"ui_error")
	else:
		Sound.play(&"pickup", 0.8)
	_refresh()


func _collect() -> void:
	var n := state.collect(player.inventory)
	if n > 0:
		Sound.play(&"pickup", 1.2)
	else:
		player.notify_text("Nothing to collect" if state.output.used_slots() == 0 else "Your bag is full", true)
		Sound.play(&"ui_error")
	_refresh()


func _take_back(src: Inventory, index: int) -> void:
	if StoragePanel.transfer(src, player.inventory, index) > 0:
		Sound.play(&"pickup", 1.3)
		if src == state.output and state.status == "Output full":
			state.status = "Working"
	else:
		Sound.play(&"ui_error")
	_refresh()
