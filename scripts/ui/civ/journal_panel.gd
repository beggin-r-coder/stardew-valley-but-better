class_name JournalPanel
extends Control
## The journal (L) and map (M):
##   Quests     - active quests (track / abandon), objectives with live progress,
##                rewards, completed list; optional quest-marker setting
##   Rumours    - everything heard, in order
##   People     - villagers met: relationship tier, points, where they are now
##   Willowbrook- reputation tier and progress, guild rank, today's events
##   Map        - the Verdant Wilds (discovered places, rumoured places, you) or
##                Willowbrook's streets while you are in the village

signal closed

const TABS := ["Quests", "Collection", "Rumours", "People", "Willowbrook", "Map", "Atlas"]

var civ: Civilization
var player: Player
var tab := "Quests"
var collection_cat := "creatures"
var _panel: PanelContainer
var _tabs: HBoxContainer
var _body: HBoxContainer
var _sel_quest: StringName = &""
var frontier: Frontier
var _map: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = UIKit.panel(true)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(UIKit.label("Journal", 22, UIKit.GOLD))
	top.add_child(CivUI.hsep(16))
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	top.add_child(_tabs)
	top.add_child(CivUI.expand())
	var x := UIKit.button("✕", 44)
	x.pressed.connect(close)
	top.add_child(x)
	v.add_child(top)
	for t in TABS:
		var b := UIKit.button(t, 100)
		b.custom_minimum_size = Vector2(108, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta(&"tab", t)
		b.pressed.connect(func() -> void: _set_tab(t))
		_tabs.add_child(b)
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 14)
	_body.custom_minimum_size = Vector2(860, 440)
	v.add_child(_body)
	v.add_child(UIKit.label("L Journal · M Map · Tab/Esc Close", 12, UIKit.TEXT_DIM))
	visible = false
	get_viewport().size_changed.connect(_center)


func bind(p_civ: Civilization, p_player: Player) -> void:
	civ = p_civ
	player = p_player


func open(p_tab := "Quests") -> void:
	visible = true
	_sel_quest = civ.quests.tracked
	if p_tab=="Map" and frontier and frontier.current>=0: p_tab="Atlas"
	_set_tab(p_tab)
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


func _set_tab(t: String) -> void:
	tab = t
	for b in _tabs.get_children():
		(b as Button).add_theme_color_override("font_color", UIKit.GOLD if b.get_meta(&"tab") == t else UIKit.TEXT)
	_refresh()


func _refresh() -> void:
	CivUI.clear(_body)
	match tab:
		"Quests":
			_quests()
		"Collection":
			_collection()
		"Rumours":
			_rumours()
		"People":
			_people()
		"Willowbrook":
			_settlement()
		"Atlas":
			var chart := TrailMap.new()
			chart.frontier = frontier
			chart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chart.custom_minimum_size = Vector2(430,430)
			_body.add_child(chart)
			var list := _column(375)
			_para(list,"%s • %d m • Seed %d"%[frontier.world_name,frontier.geo.width,frontier.geo.world_seed],16,UIKit.GOLD,350)
			var tools := HBoxContainer.new()
			list.add_child(tools)
			for label in ["−","+","Center","Clear pin"]:
				var btn := UIKit.button(label,85 if label.length()>1 else 54)
				tools.add_child(btn)
				btn.pressed.connect(func() -> void:
					if label=="−": chart.magnify(0.5)
					elif label=="+": chart.magnify(2)
					elif label=="Center": chart.center_player()
					else:
						frontier.pin = Frontier.NONE
						chart.queue_redraw())
			chart.info = _para(list,"Drag to pan. Tap to pin. Gold marks posts, pink marks relics, ! marks surveys.",14,UIKit.TEXT,345)
			_para(list,"Petal Trail  %d/3  •  %s"%[frontier.petals.count(),frontier.petals.hint()],14,Color("ffafbf"),345)
			var trip := Frontier.route(frontier.game.world_time.hour)
			_para(list,"Caravan • Greenwatch 07–11 → Rimehold 15–19 → Greenwatch",13,UIKit.GOLD,345)
			_para(list,"Now at z %d • Black dots mark cavern ladders."%trip.z,13,UIKit.TEXT,345)
			for id in ["home"]+frontier.stops.keys():
				var c := Frontier.NONE if id=="home" else frontier.parse(id)
				var label := "Adventurer’s Clearing" if id=="home" else "%s   (%s)"%[Frontier.NAMES[int(frontier.stops[id])],id]
				var button := UIKit.button(label,315)
				button.pressed.connect(func() -> void:
					if frontier.travel(c): close()
					else: button.text = "Travel requires a safe, idle surface stop")
				list.add_child(button)
		"Map":
			_map_tab()
	_center.call_deferred()


