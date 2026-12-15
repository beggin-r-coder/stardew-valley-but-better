class_name StoragePanel
extends Control
## Transfer screen for a storage chest: the pack on the left, the chest on the right.
## Tap (or click) a stack to move all of it to the other side; whatever does not fit
## stays where it was. A move is add-then-remove of exactly what was added, so items
## can never be duplicated or lost.

signal closed

var player: Player
var chest: StorageChest
var _panel: PanelContainer
var _pack_grid: GridContainer
var _chest_grid: GridContainer
var _pack_slots: Array[ItemSlot] = []
var _chest_slots: Array[ItemSlot] = []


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
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(UIKit.label("Storage Chest", 22, UIKit.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var close_btn := UIKit.button("✕", 44)
	close_btn.pressed.connect(close)
	top.add_child(close_btn)
	v.add_child(top)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	v.add_child(h)
	var lp := VBoxContainer.new()
	lp.add_child(UIKit.label("Your pack", 15, UIKit.TEXT_DIM))
	_pack_grid = GridContainer.new()
	_pack_grid.columns = 6
	_pack_grid.add_theme_constant_override("h_separation", 6)
	_pack_grid.add_theme_constant_override("v_separation", 6)
	lp.add_child(_pack_grid)
	h.add_child(lp)
	var rp := VBoxContainer.new()
	rp.add_child(UIKit.label("Chest", 15, UIKit.TEXT_DIM))
	_chest_grid = GridContainer.new()
	_chest_grid.columns = 4
	_chest_grid.add_theme_constant_override("h_separation", 6)
	_chest_grid.add_theme_constant_override("v_separation", 6)
	rp.add_child(_chest_grid)
	h.add_child(rp)
	v.add_child(UIKit.label("Tap a stack to move it to the other side.", 13, UIKit.TEXT_DIM))
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p: Player) -> void:
	player = p
	for i in p.inventory.capacity:
		var s := ItemSlot.new(p.inventory, i)
		s.clicked.connect(func(sl: ItemSlot) -> void: _transfer(player.inventory, chest.storage if chest else null, sl.index))
		_pack_grid.add_child(s)
		_pack_slots.append(s)
	p.inventory.changed.connect(_refresh)


func open(c: StorageChest) -> void:
	if chest and chest.storage.changed.is_connected(_refresh):
		chest.storage.changed.disconnect(_refresh)
	chest = c
	for s in _chest_slots:
		s.queue_free()
	_chest_slots.clear()
	for i in c.storage.capacity:
		var s := ItemSlot.new(c.storage, i)
		s.clicked.connect(func(sl: ItemSlot) -> void: _transfer(chest.storage, player.inventory, sl.index))
		_chest_grid.add_child(s)
		_chest_slots.append(s)
	c.storage.changed.connect(_refresh)
	_refresh()
	_center.call_deferred()
	UIKit.show_animated(_panel)
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


## Moves as much of the stack in `from` slot `index` into `to` as fits.
static func transfer(from: Inventory, to: Inventory, index: int) -> int:
	if from == null or to == null:
		return 0
	var st := from.get_slot(index)
	if st == null:
		return 0
	var item := st.item
	var want := st.quantity
	var leftover := to.add_item(item, want)
	var moved := want - leftover
	if moved > 0:
		from.remove_from_slot(index, moved)
	return moved


func _transfer(from: Inventory, to: Inventory, index: int) -> void:
	var moved := StoragePanel.transfer(from, to, index)
	if moved > 0:
		Sound.play(&"pickup", 1.3)
	elif from and not from.is_slot_empty(index):
		player.notify_text("No room", true)
		Sound.play(&"ui_error")
	_refresh()


func _refresh() -> void:
	for s in _pack_slots:
		s.refresh()
	for s in _chest_slots:
		s.refresh()


func _center() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	var vs := get_viewport_rect().size
	_panel.position = (vs - _panel.size) * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("inventory") or event.is_action_pressed("pause") \
			or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()
