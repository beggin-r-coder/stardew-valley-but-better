class_name CivHUD
extends Control
## Phase 4 HUD layer (inside the HUD's root): gold and current location under the
## key hints at the top right, and the tracked quest with its objective checkboxes
## on the right edge (tap it to open the journal). Updates on Civilization.changed.

signal tracker_pressed

var civ: Civilization
var player: Player
var _gold: Label
var _loc: Label
var _tracker: PanelContainer
var _t_title: Label
var _t_lines: VBoxContainer
var _dirty := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := VBoxContainer.new()
	top.name = "GoldBox"
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top.offset_left = -320
	top.offset_right = -22
	top.offset_top = 44
	top.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(top)
	_gold = UIKit.label("", 20, UIKit.GOLD, true)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_gold)
	_loc = UIKit.label("", 13, UIKit.TEXT, true)
	_loc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_loc)
	_tracker = PanelContainer.new()
	var st := UIKit.panel_style(false, 6, 1)
	st.bg_color = Color(0.08, 0.065, 0.06, 0.72)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	_tracker.add_theme_stylebox_override("panel", st)
	_tracker.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_tracker.offset_left = -300
	_tracker.offset_right = -22
	_tracker.offset_top = 104
	_tracker.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tracker.mouse_filter = Control.MOUSE_FILTER_STOP
	_tracker.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			tracker_pressed.emit())
	add_child(_tracker)
	var tv := VBoxContainer.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_theme_constant_override("separation", 3)
	_tracker.add_child(tv)
	_t_title = UIKit.label("", 15, UIKit.GOLD, true)
	_t_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_t_title.custom_minimum_size.x = 250
	tv.add_child(_t_title)
	_t_lines = VBoxContainer.new()
	_t_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t_lines.add_theme_constant_override("separation", 1)
	tv.add_child(_t_lines)


func bind(p_civ: Civilization, p_player: Player) -> void:
	civ = p_civ
	player = p_player
	civ.changed.connect(func() -> void: _dirty = true)
	player.inventory.changed.connect(func() -> void: _dirty = true)
	_dirty = true


func blocks_point(p: Vector2) -> bool:
	return visible and _tracker.visible and _tracker.get_global_rect().has_point(p)


func _process(_d: float) -> void:
	if civ and civ.systems.game.get("frontier"):
		var f: Frontier = civ.systems.game.frontier
		_tracker.offset_top = 236 if f.current>=0 and not civ.systems.underground else 104
	if _dirty and civ:
		_dirty = false
		_refresh()


func _refresh() -> void:
	_gold.text = CivUI.gold_text(civ.wallet.gold)
	_loc.text = civ.location_name()
	var q := civ.quests
	var id := q.tracked
	if id == &"" or not q.is_active(id):
		var act := q.active_ids()
		id = act[0] if not act.is_empty() else &""
	_tracker.visible = id != &""
	CivUI.clear(_t_lines)
	if id == &"":
		return
	var qd: QuestDefinition = CivData.quests[id]
	_t_title.text = qd.title
	for i in qd.objectives.size():
		var o: Dictionary = qd.objectives[i]
		var need := qd.objective_count(i)
		var have := q.progress_of(id, i, player.inventory)
		var cnt := " (%d/%d)" % [have, need] if need > 1 else ""
		var l := UIKit.label("%s %s%s" % ["☑" if have >= need else "☐", str(o.get("text", o.type)), cnt], 12,
			UIKit.GOOD if have >= need else UIKit.TEXT, true)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 250
		_t_lines.add_child(l)
	if q.state(id) == QuestDefinition.State.READY and qd.turn_in != &"":
		var t: NPCDefinition = CivData.npcs.get(qd.turn_in)
		_t_lines.add_child(UIKit.label("→ Return to %s" % (t.display_name if t else "the giver"), 12, UIKit.GOLD, true))
