class_name BoardPanel
extends Control
## Two boards in one panel:
##  * "contracts" - the Adventurers' Guild board: contract rows with objective,
##    reward (gold + guild points), time left; Accept, and below your active
##    contracts with progress, Claim (when finished) and Abandon.
##  * "notice"    - the village noticeboard: today's events, upcoming events, work
##    offered by villagers, and a hint from the rumour mill.
## Keys: E/Enter accept or claim the selected row · Q/Esc back.

signal closed

var civ: Civilization
var player: Player
var kind := "contracts"
var _panel: PanelContainer
var _title: Label
var _sub: Label
var _list: VBoxContainer
var _sel := ""
var _foot: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = UIKit.panel(true)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	_title = UIKit.label("", 22, UIKit.GOLD)
	top.add_child(_title)
	top.add_child(CivUI.expand())
	var x := UIKit.button("✕", 44)
	x.pressed.connect(close)
	top.add_child(x)
	v.add_child(top)
	_sub = UIKit.label("", 14, UIKit.TEXT_DIM)
	v.add_child(_sub)
	var sc: Array = CivUI.scroll(380)
	(sc[0] as ScrollContainer).custom_minimum_size = Vector2(720, 380)
	v.add_child(sc[0])
	_list = sc[1]
	_foot = UIKit.label("", 12, UIKit.TEXT_DIM)
	v.add_child(_foot)
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p_civ: Civilization, p_player: Player) -> void:
	civ = p_civ
	player = p_player
	civ.changed.connect(func() -> void:
		if visible:
			_refresh())


func open(p_kind: String) -> void:
	kind = p_kind
	_sel = ""
	visible = true
	_refresh()
	_center()
	CivUI.pop(_panel)


func close() -> void:
	if not visible:
		return
	visible = false
	Sound.play(&"ui_close")
	closed.emit()


func _center() -> void:
	CivUI.center(_panel)


func _refresh() -> void:
	CivUI.clear(_list)
	if kind == "contracts":
		_fill_contracts()
	else:
		_fill_notice()
	_center.call_deferred()


# ------------------------------------------------------------------ contracts
func _fill_contracts() -> void:
	var g := civ.guild
	_title.text = "Adventurers' Guild — Contracts"
	if not g.registered:
		_sub.text = "Register with Kael (20 gold) to take contracts."
	else:
		var nxt := g.points_to_next()
		_sub.text = "Rank: %s  ·  %d points%s  ·  Holding %d / %d" % [g.rank_name(), g.points,
			"  (%d to next rank)" % nxt if nxt > 0 else "", g.active().size(), int(g.cfg.get("max_active", 3))]
	_foot.text = "E Accept / Claim · Q Back"
	_weekly_row()
	_list.add_child(UIKit.label("Your contracts", 15, UIKit.GOLD))
	var act := g.active()
	if act.is_empty():
		_list.add_child(UIKit.label("  None. Take one from the board below.", 13, UIKit.TEXT_DIM))
	for c in act:
		var cd: Dictionary = c
		var ready := g.is_ready(cd, player.inventory)
		var prog := player.inventory.count_item(StringName(str(cd.target))) if str(cd.type) == "deliver" else int(cd.progress)
		_contract_row(cd, "%d / %d" % [mini(prog, int(cd.count)), int(cd.count)],
			"Claim" if ready else "Abandon", ready, func() -> void:
				if ready:
					_claim(str(cd.id))
				else:
					g.abandon(str(cd.id))
					player.notify_text("Contract abandoned (-%d guild points)" % int(g.cfg.get("abandon_penalty_points", 5)), true))
	_list.add_child(CivUI.hsep(6))
	_list.add_child(UIKit.label("On the board", 15, UIKit.GOLD))
	var board := g.board()
	if board.is_empty():
		_list.add_child(UIKit.label("  The board is empty. New contracts are posted each morning.", 13, UIKit.TEXT_DIM))
	for c in board:
		var cd2: Dictionary = c
		_contract_row(cd2, "", "Accept", g.registered, func() -> void:
			var why := g.accept(str(cd2.id))
			if why != "":
				player.notify_text(why, true)
				Sound.play(&"ui_error")
			else:
				player.notify_text("Contract accepted: %s" % cd2.title)
				Sound.play(&"ui_click"))


func _contract_row(c: Dictionary, progress: String, action: String, enabled: bool, cb: Callable) -> void:
	var p := PanelContainer.new()
	var st := UIKit.panel_style(false, 5, 1)
	st.bg_color = Color(0.16, 0.13, 0.11, 0.95)
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := "%s%s" % ["⚔ " if bool(c.get("combat", false)) else "", c.title]
	tv.add_child(UIKit.label(head, 16, UIKit.TEXT))
	var left := maxf(float(c.expires_h) - civ.now(), 0.0)
	var obj := "%s ×%d" % [str(c.type).capitalize(), int(c.count)]
	tv.add_child(UIKit.label("%s  ·  %s  ·  %s left" % [obj, progress if progress != "" else "new",
		_hours_text(left)], 12, UIKit.TEXT_DIM))
	h.add_child(tv)
	var rv := VBoxContainer.new()
	rv.add_child(UIKit.label("Reward", 11, UIKit.TEXT_DIM))
	rv.add_child(UIKit.label("%s  +%d Guild" % [CivUI.gold_text(int(c.gold)), int(c.points)], 15, UIKit.GOLD))
	h.add_child(rv)
	var b := UIKit.button(action, 110)
	b.custom_minimum_size = Vector2(110, 48)
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.pressed.connect(func() -> void: _sel = str(c.id))
	h.add_child(b)
	p.set_meta(&"button", b)
	_list.add_child(p)


