class_name DebugPanel
extends CanvasLayer
## Developer tools (F3). Only created in debug/development builds - game.gd never
## instantiates it when OS.is_debug_build() is false, so release exports ship without it.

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
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	v.add_child(UIKit.label("Debug Tools (F3)", 18, UIKit.GOLD))
	_section(v, "Inventory")
	_buttons(v, [
		["+Resources", func() -> void: game.debug_give_resources()],
		["+Tools", func() -> void: game.debug_give_tools()],
		["Clear", func() -> void: game.player.inventory.clear(); _say("Inventory cleared")],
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
	_status = UIKit.label("", 13, UIKit.TEXT_DIM)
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