func _column(w: float) -> VBoxContainer:
	var sc: Array = CivUI.scroll(430)
	(sc[0] as ScrollContainer).custom_minimum_size = Vector2(w, 430)
	_body.add_child(sc[0])
	return sc[1]


func _para(parent: Control, text: String, size := 14, color := UIKit.TEXT, w := 480.0) -> Label:
	var l := UIKit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = w
	parent.add_child(l)
	return l


# ------------------------------------------------------------------ quests
func _quests() -> void:
	var q := civ.quests
	var left := _column(320)
	left.add_child(UIKit.label("Active", 15, UIKit.GOLD))
	var act := q.active_ids()
	if _sel_quest == &"" or not CivData.quests.has(_sel_quest):
		_sel_quest = act[0] if not act.is_empty() else &""
	for id in act:
		var qd: QuestDefinition = CivData.quests[id]
		var ready := q.state(id) == QuestDefinition.State.READY
		var b := CivUI.row_button("%s%s%s" % ["◆ " if q.tracked == id else "", qd.title, "  ✔" if ready else ""], 42)
		b.toggle_mode = true
		b.button_pressed = id == _sel_quest
		var qid: StringName = id
		b.pressed.connect(func() -> void:
			_sel_quest = qid
			_refresh())
		left.add_child(b)
	if act.is_empty():
		left.add_child(UIKit.label("  No active quests.", 13, UIKit.TEXT_DIM))
	left.add_child(UIKit.label("Completed", 15, UIKit.GOLD))
	var done := 0
	for id in CivData.quests:
		if q.state(id) == QuestDefinition.State.COMPLETED:
			left.add_child(UIKit.label("  ✔ " + (CivData.quests[id] as QuestDefinition).title, 13, UIKit.TEXT_DIM))
			done += 1
	if done == 0:
		left.add_child(UIKit.label("  None yet.", 13, UIKit.TEXT_DIM))
	var mk := CheckButton.new()
	mk.text = "Quest markers over villagers"
	mk.button_pressed = civ.show_markers
	mk.focus_mode = Control.FOCUS_NONE
	mk.toggled.connect(func(on: bool) -> void:
		civ.show_markers = on
		civ.changed.emit())
	left.add_child(mk)
	var right := _column(510)
	if _sel_quest == &"":
		_para(right, "Villagers with a gold \"!\" over their heads have work for you. Talk to them, or check the noticeboard in the square.", 14, UIKit.TEXT_DIM)
		return
	var qd2: QuestDefinition = CivData.quests[_sel_quest]
	right.add_child(UIKit.label(qd2.title, 20, UIKit.GOLD))
	var giver: NPCDefinition = CivData.npcs.get(qd2.giver)
	right.add_child(UIKit.label("%s  ·  %s" % [qd2.category.capitalize(), QuestDefinition.STATE_NAMES[q.state(_sel_quest)]], 12, UIKit.TEXT_DIM))
	_para(right, qd2.description if qd2.description != "" else qd2.summary)
	right.add_child(UIKit.label("Objectives", 15, UIKit.GOLD))
	for i in qd2.objectives.size():
		var o: Dictionary = qd2.objectives[i]
		var need := qd2.objective_count(i)
		var have := q.progress_of(_sel_quest, i, player.inventory)
		var box := "☑" if have >= need else "☐"
		var cnt := "  %d/%d" % [have, need] if need > 1 else ""
		_para(right, "%s %s%s" % [box, str(o.get("text", o.type)), cnt], 14, UIKit.GOOD if have >= need else UIKit.TEXT)
	var turn: NPCDefinition = CivData.npcs.get(qd2.turn_in)
	if turn:
		_para(right, "Return to %s." % turn.full_name(), 13, UIKit.TEXT_DIM)
	elif giver:
		_para(right, "Given by %s." % giver.full_name(), 13, UIKit.TEXT_DIM)
	right.add_child(UIKit.label("Rewards", 15, UIKit.GOLD))
	_para(right, _reward_text(qd2.rewards), 13, UIKit.TEXT)
	if q.is_active(_sel_quest):
		var row := HBoxContainer.new()
		var tb := UIKit.button("Untrack" if q.tracked == _sel_quest else "Track", 130)
		tb.pressed.connect(func() -> void:
			q.tracked = &"" if q.tracked == _sel_quest else _sel_quest
			civ.changed.emit()
			_refresh())
		row.add_child(tb)
		var ab := UIKit.button("Abandon", 130)
		ab.pressed.connect(func() -> void:
			civ.abandon_quest(_sel_quest)
			player.notify_text("Quest abandoned. You can take it again from %s." % (giver.display_name if giver else "the giver"), true)
			_sel_quest = &""
			_refresh())
		row.add_child(ab)
		right.add_child(row)


