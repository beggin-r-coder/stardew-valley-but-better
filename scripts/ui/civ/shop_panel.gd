class_name ShopPanel
extends Control
## Merchant screen: Buy / Sell / Repair tabs, item rows (icon, name, description,
## stock, unit price), a quantity selector with the exact total, "Your Money", and
## the reason an action is unavailable (stock, reputation, bag space, gold...).
## Trades are atomic calls into Civilization; this panel only displays.
## Keys: Enter confirm · Tab next tab · -/+ quantity · Esc close.

signal closed

var civ: Civilization
var player: Player
var npc: StringName = &""
var merchant: StringName = &""
var tab := "buy"
var _sel_id: StringName = &""   # buy: item id
var _sel_slot := -1             # sell / repair: bag slot
var _qty := 1
var _panel: PanelContainer
var _title: Label
var _tabs: HBoxContainer
var _list: VBoxContainer
var _detail_name: Label
var _detail_desc: Label
var _qty_label: Label
var _total: Label
var _reason: Label
var _confirm: Button
var _money: Label
var _event: Label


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
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	_title = UIKit.label("Shop", 22, UIKit.GOLD)
	top.add_child(_title)
	top.add_child(CivUI.expand())
	var x := UIKit.button("✕", 44)
	x.pressed.connect(close)
	top.add_child(x)
	v.add_child(top)
	_event = UIKit.label("", 13, UIKit.GOOD)
	v.add_child(_event)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	v.add_child(_tabs)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	v.add_child(body)
	var sc: Array = CivUI.scroll(320)
	(sc[0] as ScrollContainer).custom_minimum_size = Vector2(470, 320)
	body.add_child(sc[0])
	_list = sc[1]
	var det := VBoxContainer.new()
	det.custom_minimum_size = Vector2(250, 0)
	det.add_theme_constant_override("separation", 8)
	body.add_child(det)
	_detail_name = UIKit.label("", 18, UIKit.TEXT)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det.add_child(_detail_name)
	_detail_desc = UIKit.label("", 13, UIKit.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.custom_minimum_size = Vector2(250, 60)
	det.add_child(_detail_desc)
	var qrow := HBoxContainer.new()
	var minus := UIKit.button("−", 48)
	minus.pressed.connect(func() -> void: _set_qty(_qty - 1))
	qrow.add_child(minus)
	_qty_label = UIKit.label("1", 18, UIKit.TEXT)
	_qty_label.custom_minimum_size.x = 48
	_qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qrow.add_child(_qty_label)
	var plus := UIKit.button("+", 48)
	plus.pressed.connect(func() -> void: _set_qty(_qty + 1))
	qrow.add_child(plus)
	var five := UIKit.button("×5", 56)
	five.pressed.connect(func() -> void: _set_qty(_qty + 5))
	qrow.add_child(five)
	det.add_child(qrow)
	_total = UIKit.label("", 17, UIKit.GOLD)
	det.add_child(_total)
	_reason = UIKit.label("", 14, UIKit.BAD)
	_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reason.custom_minimum_size.x = 250
	det.add_child(_reason)
	_confirm = UIKit.button("Buy", 200)
	_confirm.custom_minimum_size = Vector2(230, 54)
	_confirm.pressed.connect(confirm)
	det.add_child(_confirm)
	var foot := HBoxContainer.new()
	_money = UIKit.label("", 18, UIKit.GOLD, true)
	foot.add_child(UIKit.label("Your Money: ", 16, UIKit.TEXT_DIM))
	foot.add_child(_money)
	foot.add_child(CivUI.expand())
	foot.add_child(UIKit.label("Enter Confirm · Tab Switch · −/+ Qty · Esc Close", 12, UIKit.TEXT_DIM))
	v.add_child(foot)
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p_civ: Civilization, p_player: Player) -> void:
	civ = p_civ
	player = p_player
	civ.changed.connect(func() -> void:
		if visible:
			_refresh())


func open(npc_id: StringName, p_tab := "buy") -> void:
	var def: NPCDefinition = CivData.npcs.get(npc_id)
	if def == null:
		return
	npc = npc_id
	merchant = def.merchant_id
	var m: MerchantDefinition = CivData.merchants.get(merchant)
	_title.text = "%s — %s" % [m.display_name if m else "Shop", def.display_name]
	CivUI.clear(_tabs)
	for t in _tab_ids():
		var b := UIKit.button(t.capitalize(), 110)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta(&"tab", t)
		b.pressed.connect(func() -> void: _set_tab(t))
		_tabs.add_child(b)
	visible = true
	_set_tab(p_tab if _tab_ids().has(p_tab) else _tab_ids()[0])
	_center()
	CivUI.pop(_panel)


