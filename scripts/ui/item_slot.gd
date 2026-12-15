class_name ItemSlot
extends Control
## Visual slot bound to an inventory index (or a hotbar index). Pure presentation:
## it reads the Inventory and forwards clicks / drag-drop to its owner.

signal clicked(slot: ItemSlot)
signal double_clicked(slot: ItemSlot)
signal dropped(from_index: int, to_index: int)

const SIZE := 58.0

var inventory: Inventory
var index := -1          ## inventory slot index shown
var hotbar_index := -1   ## >= 0 when this is a hotbar slot
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var key_hint := ""
var _pulse := 0.0
var _qty_label: Label
var _icon: TextureRect


func _init(p_inventory: Inventory = null, p_index := -1) -> void:
	inventory = p_inventory
	index = p_index
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_icon = TextureRect.new()
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 7
	_icon.offset_top = 7
	_icon.offset_right = -7
	_icon.offset_bottom = -7
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_qty_label = UIKit.label("", 15, UIKit.TEXT, true)
	_qty_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_qty_label.offset_left = -40
	_qty_label.offset_top = -24
	_qty_label.offset_right = -5
	_qty_label.offset_bottom = -3
	_qty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_qty_label)
	refresh()


func stack() -> ItemStack:
	if inventory == null:
		return null
	if hotbar_index >= 0:
		return inventory.hotbar_stack(hotbar_index)
	return inventory.get_slot(index)


func refresh() -> void:
	if _icon == null:
		return
	var s := stack()
	_icon.texture = s.item.icon if s else null
	_icon.modulate = Color(1.0, 0.45, 0.42, 0.75) if s and s.is_broken() else Color.WHITE
	_qty_label.text = str(s.quantity) if s and s.quantity > 1 else (str(s.charge) if s and s.charge >= 0 else "")
	queue_redraw()


func pulse() -> void:
	_pulse = 1.0
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		_pulse = v
		queue_redraw(), 1.0, 0.0, 0.35)
	_icon.pivot_offset = _icon.size * 0.5
	_icon.scale = Vector2(1.18, 1.18)
	create_tween().tween_property(_icon, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.06, 0.05, 0.05, 0.78))
	var s := stack()
	if s and s.item.rarity > 0:
		draw_rect(r.grow(-3), Color(s.item.rarity_color(), 0.12))
	var border := UIKit.GOLD if selected else Color(0.42, 0.33, 0.26)
	draw_rect(r, border, false, 3.0 if selected else 2.0)
	if _pulse > 0.0:
		draw_rect(r.grow(-2), Color(1, 0.9, 0.6, 0.35 * _pulse), false, 3.0)
	if key_hint != "":
		draw_string(get_theme_default_font(), Vector2(5, 16), key_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIKit.TEXT_DIM)
	# durability (tools) or charge (watering can) bar along the bottom edge
	if s and (s.durability >= 0 or s.charge >= 0):
		var f := s.durability_fraction() if s.durability >= 0 else float(s.charge) / maxf(s.item.max_charge, 1)
		var bar := Rect2(6, size.y - 7, size.x - 12, 3)
		draw_rect(bar, Color(0, 0, 0, 0.6))
		var col := Color(0.45, 0.7, 1.0) if s.durability < 0 else (UIKit.GOOD if f > 0.5 else (UIKit.GOLD if f > 0.2 else UIKit.BAD))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), col)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			double_clicked.emit(self)
		else:
			clicked.emit(self)
		accept_event()


func _get_drag_data(_pos: Vector2) -> Variant:
	var s := stack()
	if s == null:
		return null
	var prev := TextureRect.new()
	prev.texture = s.item.icon
	prev.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.size = Vector2(48, 48)
	prev.modulate.a = 0.85
	set_drag_preview(prev)
	var src := index if hotbar_index < 0 else inventory.hotbar[hotbar_index]
	return {"slot_from": src}


func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("slot_from")


func _drop_data(_pos: Vector2, data: Variant) -> void:
	dropped.emit(int(data.slot_from), index if hotbar_index < 0 else hotbar_index)