static func _reward_text(r: Dictionary) -> String:
	var parts := PackedStringArray()
	if r.has("gold"):
		parts.append(CivUI.gold_text(int(r.gold)))
	if r.has("xp"):
		parts.append("%d XP" % int(r.xp))
	for e in r.get("items", []):
		var it := Registry.get_item(StringName(str(e[0])))
		parts.append("%s ×%d" % [it.display_name if it else str(e[0]), int(e[1])])
	if r.has("reputation"):
		parts.append("+%d reputation" % int(r.reputation))
	if r.has("guild_points"):
		parts.append("+%d guild points" % int(r.guild_points))
	if r.has("unlock_blueprint"):
		parts.append("Blueprint")
	if r.has("rumor"):
		parts.append("A rumour")
	return "  ·  ".join(parts) if not parts.is_empty() else "—"


# ------------------------------------------------------------------ collection
func _collection() -> void:
	var book := civ.collection
	var left := _column(310)
	var all := 0
	var have := 0
	for c in CollectionLog.CATEGORIES:
		all += book.total(c)
		have += book.count(c)
	_para(left, "Collected %d of %d" % [have, all], 16, UIKit.GOLD, 290)
	for c in CollectionLog.CATEGORIES:
		var b := CivUI.row_button("%s   %d / %d" % [CollectionLog.TITLES[c], book.count(c), book.total(c)], 44)
		b.custom_minimum_size.x = 290
		b.add_theme_color_override("font_color", UIKit.GOLD if c == collection_cat else UIKit.TEXT)
		b.pressed.connect(func() -> void:
			collection_cat = c
			_refresh())
		left.add_child(b)
		left.add_child(_bar(book.fraction(c), 290, UIKit.GOOD if book.fraction(c) >= 1.0 else UIKit.GOLD))
		var goal := book.next_goal(c)
		if goal.is_empty():
			_para(left, "Complete. Every reward claimed.", 12, UIKit.GOOD, 290)
		else:
			_para(left, "At %d: %s" % [goal[0], CollectionLog.describe_reward(goal[1])], 12, UIKit.TEXT_DIM, 290)
	var right := _column(520)
	var cat := collection_cat
	_para(right, "%s  •  %d%%" % [CollectionLog.TITLES[cat], int(book.fraction(cat) * 100.0)], 18, UIKit.GOLD, 500)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	right.add_child(grid)
	for pair in book.catalog[cat]:
		var got := book.has(cat, pair[0])
		var h := HBoxContainer.new()
		h.custom_minimum_size.x = 240
		h.add_theme_constant_override("separation", 6)
		if cat in ["items", "fish"]:
			var tr := TextureRect.new()
			tr.custom_minimum_size = Vector2(24, 24)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var it := Registry.get_item(StringName(pair[0]))
			tr.texture = it.icon if it else null
			tr.modulate = Color.WHITE if got else Color(0, 0, 0, 0.55)
			h.add_child(tr)
		h.add_child(UIKit.label(str(pair[1]) if got else "???", 14, UIKit.TEXT if got else UIKit.TEXT_DIM))
		grid.add_child(h)


func _bar(frac: float, w: float, color: Color) -> Control:
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.45)
	back.custom_minimum_size = Vector2(w, 8)
	var fill := ColorRect.new()
	fill.color = color
	fill.size = Vector2(w * clampf(frac, 0.0, 1.0), 8)
	back.add_child(fill)
	return back


# ------------------------------------------------------------------ rumours
func _rumours() -> void:
	var col := _column(840)
	if civ.rumors.known.is_empty():
		_para(col, "You haven't heard any rumours yet. Lyra at The Mossy Tankard trades news for a few coins.", 14, UIKit.TEXT_DIM, 800)
		return
	for id in civ.rumors.known:
		_para(col, "❝ %s ❞" % civ.rumors.text_of(str(id)), 14, UIKit.TEXT, 800)