func _tab_ids() -> Array:
	var out: Array = []
	if merchant != &"":
		out.append_array(["buy", "sell"])
	var def: NPCDefinition = CivData.npcs.get(npc)
	if def and def.services.has("repair"):
		out.append("repair")
	return out


func close() -> void:
	if not visible:
		return
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


func _center() -> void:
	CivUI.center(_panel)


func _set_tab(t: String) -> void:
	tab = t
	_sel_id = &""
	_sel_slot = -1
	_qty = 1
	for b in _tabs.get_children():
		(b as Button).add_theme_color_override("font_color", UIKit.GOLD if b.get_meta(&"tab") == t else UIKit.TEXT)
	_refresh()


func _set_qty(q: int) -> void:
	_qty = clampi(q, 1, _max_qty())
	_refresh_detail()


func _max_qty() -> int:
	if tab == "buy" and _sel_id != &"":
		return maxi(mini(civ.merchants.stock_of(merchant, _sel_id), 99), 1)
	if tab == "sell" and _sel_slot >= 0:
		var st := player.inventory.get_slot(_sel_slot)
		return st.quantity if st else 1
	return 1


func _ctx() -> Dictionary:
	return civ.shop_ctx(npc)


# ------------------------------------------------------------------ list
func _refresh() -> void:
	if not visible:
		return
	_money.text = CivUI.gold_text(civ.wallet.gold)
	var mods := civ.events.price_mods()
	_event.text = "Event prices active" if float(mods.buy_mult) != 1.0 or float(mods.sell_mult) != 1.0 \
		or not (mods.buy_mult_items as Dictionary).is_empty() or not (mods.sell_mult_tags as Dictionary).is_empty() else ""
	_event.visible = _event.text != ""
	CivUI.clear(_list)
	match tab:
		"buy":
			_fill_buy()
		"sell":
			_fill_sell()
		"repair":
			_fill_repair()
	_refresh_detail()
	_center.call_deferred()


func _row(icon: Texture2D, title: String, sub: String, right: String, selected: bool, dim: bool, cb: Callable) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggle_mode = true
	b.button_pressed = selected
	b.pressed.connect(cb)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = icon
	ic.custom_minimum_size = Vector2(36, 36)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_theme_constant_override("separation", 0)
	var tl := UIKit.label(title, 15, UIKit.TEXT_DIM if dim else UIKit.TEXT)
	tl.clip_text = true
	tv.add_child(tl)
	var sl := UIKit.label(sub, 11, UIKit.TEXT_DIM)
	sl.clip_text = true
	tv.add_child(sl)
	h.add_child(tv)
	var rl := UIKit.label(right, 16, UIKit.TEXT_DIM if dim else UIKit.GOLD)
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(rl)
	b.add_child(h)
	_list.add_child(b)


func _fill_buy() -> void:
	var m: MerchantDefinition = CivData.merchants.get(merchant)
	if m == null:
		return
	if not civ.merchant_open(merchant):
		_list.add_child(UIKit.label("Closed right now.", 15, UIKit.TEXT_DIM))
		return
	var ctx := _ctx()
	for e in m.stock:
		var id := StringName(str(e.item))
		var item := Registry.get_item(id)
		if item == null:
			continue
		var stock := civ.merchants.stock_of(merchant, id)
		var locked := int(ctx.rep_tier) < int(e.get("min_rep", 0))
		var sub := "Stock %d  ·  %s" % [stock, item.description.get_slice("\n", 0)]
		if locked:
			sub = "Requires reputation: %s" % civ.settlement().tier_names[int(e.min_rep)]
		if _sel_id == &"" and stock > 0 and not locked:
			_sel_id = id
		var sel := _sel_id == id
		_row(item.icon, item.display_name, sub, CivUI.gold_text(civ.merchants.buy_price(merchant, item, ctx)),
			sel, stock <= 0 or locked, func() -> void:
				_sel_id = id
				_qty = 1
				_refresh())


func _fill_sell() -> void:
	var m: MerchantDefinition = CivData.merchants.get(merchant)
	var inv := player.inventory
	var ctx := _ctx()
	var any := false
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st == null or not m.buys(st.item):
			continue
		any = true
		if _sel_slot < 0:
			_sel_slot = i
		var frac := st.durability_fraction() if st.item.has_durability() else 1.0
		var unit := civ.merchants.sell_price(merchant, st.item, ctx, frac)
		var slot := i
		var sub := "You have %d" % st.quantity + ("  ·  %d%% condition" % int(frac * 100.0) if st.item.has_durability() else "")
		_row(st.item.icon, st.item.display_name, sub, CivUI.gold_text(unit), _sel_slot == i, unit <= 0, func() -> void:
			_sel_slot = slot
			_qty = 1
			_refresh())
	if not any:
		_list.add_child(UIKit.label("%s isn't interested in anything you carry." % m.display_name, 14, UIKit.TEXT_DIM))


