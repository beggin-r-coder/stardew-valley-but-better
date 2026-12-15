class_name InventoryPanel
extends Control
## Inventory screen: 24-slot grid, selected-item preview, hotbar assignment, use.
## Slot rearranging: drag & drop (mouse or touch) or tap a slot, press "Move",
## then tap the destination. All changes go through Inventory's API.
## The left column shows the equipment slots that exist (main hand, head, body,
## accessory) and the player's resulting stats; tap a slot to unequip, or select a
## bag item and press "Equip". Equipping goes through Equipment's transactions.

signal closed

var inventory: Inventory
var player: Player
var _grid: GridContainer
var _slots: Array[ItemSlot] = []
var _sel := -1
var _moving := false
var _icon: TextureRect
var _name: Label
var _meta: Label
var _desc: Label
var _use_btn: Button
var _move_btn: Button
var _assign_box: HBoxContainer
var _panel: PanelContainer
var _equip_btn: Button
var _equip_slots: Dictionary = {}  # slot -> Button
var _stats_label: Label
var _sel_equip: StringName = &""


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
	h.add_child(_build_equipment_column())
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	var title_row := HBoxContainer.new()
	title_row.add_child(UIKit.label("Inventory", 22, UIKit.GOLD))
	left.add_child(title_row)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(_grid)
	left.add_child(UIKit.label("Drag items onto the hotbar, or select one and assign a key.", 13, UIKit.TEXT_DIM))
	# details column
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(270, 0)
	right.add_theme_constant_override("separation", 8)
	h.add_child(right)
	var close_btn := UIKit.button("✕", 44)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_btn.pressed.connect(close)
	right.add_child(close_btn)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(96, 96)
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	right.add_child(_icon)
	_name = UIKit.label("", 19, UIKit.TEXT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_name)
	_meta = UIKit.label("", 13, UIKit.TEXT_DIM)
	_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_meta)
	_desc = UIKit.label("", 14, UIKit.TEXT)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(260, 70)
	right.add_child(_desc)
	right.add_child(UIKit.label("Assign to hotbar", 13, UIKit.TEXT_DIM))
	_assign_box = HBoxContainer.new()
	_assign_box.add_theme_constant_override("separation", 4)
	right.add_child(_assign_box)
	for i in 6:
		var b := UIKit.button(str(i + 1), 40)
		b.custom_minimum_size = Vector2(40, 40)
		b.pressed.connect(_assign.bind(i))
		_assign_box.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	right.add_child(row)
	_use_btn = UIKit.button("Use", 128)
	_use_btn.pressed.connect(_use)
	row.add_child(_use_btn)
	_move_btn = UIKit.button("Move", 128)
	_move_btn.toggle_mode = true
	_move_btn.toggled.connect(func(on: bool) -> void: _moving = on)
	row.add_child(_move_btn)
	_equip_btn = UIKit.button("Equip", 264)
	_equip_btn.pressed.connect(_equip_or_unequip)
	right.add_child(_equip_btn)
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p: Player) -> void:
	player = p
	inventory = p.inventory
	for c in _grid.get_children():
		c.queue_free()
	_slots.clear()
	for i in inventory.capacity:
		var s := ItemSlot.new(inventory, i)
		s.clicked.connect(_on_slot_clicked)
		s.double_clicked.connect(func(sl: ItemSlot) -> void:
			_select(sl.index)
			_use())
		s.dropped.connect(func(from_i: int, to_i: int) -> void:
			inventory.move_slot(from_i, to_i)
			Sound.play(&"ui_click")
			_select(to_i))
		_grid.add_child(s)
		_slots.append(s)
	inventory.changed.connect(_refresh)
	inventory.hotbar_changed.connect(_refresh)
	p.equipment.changed.connect(func(_s: StringName) -> void: _refresh())
	p.stats.stats_recomputed.connect(_refresh)


func open() -> void:
	_select(_first_filled())
	_refresh()
	_center()
	UIKit.show_animated(_panel)
	visible = true
	Sound.play(&"ui_open")


func close() -> void:
	if not visible:
		return
	_moving = false
	_move_btn.button_pressed = false
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


func _center() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	var vs := get_viewport_rect().size
	_panel.position = (vs - _panel.size) * 0.5 + Vector2(0, -30)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("inventory") or event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()


func _first_filled() -> int:
	for i in inventory.capacity:
		if not inventory.is_slot_empty(i):
			return i
	return 0


func _on_slot_clicked(s: ItemSlot) -> void:
	if _moving and _sel >= 0 and s.index != _sel:
		inventory.move_slot(_sel, s.index)
		_moving = false
		_move_btn.button_pressed = false
	_select(s.index)
	Sound.play(&"ui_click")


func _select(i: int) -> void:
	_sel = i
	_sel_equip = &""
	_refresh()


func _build_equipment_column() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(190, 0)
	col.add_child(UIKit.label("Equipment", 22, UIKit.GOLD))
	for slot in Equipment.SLOTS:
		var b := UIKit.button(Equipment.SLOT_NAMES[slot], 190)
		b.custom_minimum_size = Vector2(190, 52)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width", 36)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.pressed.connect(_on_equip_slot.bind(slot))
		col.add_child(b)
		_equip_slots[slot] = b
	_stats_label = UIKit.label("", 14, UIKit.TEXT)
	col.add_child(_stats_label)
	return col