## This week's commission: always tracked once registered, several parts.
func _weekly_row() -> void:
	var w := civ.guild.weekly
	if w.is_empty():
		return
	_list.add_child(UIKit.label("Weekly commission", 15, UIKit.GOLD))
	var p := PanelContainer.new()
	var st := UIKit.panel_style(false, 5, 1)
	st.bg_color = Color(0.2, 0.16, 0.1, 0.95)
	st.border_color = UIKit.GOLD
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := int(w.state)
	var left := maxf(float(w.get("expires_h", 0.0)) - civ.now(), 0.0)
	var tail := "claimed" if state == GuildService.CState.CLAIMED else "%s left" % _hours_text(left)
	tv.add_child(UIKit.label("%s%s  ·  %s" % ["⚔ " if bool(w.get("combat", false)) else "", w.title, tail], 16, UIKit.TEXT))
	for part in w.parts:
		var done := int(part.progress) >= int(part.count)
		tv.add_child(UIKit.label("%s %s  %d / %d" % ["✓" if done else "·", part.label, int(part.progress), int(part.count)],
			12, UIKit.GOOD if done else UIKit.TEXT_DIM))
	if not civ.guild.registered:
		tv.add_child(UIKit.label("Register with the guild to take part.", 12, UIKit.BAD))
	h.add_child(tv)
	var rv := VBoxContainer.new()
	rv.add_child(UIKit.label("Reward", 11, UIKit.TEXT_DIM))
	var reward := "%s  +%d Guild" % [CivUI.gold_text(int(w.gold)), int(w.points)]
	for e in w.get("items", []):
		var it := Registry.get_item(StringName(str(e[0])))
		reward += "\n%s ×%d" % [it.display_name if it else str(e[0]), int(e[1])]
	rv.add_child(UIKit.label(reward, 14, UIKit.GOLD))
	h.add_child(rv)
	var b := UIKit.button("Claim", 110)
	b.custom_minimum_size = Vector2(110, 48)
	b.disabled = state != GuildService.CState.READY
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		var r := civ.claim_weekly()
		if r.ok:
			player.notify_text("Commission complete: " + ", ".join(r.lines))
			Sound.play(&"level_up")
		else:
			player.notify_text(str(r.reason), true))
	h.add_child(b)
	_list.add_child(p)
	_list.add_child(CivUI.hsep(6))


static func _hours_text(h: float) -> String:
	if h >= 24.0:
		return "%dd %dh" % [int(h / 24.0), int(fmod(h, 24.0))]
	return "%dh" % int(ceil(h))


func _claim(cid: String) -> void:
	var r := civ.claim_contract(cid)
	if r.ok:
		player.notify_text("Contract complete: +%d gold, +%d guild points" % [int(r.gold), int(r.points)])
		Sound.play(&"discovery")
	else:
		player.notify_text(str(r.reason), true)


# ------------------------------------------------------------------ notice
func _fill_notice() -> void:
	_title.text = "Willowbrook Noticeboard"
	_sub.text = "Reputation: %s" % civ.reputation.tier_name(Civilization.SETTLEMENT)
	_foot.text = "Q Back"
	_list.add_child(UIKit.label("Today", 15, UIKit.GOLD))
	if civ.events.active.is_empty():
		_list.add_child(UIKit.label("  A quiet day in the village.", 13, UIKit.TEXT_DIM))
	for id in civ.events.active:
		var ev: SettlementEventDefinition = CivData.events[id]
		_text_row(ev.display_name, ev.description)
	_list.add_child(UIKit.label("Coming up", 15, UIKit.GOLD))
	var day := civ.world_day()
	var any := false
	for d in range(day + 1, day + 8):
		for id in CivData.events:
			var ev2: SettlementEventDefinition = CivData.events[id]
			if ev2.trigger.has("every_days") and ev2.scheduled_on(d, "clear"):
				_text_row("Day %d — %s" % [d, ev2.display_name], ev2.description)
				any = true
	if not any:
		_list.add_child(UIKit.label("  Nothing announced.", 13, UIKit.TEXT_DIM))
	_list.add_child(UIKit.label("Help wanted", 15, UIKit.GOLD))
	var offers := 0
	for qid in CivData.quests:
		if civ.quests.state(qid) == QuestDefinition.State.AVAILABLE:
			var q: QuestDefinition = CivData.quests[qid]
			var giver: NPCDefinition = CivData.npcs.get(q.giver)
			_text_row(q.title, "%s — ask %s." % [q.summary, giver.full_name() if giver else "around"])
			offers += 1
	if offers == 0:
		_list.add_child(UIKit.label("  No requests posted right now.", 13, UIKit.TEXT_DIM))
	_list.add_child(UIKit.label("Overheard", 15, UIKit.GOLD))
	_list.add_child(UIKit.label("  Lyra at the tavern sells news for a few coins.", 13, UIKit.TEXT_DIM))


func _text_row(title: String, body: String) -> void:
	var v := VBoxContainer.new()
	v.add_child(UIKit.label("  " + title, 15, UIKit.TEXT))
	var b := UIKit.label("    " + body, 12, UIKit.TEXT_DIM)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = 680
	v.add_child(b)
	_list.add_child(v)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or (event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_Q):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		# act on the first enabled button (the most relevant row: claims are listed first)
		for p in _list.get_children():
			if p.has_meta(&"button"):
				var b: Button = p.get_meta(&"button")
				if not b.disabled and b.text != "Abandon":  # E never abandons
					b.pressed.emit()
					break
		get_viewport().set_input_as_handled()