func _fill_repair() -> void:
	var inv := player.inventory
	var any := false
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st == null or not st.item.has_durability():
			continue
		any = true
		if _sel_slot < 0 and st.durability < st.item.max_durability:
			_sel_slot = i
		var slot := i
		var cost := civ.repair_cost(i)
		_row(st.item.icon, st.item.display_name, "Condition %d / %d" % [st.durability, st.item.max_durability],
			CivUI.gold_text(cost) if cost > 0 else "—", _sel_slot == i, cost <= 0, func() -> void:
				_sel_slot = slot
				_refresh())
	if not any:
		_list.add_child(UIKit.label("You carry nothing that needs repair.", 14, UIKit.TEXT_DIM))


# ------------------------------------------------------------------ detail
func _refresh_detail() -> void:
	_qty_label.text = str(_qty)
	_money.text = CivUI.gold_text(civ.wallet.gold)
	var ctx := _ctx()
	var why := ""
	_detail_name.text = ""
	_detail_desc.text = ""
	_total.text = ""
	match tab:
		"buy":
			_confirm.text = "Buy"
			var item := Registry.get_item(_sel_id) if _sel_id != &"" else null
			if item == null:
				why = "Choose something"
			else:
				_detail_name.text = item.display_name
				_detail_desc.text = item.description
				why = civ.merchants.buy_block_reason(merchant, _sel_id, _qty, ctx, player.inventory, civ.wallet)
				_total.text = "Total: %s" % CivUI.gold_text(civ.merchants.total_buy(merchant, item, _qty, ctx))
		"sell":
			_confirm.text = "Sell"
			var st := player.inventory.get_slot(_sel_slot) if _sel_slot >= 0 else null
			if st == null:
				why = "Choose something to sell"
			else:
				_detail_name.text = st.item.display_name
				_detail_desc.text = st.item.description
				why = civ.merchants.sell_block_reason(merchant, player.inventory, _sel_slot, _qty, civ.wallet)
				var frac := st.durability_fraction() if st.item.has_durability() else 1.0
				_total.text = "You get: %s" % CivUI.gold_text(civ.merchants.total_sell(merchant, st.item, _qty, ctx, frac))
		"repair":
			_confirm.text = "Repair"
			var rs := player.inventory.get_slot(_sel_slot) if _sel_slot >= 0 else null
			if rs == null:
				why = "Choose a tool or weapon"
			else:
				_detail_name.text = rs.item.display_name
				_detail_desc.text = "Restores full durability."
				why = civ.repair_block_reason(_sel_slot)
				_total.text = "Cost: %s" % CivUI.gold_text(civ.repair_cost(_sel_slot))
	_reason.text = why
	_confirm.disabled = why != ""


func confirm() -> void:
	var r: Dictionary = {}
	match tab:
		"buy":
			r = civ.buy(npc, merchant, _sel_id, _qty)
			if r.ok:
				player.notify_text("Bought %d %s for %d gold" % [_qty, Registry.get_item(_sel_id).display_name, int(r.gold)])
		"sell":
			var st := player.inventory.get_slot(_sel_slot)
			var nm := st.item.display_name if st else ""
			r = civ.sell(npc, merchant, _sel_slot, _qty)
			if r.ok:
				player.notify_text("Sold %d %s for %d gold" % [_qty, nm, int(r.gold)])
				if player.inventory.get_slot(_sel_slot) == null:
					_sel_slot = -1
		"repair":
			r = civ.repair(_sel_slot)
			if r.ok:
				player.notify_text("Repaired for %d gold" % int(r.gold))
	if r.is_empty():
		return
	if r.ok:
		Sound.play(&"pickup", 1.1)
		_qty = 1
	else:
		player.notify_text(str(r.reason), true)
		Sound.play(&"ui_error")
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_TAB:
		var ids := _tab_ids()
		_set_tab(ids[(ids.find(tab) + 1) % ids.size()])
	elif event.is_action_pressed("pause") or event.is_action_pressed("inventory"):
		close()
	elif event.is_action_pressed("ui_accept"):
		confirm()
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_MINUS, KEY_KP_SUBTRACT:
				_set_qty(_qty - 1)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_set_qty(_qty + 1)
			_:
				return
	else:
		return
	get_viewport().set_input_as_handled()