# ------------------------------------------------------------------ people
func _people() -> void:
	var col := _column(840)
	var met := 0
	for id in CivData.npcs:
		var def: NPCDefinition = CivData.npcs[id]
		if civ.relationships.first_meeting(id):
			continue
		met += 1
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.add_child(CivUI.portrait(def, 56))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UIKit.label("%s — %s" % [def.display_name, def.title], 16, UIKit.TEXT))
		var pts := civ.relationships.get_points(id)
		var th: Array = civ.relationships.thresholds()
		var t := civ.relationships.tier(id)
		var nxt := " (%d to next)" % (int(th[t + 1]) - pts) if t + 1 < th.size() else ""
		v.add_child(UIKit.label("%s  ·  %d points%s" % [civ.relationships.tier_name(id), pts, nxt], 12, UIKit.GOLD))
		v.add_child(UIKit.label(civ.npcs.whereabouts(id), 12, UIKit.TEXT_DIM))
		h.add_child(v)
		col.add_child(h)
	if met == 0:
		_para(col, "You haven't met anyone yet. Willowbrook lies along the eastern path past the ruins.", 14, UIKit.TEXT_DIM, 800)


# ------------------------------------------------------------------ settlement
func _settlement() -> void:
	var col := _column(840)
	var s := civ.settlement()
	col.add_child(UIKit.label(s.display_name, 20, UIKit.GOLD))
	_para(col, s.description, 13, UIKit.TEXT_DIM, 800)
	var pr := civ.reputation.tier_progress(Civilization.SETTLEMENT)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(420, 14)
	bar.max_value = maxi(pr.y, 1)
	bar.value = pr.x
	col.add_child(UIKit.label("Reputation: %s  (%d points)" % [civ.reputation.tier_name(Civilization.SETTLEMENT),
		civ.reputation.get_points(Civilization.SETTLEMENT)], 15, UIKit.TEXT))
	col.add_child(bar)
	col.add_child(CivUI.hsep(6))
	var g := civ.guild
	col.add_child(UIKit.label("Adventurers' Guild: %s" % (g.rank_name() + " (%d points)" % g.points if g.registered else "not registered"), 15, UIKit.TEXT))
	col.add_child(UIKit.label("Gold: %s" % CivUI.gold_text(civ.wallet.gold), 15, UIKit.GOLD))
	col.add_child(CivUI.hsep(6))
	col.add_child(UIKit.label("Events today", 15, UIKit.GOLD))
	if civ.events.active.is_empty():
		col.add_child(UIKit.label("  None", 13, UIKit.TEXT_DIM))
	for id in civ.events.active:
		var ev: SettlementEventDefinition = CivData.events[id]
		_para(col, "  %s — %s" % [ev.display_name, ev.description], 13, UIKit.TEXT, 800)
	if not civ.blueprints.is_empty():
		col.add_child(UIKit.label("Blueprints", 15, UIKit.GOLD))
		for b in civ.blueprints:
			var bd := Registry.get_buildable(StringName(str(b)))
			col.add_child(UIKit.label("  " + (bd.display_name if bd else str(b)), 13, UIKit.TEXT))


# ------------------------------------------------------------------ map
func _map_tab() -> void:
	_map = Control.new()
	_map.custom_minimum_size = Vector2(840, 430)
	_map.draw.connect(_draw_map)
	_body.add_child(_map)


func _draw_map() -> void:
	var r := Rect2(Vector2.ZERO, _map.size)
	_map.draw_rect(r, Color(0.2, 0.26, 0.16))
	_map.draw_rect(r, UIKit.BORDER, false, 2.0)
	var font := ThemeDB.fallback_font
	if civ.area != "":
		_draw_village(r, font)
	else:
		_draw_region(r, font)


