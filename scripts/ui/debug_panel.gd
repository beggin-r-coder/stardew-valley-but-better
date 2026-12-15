class_name DebugPanel
extends CanvasLayer
## Developer tools (F3). Only created in debug/development builds - game.gd never
## instantiates it in a release export, except a web test build opened with `?debug`.

var game: Node  ## the Game node (scripts/core/game.gd)
var _panel: PanelContainer
var _status: Label
var _ranges := false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = UIKit.panel(true)
	_panel.position = Vector2(12, 90)
	_panel.visible = false
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	scroll.add_child(v)
	v.add_child(UIKit.label("Debug Tools (F3)", 18, UIKit.GOLD))
	_section(v, "Inventory")
	_buttons(v, [
		["+Resources", func() -> void: game.debug_give_resources()],
		["+Tools", func() -> void: game.debug_give_tools()],
		["Clear", func() -> void: game.player.inventory.clear(); _say("Inventory cleared")],
	])
	_section(v, "Combat / AI")
	_buttons(v, [
		["Slime", func() -> void: game.debug_spawn_enemy(&"forest_slime")],
		["Boar", func() -> void: game.debug_spawn_enemy(&"wild_boar")],
		["Spirit", func() -> void: game.debug_spawn_enemy(&"corrupted_spirit")],
		["AI debug", func() -> void:
			Enemy.debug_draw = not Enemy.debug_draw
			_say("AI debug " + ("on" if Enemy.debug_draw else "off"))],
		["Heal", func() -> void:
			if not game.player.is_dead():
				game.player.stats.revive(1.0)
				_say("Healed")],
		["+100 XP", func() -> void: game.player.progression.add_once_xp(100, "debug_%d" % Time.get_ticks_msec(), "debug")],
	])
	_section(v, "Teleport")
	var tp := HFlowContainer.new()
	tp.custom_minimum_size.x = 330
	v.add_child(tp)
	for n in game.teleport_points().keys():
		var name_s: String = n
		var b := _small(name_s)
		b.pressed.connect(func() -> void: game.teleport(name_s); _say("Teleported: " + name_s))
		tp.add_child(b)
	_section(v, "Time of day")
	_buttons(v, [
		["Morning", func() -> void: game.world_time.set_hour(7.0)],
		["Noon", func() -> void: game.world_time.set_hour(13.0)],
		["Sunset", func() -> void: game.world_time.set_hour(19.2)],
		["Night", func() -> void: game.world_time.set_hour(23.0)],
		["Pause", func() -> void:
			game.world_time.paused = not game.world_time.paused
			_say("Time paused" if game.world_time.paused else "Time running")],
	])
	_section(v, "Rendering")
	_buttons(v, [
		["Quality: cycle", func() -> void:
			Settings.set_quality((Settings.quality + 1) % 4)
			_say("Quality: " + Settings.QUALITY_NAMES[Settings.quality])],
		["Perf overlay", func() -> void: Settings.set_value("show_perf_overlay", not Settings.show_perf_overlay)],
		["Static light", func() -> void: Settings.set_value("dynamic_lighting", not Settings.dynamic_lighting)],
	])
	_section(v, "World / Save")
	_buttons(v, [
		["Reset nodes", func() -> void: game.region.reset_state(); _say("Resource nodes reset")],
		["Ranges", func() -> void:
			_ranges = not _ranges
			game.player.detector.set_debug_visible(_ranges)],
		["Save test", func() -> void: _say(game.debug_save_test())],
		["Load", func() -> void: _say(game.load_game())],
	])
	_section(v, "Phase 3: build / farm / fish / production")
	_buttons(v, [
		["+Build mats", func() -> void: _say(game.debug_phase3_grant("build"))],
		["+Seeds", func() -> void: _say(game.debug_phase3_grant("seeds"))],
		["+Fishing", func() -> void: _say(game.debug_phase3_grant("fishing"))],
		["+Ores/fuel", func() -> void: _say(game.debug_phase3_grant("ores"))],
		["Unlock all", func() -> void: _say(game.debug_phase3("unlock"))],
		["Free build", func() -> void: _say(game.debug_phase3("free_build"))],
		["Clear builds", func() -> void: _say(game.debug_phase3("clear_structures"))],
		["+6 h", func() -> void: _say(game.debug_phase3("advance"))],
		["Grow crops", func() -> void: _say(game.debug_phase3("grow"))],
		["Water near", func() -> void: _say(game.debug_phase3("water"))],
		["Weather", func() -> void: _say(game.debug_phase3("weather"))],
		["Force bite", func() -> void: _say(game.debug_phase3("bite"))],
		["Finish queues", func() -> void: _say(game.debug_phase3("queues"))],
		["Reset deposits", func() -> void: _say(game.debug_phase3("deposits"))],
		["Mine in/out", func() -> void: _say(game.debug_phase3("mine"))],
		["Feed", func() -> void: _say(game.debug_phase3("feed"))],
	])
	_section(v, "Phase 4: Willowbrook")
	var c := func(what: String) -> Callable:
		return func() -> void: _say(game.systems.civ.debug(what))
	_buttons(v, [
		["+100 gold", c.call("gold")], ["Rel +50 all", c.call("relationship")], ["Rep +100", c.call("reputation")],
		["Register", c.call("register")], ["Rank +", c.call("rank")], ["Ready quest", c.call("quest_ready")],
		["Reset quests", c.call("quest_reset")], ["Restock", c.call("restock")], ["New board", c.call("contracts")],
		["Next event", c.call("event")], ["+6 h", c.call("time")], ["Schedules", c.call("schedules")],
		["Nav check", c.call("nav")], ["Economy", c.call("economy")], ["Validate", c.call("validate")],
		["Village", c.call("tp_village")], ["Tavern", c.call("tp_tavern")], ["Guild", c.call("tp_guild")],
		["Road sign", c.call("tp_region")], ["NPCs 20", c.call("npc20")], ["NPCs 40", c.call("npc40")],
		["NPCs 12", c.call("npc12")], ["Markers", c.call("markers")],
	])
	_status = UIKit.label("", 13, UIKit.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 330
	v.add_child(_status)


func _section(v: VBoxContainer, t: String) -> void:
	v.add_child(UIKit.label(t, 13, UIKit.TEXT_DIM))


func _small(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(0, 30)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _buttons(v: VBoxContainer, defs: Array) -> void:
	var h := HFlowContainer.new()
	h.custom_minimum_size.x = 330
	for d in defs:
		var b := _small(d[0])
		b.pressed.connect(d[1])
		h.add_child(b)
	v.add_child(h)


func _say(t: String) -> void:
	_status.text = t
	print("[debug] ", t)


func toggle() -> void:
	_panel.visible = not _panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle"):
		toggle()
		get_viewport().set_input_as_handled()