func _on_equip_slot(slot: StringName) -> void:
	_sel = -1
	_sel_equip = slot
	Sound.play(&"ui_click")
	_refresh()


func _equip_or_unequip() -> void:
	if player == null:
		return
	var reason := ""
	if _sel_equip != &"":
		reason = player.equipment.unequip(_sel_equip)
		if reason == "":
			_sel_equip = &""
	elif _sel >= 0:
		reason = player.equipment.equip_from_inventory(_sel)
	if reason != "":
		player.notify_text(reason, true)
		Sound.play(&"ui_error")
	else:
		Sound.play(&"pickup", 1.2)
	_refresh()


func _refresh_equipment() -> void:
	if player == null:
		return
	for slot in _equip_slots:
		var b: Button = _equip_slots[slot]
		var it := player.equipment.get_item(slot)
		b.text = "%s\n%s" % [Equipment.SLOT_NAMES[slot], it.display_name if it else "—"]
		b.icon = it.icon if it else null
		b.button_pressed = false
		b.modulate = Color(1.15, 1.05, 0.8) if slot == _sel_equip else Color.WHITE
	var st := player.stats
	var w := player.equipment.weapon()
	_stats_label.text = "Level %d\nHealth %d / %d\nStamina %d\nAttack %d%s\nDefense %d\nCrit %d%%\nGathering ×%.1f" % [
		player.progression.level, roundi(st.health), roundi(st.max_health), roundi(st.max_stamina),
		roundi(st.attack), (" (+%d weapon)" % roundi(w.damage)) if w else "", roundi(st.defense),
		roundi(st.crit_chance * 100.0), st.gather_power]


func _bonus_text(it: ItemDefinition) -> String:
	var parts: PackedStringArray = []
	if it is WeaponDefinition:
		var w := it as WeaponDefinition
		parts.append("Damage %d · Speed ×%.2f" % [roundi(w.damage), w.attack_speed])
	for k in it.stat_bonuses:
		var v: float = it.stat_bonuses[k]
		var key := String(k).replace("_", " ").capitalize()
		parts.append(("%s +%d%%" % [key, roundi(v * 100.0)]) if k == &"crit_chance" else ("%s %+d" % [key, roundi(v)]))
	if it.required_level > 1:
		parts.append("Requires level %d" % it.required_level)
	return "\n".join(parts)


func _refresh() -> void:
	if inventory == null:
		return
	for s in _slots:
		s.selected = s.index == _sel
		var hb := inventory.hotbar.find(s.index)
		s.key_hint = str(hb + 1) if hb >= 0 else ""
		s.refresh()
	_refresh_equipment()
	if _sel_equip != &"":
		var eq := player.equipment.get_item(_sel_equip)
		_assign_box.visible = false
		_move_btn.disabled = true
		_use_btn.disabled = true
		_equip_btn.visible = eq != null
		_equip_btn.text = "Unequip"
		_icon.texture = eq.icon if eq else null
		_name.text = eq.display_name if eq else Equipment.SLOT_NAMES[_sel_equip]
		_name.add_theme_color_override("font_color", eq.rarity_color() if eq else UIKit.TEXT)
		_meta.text = "Equipped · %s" % Equipment.SLOT_NAMES[_sel_equip] if eq else "Empty slot"
		_desc.text = (eq.description + "\n" + _bonus_text(eq)) if eq else "Select an item in your pack and press Equip."
		return
	var st := inventory.get_slot(_sel)
	_assign_box.visible = st != null
	_move_btn.disabled = st == null
	_equip_btn.visible = st != null and st.item.is_equippable()
	_equip_btn.text = "Equip"
	if st == null:
		_icon.texture = null
		_name.text = "Empty"
		_meta.text = ""
		_desc.text = "Gather resources in the world to fill your pack."
		_use_btn.disabled = true
		return
	var it := st.item
	_icon.texture = it.icon
	_name.text = it.display_name
	_name.add_theme_color_override("font_color", it.rarity_color())
	var cat: String = ItemDefinition.Category.keys()[it.category].capitalize()
	var rar: String = ItemDefinition.Rarity.keys()[it.rarity].capitalize()
	_meta.text = "%s · %s · %d / %d" % [rar, cat, st.quantity, it.max_stack_size]
	_desc.text = it.description
	var bt := _bonus_text(it)
	if bt != "":
		_desc.text += "\n" + bt
	_use_btn.disabled = not (it.is_consumable() or it.is_placeable())
	_use_btn.text = "Place" if it.is_placeable() else "Use"


func _assign(hotbar_i: int) -> void:
	if _sel >= 0 and not inventory.is_slot_empty(_sel):
		inventory.assign_hotbar(hotbar_i, _sel)
		Sound.play(&"pickup", 1.4)


func _use() -> void:
	var st := inventory.get_slot(_sel)
	if st == null or player == null:
		return
	# route through the hotbar selection so gameplay logic stays in Player
	var hb := inventory.hotbar.find(_sel)
	if hb < 0:
		hb = inventory.selected_hotbar
		inventory.assign_hotbar(hb, _sel)
	inventory.select_hotbar(hb)
	var placeable := st.item.is_placeable()
	if placeable:
		close()
	player.use_selected_item()
	_refresh()
