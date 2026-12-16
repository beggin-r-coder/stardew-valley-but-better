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
	if OS.is_debug_build(): _frontier_controls(v)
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

var world_readout: Label
var timer := 0.0
var debug_run := 0

func _frontier_controls(parent: VBoxContainer) -> void:
	_section(parent,"Southreach • world inspector")
	world_readout = UIKit.label("",13,UIKit.TEXT)
	world_readout.custom_minimum_size.x = 325
	world_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(world_readout)
	var coords := LineEdit.new()
	coords.placeholder_text = "Cell x,y  (e.g. -2,2)"
	parent.add_child(coords)
	var picker := OptionButton.new()
	for b in Geography.BIOMES: picker.add_item(b.display_name)
	parent.add_child(picker)
	_buttons(parent,[
		["Go",func() -> void: jump(game.frontier.parse(coords.text))],
		["Biome",func() -> void: seek(picker.selected,false)],
		["Post",func() -> void: seek(picker.selected,true)],
		["Reload",func() -> void: jump(game.frontier.last,true)],
		["Stress / stop",func() -> void: debug_run = 0 if debug_run else 128],
		["Export PNG",export_overview],
	])

func seek(b: int,post: bool) -> void:
	var f: Frontier = game.frontier
	for y in f.geo.width/32:
		for x in range(4,4-f.geo.width/32,-1):
			var c := Vector2i(x,y)
			if f.geo.biome(f.geo.center(c))==b and (not post or f.is_stop(c)):
				jump(c)
				return
	_say("No matching post in this seed")

func jump(c: Vector2i,reload_cell := false) -> void:
	var f: Frontier = game.frontier
	if not OS.is_debug_build() or not f.geo.valid(c) or game.systems.underground or game.systems.civ.area!="": return
	if reload_cell and f.live.has(c):
		f.capture(f.live[c])
		f.live[c].free()
		f.pending.erase(c)
		f.live.erase(c)
	f.ensure(c)
	game.systems._teleport(f.geo.at(f.geo.center(c))+Vector3.UP*0.35)

func _process(delta: float) -> void:
	if not world_readout or not _panel.visible: return
	timer+=delta
	if timer<0.33: return
	timer=0
	var f: Frontier = game.frontier
	if not f: return
	if debug_run>0:
		debug_run-=1
		jump(Vector2i(-(debug_run%10),debug_run%16))
	var b := f.current
	var p: Vector3 = game.player.position
	var counts := [0,0,0]
	for node in f.live.values():
		for child in node.get_children():
			if child is ResourceNode: counts[0]+=1
			if child is EncounterZone: counts[1]+=1
			if child is RewardCache: counts[2]+=1
	var climate := "%s  %d°C  %d%% moisture"%[Geography.BIOMES[b].display_name,Geography.BIOMES[b].temperature.dot(Vector2(0.5,0.5)),Geography.BIOMES[b].moisture.dot(Vector2(0.5,0.5))] if b>=0 else "Hub"
	world_readout.text = ("%s  Seed %d  Cell %s  XYZ %s
%s
Live %d • Jobs %d • Staged %d • Peak %.2f ms
%d resources / %d zones / %d relics
Reserved %s • Deltas %d • Packed regions %d"%[
		f.world_name,f.geo.world_seed,f.key(f.last),p.snapped(Vector3.ONE*0.1),climate,f.live.size(),f.jobs.size(),f.pending.size(),f.peak_stage_us/1000.0,
		counts[0],counts[1],counts[2],str(f.reserved(p)),f.deltas.size(),f.packed.size()])

func export_overview() -> void:
	var f: Frontier = game.frontier
	var g := f.geo
	var image := Image.create(512,512,false,Image.FORMAT_RGBA8)
	for y in 512:
		for x in 512:
			var p := Vector2(144-g.width,38)+Vector2(x,y)*(g.width/512.0)
			var c := g.cell(Vector3(p.x,0,p.y))
			var color: Color = Geography.BIOMES[g.biome(p)].ground
			if g.lane(p.x)<2 or g.lane(p.y-54)<2: color=Color.BISQUE
			if g.height(p.x,p.y)<-0.22: color=Color.DEEP_SKY_BLUE
			if f.is_stop(c) and g.center(c).distance_to(p)<8: color=Color.GOLD
			if f.live.has(c) and (int(p.x+16)%32==0 or int(p.y-38)%32==0): color=Color.WHITE
			image.set_pixel(x,y,color)
	_say("user://southreach.png" if image.save_png("user://southreach.png")==OK else "Export failed")
