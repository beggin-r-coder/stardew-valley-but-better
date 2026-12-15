class_name DialogueBox
extends Control
## Conversation UI (bottom of the screen): portrait, name tab, typewriter text,
## choices. Text appears at the chosen speed; tap / E / Enter completes the line,
## then continues. Choices are large touch targets and also take number keys.
## After the NPC's dialogue graph ends, the standard menu appears: hand-ins, work
## offers, Trade, services, Repair, Contracts, Give a gift, Goodbye. Every action is
## performed by Civilization; this panel only presents results.

signal closed
signal shop_requested(npc_id: StringName, tab: String)
signal board_requested(kind: String)

const SPEEDS := {"Slow": 24.0, "Normal": 48.0, "Fast": 110.0, "Instant": 0.0}
const SPEED_ORDER := ["Slow", "Normal", "Fast", "Instant"]
static var speed_name := "Normal"

var civ: Civilization
var player: Player
var npc: StringName = &""
var _panel: PanelContainer
var _portrait: TextureRect
var _name: Label
var _title: Label
var _text: Label
var _choices: VBoxContainer
var _hint: Label
var _speed_btn: Button
var _full := ""
var _shown := 0.0
var _continue: Callable = Callable()
var _gift_mode := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = UIKit.panel(true)
	add_child(_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_panel.add_child(h)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	h.add_child(left)
	var frame := PanelContainer.new()
	var fs := UIKit.panel_style(false, 6, 2)
	fs.bg_color = Color(0.2, 0.16, 0.13, 1.0)
	frame.add_theme_stylebox_override("panel", fs)
	_portrait = CivUI.portrait(null, 112.0)
	frame.add_child(_portrait)
	left.add_child(frame)
	_title = UIKit.label("", 12, UIKit.TEXT_DIM)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.custom_minimum_size.x = 120
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_title)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	h.add_child(right)
	var top := HBoxContainer.new()
	var tab := PanelContainer.new()
	var ts := UIKit.panel_style(false, 4, 1)
	ts.bg_color = Color(0.42, 0.3, 0.18, 1.0)
	ts.content_margin_left = 12
	ts.content_margin_right = 12
	ts.content_margin_top = 2
	ts.content_margin_bottom = 2
	tab.add_theme_stylebox_override("panel", ts)
	_name = UIKit.label("", 18, Color(1.0, 0.92, 0.75), true)
	tab.add_child(_name)
	top.add_child(tab)
	top.add_child(CivUI.expand())
	_speed_btn = UIKit.button("Text: Normal", 120)
	_speed_btn.custom_minimum_size = Vector2(130, 34)
	_speed_btn.add_theme_font_size_override("font_size", 12)
	_speed_btn.focus_mode = Control.FOCUS_NONE
	_speed_btn.pressed.connect(_cycle_speed)
	top.add_child(_speed_btn)
	right.add_child(top)
	_text = UIKit.label("", 17, UIKit.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(520, 64)
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	right.add_child(_text)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 5)
	right.add_child(_choices)
	_hint = UIKit.label("", 12, UIKit.TEXT_DIM)
	right.add_child(_hint)
	_panel.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
			advance())
	visible = false
	get_viewport().size_changed.connect(_layout)


func bind(p_civ: Civilization, p_player: Player) -> void:
	civ = p_civ
	player = p_player


func open(npc_id: StringName) -> void:
	var def: NPCDefinition = CivData.npcs.get(npc_id)
	if def == null:
		return
	npc = npc_id
	_gift_mode = false
	CivUI.set_portrait(_portrait, def)
	_name.text = def.display_name
	_title.text = def.title
	_speed_btn.text = "Text: %s" % speed_name
	visible = true
	var node := civ.begin_conversation(npc_id)
	_show_node(node)
	_layout()  # before the entry tween, which animates towards the current position
	UIKit.show_animated(_panel, Vector2(0, 24))


func close() -> void:
	if not visible:
		return
	visible = false
	civ.end_conversation()
	Sound.play(&"ui_close")
	closed.emit()


func _layout() -> void:
	var vs := get_viewport_rect().size
	var w := minf(vs.x - 40.0, 860.0)
	_panel.custom_minimum_size.x = w
	_text.custom_minimum_size.x = w - 190.0
	_panel.size = Vector2(w, 0)
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = Vector2(20.0, vs.y - _panel.size.y - 96.0)


# ------------------------------------------------------------------ text
func _say(text: String, then: Callable = Callable()) -> void:
	_full = civ.fill(text, npc)
	_text.text = _full
	_shown = 0.0
	var sp: float = SPEEDS.get(speed_name, 48.0)
	_text.visible_characters = -1 if sp <= 0.0 else 0
	_continue = then
	CivUI.clear(_choices)
	_hint.text = ""
	_layout.call_deferred()


func is_typing() -> bool:
	return _text.visible_characters >= 0 and _text.visible_characters < _full.length()


func _process(delta: float) -> void:
	if not visible or not is_typing():
		return
	var sp: float = SPEEDS.get(speed_name, 48.0)
	_shown += delta * sp
	_text.visible_characters = mini(int(_shown), _full.length())
	if not is_typing():
		_on_line_done()


func _finish_line() -> void:
	_text.visible_characters = -1
	_on_line_done()


func _on_line_done() -> void:
	if _choices.get_child_count() == 0 and _continue.is_valid():
		_hint.text = "▼  Tap or press E to continue"


## Tap / E / Enter: complete the line, then continue if there is nowhere to choose.
func advance() -> void:
	if is_typing():
		_finish_line()
		return
	if _choices.get_child_count() == 0 and _continue.is_valid():
		var c := _continue
		_continue = Callable()
		c.call()