func _draw_region(r: Rect2, font: Font) -> void:
	var world := Rect2(-40, -38, 86, 76)
	var to_px := func(p: Vector3) -> Vector2:
		return r.position + Vector2((p.x - world.position.x) / world.size.x * r.size.x, (p.z - world.position.y) / world.size.y * r.size.y)
	# river (runs north-south near x = 12)
	_map.draw_line(to_px.call(Vector3(9, 0, -38)), to_px.call(Vector3(14, 0, 38)), Color(0.3, 0.5, 0.75), 10.0)
	var known := 0
	for n in get_tree().get_nodes_in_group(&"discoveries"):
		var d := n as DiscoveryArea
		var id := d.persistent_id.trim_prefix("discover_")
		var p: Vector2 = to_px.call(d.global_position)
		if d.is_discovered:
			known += 1
			_map.draw_circle(p, 6, UIKit.GOLD)
			_map.draw_string(font, p + Vector2(9, 5), d.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT)
		elif civ.rumors.revealed.has(id):
			_map.draw_string(font, p + Vector2(-5, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.5))
	var mine: Vector3 = civ.systems.surface.mine_entrance_pos
	if mine != Vector3.INF and (civ.quests.discovered.has(&"old_mine") or civ.rumors.revealed.has("old_mine")):
		var mp: Vector2 = to_px.call(mine)
		_map.draw_rect(Rect2(mp - Vector2(5, 5), Vector2(10, 10)), Color(0.55, 0.45, 0.4))
		_map.draw_string(font, mp + Vector2(9, 5), "Old Mine", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT)
	if civ.region_sign:
		var wp: Vector2 = to_px.call(civ.region_sign.global_position)
		_map.draw_string(font, wp + Vector2(-8, 6), "⌂", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UIKit.GOLD)
		_map.draw_string(font, wp + Vector2(12, 5), "Willowbrook" if civ.visited else "Road east", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT)
	_map.draw_string(font,Vector2(365,414),"↓ Southreach • Atlas",HORIZONTAL_ALIGNMENT_LEFT,-1,15,UIKit.GOLD)
	if not civ.systems.underground and world.has_point(Vector2(player.position.x,player.position.z)):
		var pp: Vector2 = to_px.call(player.global_position)
		_map.draw_circle(pp, 7, Color(0.95, 0.3, 0.25))
		_map.draw_circle(pp, 3, Color.WHITE)
	_map.draw_string(font, r.position + Vector2(12, r.size.y - 12), "The Verdant Wilds · %d places discovered" % known,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT_DIM)


func _draw_village(r: Rect2, font: Font) -> void:
	var v := civ.village
	var o := v.origin
	var s: Vector2 = v.areas.village.size
	var world := Rect2(-10, -2, s.x + 12, s.y + 6)
	var to_px := func(x: float, z: float) -> Vector2:
		return r.position + Vector2((x - world.position.x) / world.size.x * r.size.x, (z - world.position.y) / world.size.y * r.size.y)
	var rz := float(v.data.get("river_z", 58.0))
	var a: Vector2 = to_px.call(world.position.x, rz)
	var b: Vector2 = to_px.call(world.end.x, rz + VillageArea.RIVER_W)
	_map.draw_rect(Rect2(a, b - a), Color(0.3, 0.5, 0.75))
	for lane in v.data.get("lanes", []):
		var pts: Array = lane.pts
		for i in pts.size() - 1:
			_map.draw_line(to_px.call(float(pts[i][0]), float(pts[i][1])), to_px.call(float(pts[i + 1][0]), float(pts[i + 1][1])),
				Color(0.55, 0.5, 0.45), 6.0)
	for bd in v.data.get("buildings", []):
		var rc: Array = bd.rect
		var p0: Vector2 = to_px.call(float(rc[0]), float(rc[1]))
		var p1: Vector2 = to_px.call(float(rc[0]) + float(rc[2]), float(rc[1]) + float(rc[3]))
		var col := Color(0.55, 0.3, 0.22) if str(bd.get("interior", "")) != "" else Color(0.42, 0.33, 0.28)
		_map.draw_rect(Rect2(p0, p1 - p0), col)
		var label := str(bd.get("sign", ""))
		if label != "":
			_map.draw_string(font, p0 + Vector2(3, 14), label, HORIZONTAL_ALIGNMENT_LEFT, p1.x - p0.x, 12, Color(1, 0.95, 0.85))
	var here := player.global_position
	if civ.area == "village":
		var pp: Vector2 = to_px.call(here.x - o.x, here.z - o.z)
		_map.draw_circle(pp, 7, Color(0.95, 0.3, 0.25))
		_map.draw_circle(pp, 3, Color.WHITE)
	for id in CivData.npcs:
		if civ.npcs.npc_area(id) == "village" and not bool(civ.npcs.states[id].hidden):
			var np: Vector3 = civ.npcs.npc_position(id)
			_map.draw_circle(to_px.call(np.x - o.x, np.z - o.z), 3.5, Color(0.95, 0.85, 0.5))
	_map.draw_string(font, r.position + Vector2(12, r.size.y - 12), "Willowbrook · you are here (red)",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT_DIM)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("inventory") \
			or (event.is_action_pressed("journal") and tab != "Map") or (event.is_action_pressed("map") and tab in ["Map","Atlas"]):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map"):
		_set_tab("Atlas" if frontier and frontier.current>=0 else "Map")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal"):
		_set_tab("Quests")
		get_viewport().set_input_as_handled()