func _cycle_speed() -> void:
	var i := SPEED_ORDER.find(speed_name)
	speed_name = SPEED_ORDER[(i + 1) % SPEED_ORDER.size()]
	_speed_btn.text = "Text: %s" % speed_name


func _choice(text: String, cb: Callable, enabled := true, reason := "") -> Button:
	var n := _choices.get_child_count() + 1
	var b := CivUI.row_button("%d.  %s%s" % [n, text, "" if reason == "" else "   (%s)" % reason], 44)
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	_choices.add_child(b)
	_layout.call_deferred()
	return b


func _show_choices_after_text(build: Callable) -> void:
	# choices appear with the line (tap-through still completes the text first)
	build.call()


# ------------------------------------------------------------------ graph
func _show_node(node_id: String) -> void:
	if node_id == "":
		_show_menu()
		return
	var n := civ.dialogue_node(npc, node_id)
	if n.is_empty():
		_show_menu()
		return
	for a in n.get("do", []):
		if a is Dictionary:
			var msg := civ.run_action(a, npc)
			if msg != "":
				player.notify_text(msg)
	var choices := civ.node_choices(npc, n)
	var nx: Variant = n.get("next")
	if choices.is_empty():
		_say(str(n.get("text", "")), func() -> void: _show_node(str(nx) if nx != null else ""))
		return
	_say(str(n.get("text", "")))
	for c in choices:
		var cc: Dictionary = c
		_choice(str(cc.get("text", "...")), func() -> void:
			for a in cc.get("do", []):
				if a is Dictionary:
					var msg := civ.run_action(a, npc)
					if msg != "":
						player.notify_text(msg)
			var cn: Variant = cc.get("next")
			_show_node(str(cn) if cn != null else ""))


## The standard menu after the greeting.
func _show_menu(text := "") -> void:
	var def: NPCDefinition = CivData.npcs.get(npc)
	_say(text if text != "" else _menu_line(def))
	for o in civ.npc_options(npc):
		var od: Dictionary = o
		_choice(str(od.label), func() -> void: _on_option(str(od.id)), bool(od.enabled), str(od.reason))


func _menu_line(def: NPCDefinition) -> String:
	if def == null:
		return "..."
	match civ.relationships.tier(npc):
		0:
			return "Anything else?"
		1:
			return "What can I do for you?"
		2:
			return "Good to see you. What do you need?"
		_:
			return "Always a pleasure, friend. What'll it be?"


func _on_option(id: String) -> void:
	if id == "bye":
		close()
	elif id == "trade":
		shop_requested.emit(npc, "buy")
		close()
	elif id == "repair":
		shop_requested.emit(npc, "repair")
		close()
	elif id == "contracts":
		board_requested.emit("contracts")
		close()
	elif id == "pending":
		var n := civ.claim_pending()
		_show_menu("Here - I kept these for you." if n > 0 else "Your bag is still too full for what I'm holding.")
	elif id == "gift":
		_show_gift_picker()
	elif id.begins_with("offer:"):
		var qid := StringName(id.trim_prefix("offer:"))
		var q: QuestDefinition = CivData.quests[qid]
		_say(q.offer_text)
		_choice("Accept: %s" % q.title, func() -> void:
			civ.accept_quest(qid)
			_show_menu("Thank you. I'll be here when it's done."))
		_choice("Not now", func() -> void: _show_menu())
	elif id.begins_with("turnin:"):
		var tid := StringName(id.trim_prefix("turnin:"))
		var tq: QuestDefinition = CivData.quests[tid]
		var r := civ.turn_in_quest(tid)
		if r.ok:
			var lines: PackedStringArray = r.lines
			_say("%s\n\n%s" % [tq.complete_text, "  ·  ".join(lines)], func() -> void: _show_menu())
		else:
			_show_menu(tq.progress_text if tq.progress_text != "" else str(r.reason))
	elif id.begins_with("service:"):
		var sid := StringName(id.trim_prefix("service:"))
		var s: ServiceDefinition = CivData.services[sid]
		var res := civ.use_service(sid)
		if not res.ok:
			_show_menu(str(res.reason))
		elif s.kind == &"room":
			_say(str(res.text), func() -> void: close())
		else:
			_say(str(res.text), func() -> void: _show_menu())


# ------------------------------------------------------------------ gifts
func _show_gift_picker() -> void:
	var def: NPCDefinition = CivData.npcs.get(npc)
	_say("What would you like to give %s?" % def.display_name)
	var inv := player.inventory
	var shown := {}
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st == null or st.item.has_durability() or st.item.category == ItemDefinition.Category.TOOL:
			continue
		if shown.has(st.item.id) or shown.size() >= 8:
			continue
		shown[st.item.id] = true
		var slot := i
		var b := _choice("%s  ×%d" % [st.item.display_name, inv.count_item(st.item.id)], func() -> void: _give(slot))
		b.icon = st.item.icon
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 28)
	if shown.is_empty():
		_hint.text = "You have nothing suitable to give."
	_choice("Never mind", func() -> void: _show_menu())


func _give(slot: int) -> void:
	var r := civ.give_gift(npc, slot)
	if not r.ok:
		_show_menu(str(r.reason))
		return
	var icon: String = {"loved": "♥", "liked": "♪", "neutral": "·", "disliked": "✖"}.get(str(r.taste), "")
	player.notify_text("%s %s %+d" % [icon, (CivData.npcs[npc] as NPCDefinition).display_name, int(r.points)])
	_show_menu(str(r.line))


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		advance()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k >= KEY_1 and k <= KEY_9:
			var i := k - KEY_1
			if i < _choices.get_child_count():
				var b := _choices.get_child(i) as Button
				if b and not b.disabled:
					if is_typing():
						_finish_line()
					b.pressed.emit()
				get_viewport().set_input_as_handled()
