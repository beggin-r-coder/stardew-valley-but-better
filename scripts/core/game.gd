class_name Game
extends Node
## Top-level game flow: main menu over the live world -> playing <-> paused.
## Owns the save/load orchestration, UI wiring and world-level events
## (stations, readable signs, placing objects). Gameplay systems themselves live in
## their own components; this script only connects them.

enum Mode { MENU, PLAYING, PAUSED }

const AUTOSAVE_SECONDS := 90.0
const MUSIC := "res://assets/audio/music/verdant_theme.wav"
const MENU_PAN_SECONDS := 16.0

@onready var world: Node3D = $World
@onready var region: WorldRegion = $World/Region
@onready var player: Player = $World/Player
@onready var game_camera: GameCamera = $World/GameCamera
@onready var world_time: WorldTime = $World/WorldTime
@onready var day_night: DayNightController = $World/DayNight

var frontier: Frontier
var mode := Mode.MENU
var hud: HUD
var touch: TouchControls
var inventory_panel: InventoryPanel
var crafting_panel: CraftingPanel
var storage_panel: StoragePanel
var production_panel: ProductionPanel
var build_panel: BuildPanel
var systems: WorldSystems
var settings_panel: SettingsPanel
var pause_menu: PauseMenu
var main_menu: MainMenu
var debug_panel: DebugPanel
# ---- Phase 4
var dialogue_box: DialogueBox
var shop_panel: ShopPanel
var board_panel: BoardPanel
var journal_panel: JournalPanel
var civ_hud: CivHUD
var perf_overlay: PerfOverlay
var _menu_layer: CanvasLayer
var _placed_root: Node3D
var _autosave_t := 0.0
var _menu_t := 0.0
var _menu_points: Array[Vector3] = []
var _settings_return := ""
var _death_t := -1.0        # >= 0 while counting down to the death screen
var _penalty_text := ""
var _web_hide_cb: JavaScriptObject   # kept alive: the browser holds only a weak handle


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().auto_accept_quit = false
	_placed_root = Node3D.new()
	_placed_root.name = "Placed"
	region.add_child(_placed_root)
	game_camera.target = player.camera_target
	game_camera.bounds = region.camera_bounds
	player.global_transform = region.get_spawn_transform()
	_spawn_ambient_particles()
	_add_input_actions()
	systems = WorldSystems.new()
	systems.name = "WorldSystems"
	add_child(systems)
	systems.setup(self, world, player, world_time, day_night, game_camera, region)
	_build_ui()
	frontier = Frontier.new()
	world.add_child(frontier)
	frontier.setup(self)
	journal_panel.frontier = frontier
	var compass := TrailMap.new()
	compass.frontier = frontier
	compass.mini = true
	compass.position = Vector2(-142,102)
	compass.size = Vector2(120,120)
	hud.root.add_child(compass)
	compass.set_anchor(SIDE_LEFT,1.0,true)
	compass.set_anchor(SIDE_RIGHT,1.0,true)
	compass.offset_left = -142
	compass.offset_right = -22
	compass.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: _open_civ_panel(journal_panel,"Atlas"))
	_connect_world()
	Sound.play_music(MUSIC, 3.0)
	_enter_menu(true)
	_hook_web_page_events()


## Web build: save when the tab is hidden or closed, and tell the HTML shell we are up.
func _hook_web_page_events() -> void:
	if not Settings.is_web():
		return
	_web_hide_cb = JavaScriptBridge.create_callback(_on_web_page_hidden)
	var doc := JavaScriptBridge.get_interface("document")
	var win := JavaScriptBridge.get_interface("window")
	if doc:
		doc.addEventListener("visibilitychange", _web_hide_cb)
	if win:
		win.addEventListener("pagehide", _web_hide_cb)
		if win.verdantShell:
			win.verdantShell.gameReady()


func _on_web_page_hidden(_args: Array) -> void:
	var doc := JavaScriptBridge.get_interface("document")
	if doc and str(doc.visibilityState) != "hidden":
		return
	if mode != Mode.MENU:
		save_game()
		if mode == Mode.PLAYING:
			_pause()


# ================================================================== setup
func _spawn_ambient_particles() -> void:
	for k in [AmbientParticles.Kind.DUST, AmbientParticles.Kind.FIREFLIES]:
		var p := AmbientParticles.new()
		p.kind = k
		p.follow = game_camera
		world.add_child(p)
	var bugs := Butterflies.new()
	bugs.name = "Butterflies"
	bugs.follow = game_camera
	world.add_child(bugs)
	# wind gusts, leaves shed by nearby trees, river glints and ripples
	var wind := WindSystem.new()
	wind.name = "Wind"
	wind.follow = game_camera
	world.add_child(wind)
	var leaves := LeafFall.new()
	leaves.name = "LeafFall"
	leaves.follow = game_camera
	world.add_child(leaves)
	var river := RiverFX.new()
	river.name = "RiverFX"
	river.follow = game_camera
	world.add_child(river)


func _build_ui() -> void:
	var dof := DepthOfField.new()
	dof.name = "DepthOfField"
	dof.follow = player
	add_child(dof)
	add_child(ScreenGrade.new())
	hud = HUD.new()
	add_child(hud)
	hud.bind(player, world_time, region.display_name)
	hud.dialog_closed.connect(_on_panel_closed)
	touch = TouchControls.new()
	add_child(touch)
	touch.exclusion_check = hud.blocks_touch
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 20
	add_child(_menu_layer)
	inventory_panel = InventoryPanel.new()
	_menu_layer.add_child(inventory_panel)
	inventory_panel.bind(player)
	inventory_panel.closed.connect(_on_panel_closed)
	crafting_panel = CraftingPanel.new()
	_menu_layer.add_child(crafting_panel)
	crafting_panel.bind(player)
	crafting_panel.closed.connect(_on_panel_closed)
	crafting_panel.crafted.connect(_on_crafted)
	storage_panel = StoragePanel.new()
	_menu_layer.add_child(storage_panel)
	storage_panel.bind(player)
	storage_panel.closed.connect(_on_panel_closed)
	production_panel = ProductionPanel.new()
	_menu_layer.add_child(production_panel)
	production_panel.bind(player)
	production_panel.closed.connect(_on_panel_closed)
	build_panel = BuildPanel.new()
	hud.add_child(build_panel)
	build_panel.bind(systems.build_mode, player)
	hud.weather = systems.weather
	_build_civ_ui()
	touch.exclusion_check = func(p: Vector2) -> bool:
		return hud.blocks_touch(p) or build_panel.blocks_point(p) or civ_hud.blocks_point(p)
	hud.respawn_pressed.connect(_on_respawn_pressed)
	main_menu = MainMenu.new()
	_menu_layer.add_child(main_menu)
	main_menu.continue_pressed.connect(_on_continue)
	main_menu.new_game_pressed.connect(_on_new_game)
	main_menu.settings_pressed.connect(func() -> void: _open_settings("menu"))
	main_menu.quit_pressed.connect(_quit)
	pause_menu = PauseMenu.new()
	_menu_layer.add_child(pause_menu)
	pause_menu.resume_pressed.connect(_resume)
	pause_menu.save_pressed.connect(func() -> void:
		var msg := save_game()
		hud.notify(msg))
	pause_menu.settings_pressed.connect(func() -> void: _open_settings("pause"))
	pause_menu.menu_pressed.connect(_return_to_menu)
	settings_panel = SettingsPanel.new()
	_menu_layer.add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)
	perf_overlay = PerfOverlay.new()
	add_child(perf_overlay)
	if OS.is_debug_build() or Settings.web_debug_requested():
		debug_panel = DebugPanel.new()
		debug_panel.game = self
		add_child(debug_panel)


## Phase 4 panels: conversation, shop, guild board / noticeboard, journal + map,
## and the gold / quest-tracker HUD layer.
func _build_civ_ui() -> void:
	var civ := systems.civ
	civ_hud = CivHUD.new()
	hud.root.add_child(civ_hud)
	civ_hud.bind(civ, player)
	civ_hud.tracker_pressed.connect(func() -> void: _open_civ_panel(journal_panel, "Quests"))
	dialogue_box = DialogueBox.new()
	_menu_layer.add_child(dialogue_box)
	dialogue_box.bind(civ, player)
	shop_panel = ShopPanel.new()
	_menu_layer.add_child(shop_panel)
	shop_panel.bind(civ, player)
	board_panel = BoardPanel.new()
	_menu_layer.add_child(board_panel)
	board_panel.bind(civ, player)
	journal_panel = JournalPanel.new()
	_menu_layer.add_child(journal_panel)
	journal_panel.bind(civ, player)
	for p in [dialogue_box, shop_panel, board_panel, journal_panel]:
		p.closed.connect(_on_panel_closed)
	civ.conversation_requested.connect(func(id: StringName) -> void: _open_civ_panel(dialogue_box, id))
	civ.board_requested.connect(func(kind: String) -> void: _open_civ_panel(board_panel, kind))
	dialogue_box.shop_requested.connect(func(id: StringName, tab: String) -> void:
		(func() -> void: _open_civ_panel(shop_panel, [id, tab])).call_deferred())
	dialogue_box.board_requested.connect(func(kind: String) -> void:
		(func() -> void: _open_civ_panel(board_panel, kind)).call_deferred())


func _open_civ_panel(p: Control, arg: Variant) -> void:
	if mode != Mode.PLAYING or player.is_dead():
		return
	_close_panels()
	systems.build_mode.close()
	player.set_controls_enabled(false)
	touch.set_active(false)
	if p == dialogue_box:
		dialogue_box.open(arg)
	elif p == shop_panel:
		shop_panel.open(arg[0], arg[1])
	elif p == board_panel:
		board_panel.open(arg)
	elif p == journal_panel:
		journal_panel.open(arg)


func _connect_world() -> void:
	for s in get_tree().get_nodes_in_group(&"stations"):
		(s as CraftingStation).opened.connect(_on_station_opened)
	for r in get_tree().get_nodes_in_group(&"readables"):
		(r as ReadableSign).read.connect(_on_sign_read)
	player.place_requested.connect(_on_place_requested)
	player.died.connect(_on_player_died)
	player.rest_completed.connect(_on_rest_completed)
	for c in get_tree().get_nodes_in_group(&"storage_chests"):
		_hook_chest(c)
	systems.construction.container_added.connect(_hook_chest)
	systems.construction.station_added.connect(func(st: CraftingStation) -> void:
		if not st.opened.is_connected(_on_station_opened):
			st.opened.connect(_on_station_opened))
	systems.production.open_requested.connect(_on_production_opened)
	systems.build_mode.opened.connect(func() -> void: _close_panels())
	if region.content:
		if region.content.built:
			_hook_discoveries()
		else:
			region.content.ready_built.connect(_hook_discoveries, CONNECT_ONE_SHOT)


func _hook_discoveries() -> void:
	for d in get_tree().get_nodes_in_group(&"discoveries"):
		var area := d as DiscoveryArea
		if area and not area.discovered.is_connected(_on_discovered):
			area.discovered.connect(_on_discovered)


func _hook_chest(c: Node) -> void:
	var chest := c as StorageChest
	if chest and not chest.opened.is_connected(_on_chest_opened):
		chest.opened.connect(_on_chest_opened)


func _on_discovered(area: DiscoveryArea) -> void:
	GameEvents.discovered(StringName(area.persistent_id.trim_prefix("discover_")))
	hud.show_title(area.title, area.subtitle)
	if area.xp > 0:
		hud.notify("Discovered %s  (+%d XP)" % [area.title, area.xp])


func _on_chest_opened(chest: StorageChest) -> void:
	if mode != Mode.PLAYING or player.is_dead():
		return
	_close_panels()
	player.set_controls_enabled(false)
	touch.set_active(false)
	storage_panel.open(chest)


func _on_crafted(rec: Variant) -> void:
	var id := String(rec.get("id")) if rec is Object else str(rec)
	var r: int = player.progression.table.xp_rewards.get("first_craft", 15)
	player.progression.add_once_xp(r, "craft_%s" % id, "first_craft")
	player.item_crafted.emit(StringName(id))
	var out_item: Variant = rec.get("output_item") if rec is Object else null
	if out_item is ItemDefinition:
		GameEvents.crafted((out_item as ItemDefinition).id, int(rec.get("output_quantity")))


# ================================================================== death / rest
func _on_player_died() -> void:
	_close_panels()
	hud.close_dialog()
	touch.set_active(false)
	_penalty_text = _apply_death_penalty()
	_death_t = 1.3


## Loses a share of carried materials (Settings.death_penalty). Tools, weapons,
## equipment and consumables are never taken. Returns the text for the death screen.
func _apply_death_penalty() -> String:
	var frac: float = [0.0, 0.10, 0.25][clampi(Settings.death_penalty, 0, 2)]
	if frac <= 0.0:
		return "Nothing was lost."
	var lost := 0
	for i in player.inventory.capacity:
		var st := player.inventory.get_slot(i)
		if st == null or st.item.category != ItemDefinition.Category.MATERIAL:
			continue
		# round, but stacks of 5+ always lose at least one so the setting is felt
		var n := mini(int(round(st.quantity * frac)), st.quantity)
		if n == 0 and st.quantity >= 5:
			n = 1
		if n > 0 and player.inventory.remove_from_slot(i, n):
			lost += n
	return "You dropped %d materials in the scramble." % lost if lost > 0 else "Nothing was lost."


func respawn_point() -> Vector3:
	if player.checkpoint != Vector3.INF:
		return player.checkpoint + Vector3(0, 0.3, 1.4)
	return region.get_spawn_transform().origin


func _on_respawn_pressed() -> void:
	if not player.is_dead():
		return
	hud.hide_death()
	frontier.leave()
	frontier.ensure(frontier.geo.cell(respawn_point()))
	player.respawn(respawn_point(), 0.6)
	game_camera.snap_to_target()
	touch.set_active(mode == Mode.PLAYING)
	player.set_controls_enabled(true)
	hud.notify("You wake by the fire, bruised but alive.")
	save_game()


func _on_rest_completed(spot: Node3D) -> void:
	player.checkpoint = spot.global_position
	var msg := save_game()
	hud.notify("Rested. Checkpoint set. %s" % msg)


# ================================================================== modes
func _enter_menu(first := false) -> void:
	mode = Mode.MENU
	get_tree().paused = false
	player.set_controls_enabled(false)
	hud.set_gameplay_visible(false)
	touch.set_active(false)
	game_camera.cinematic = true
	_menu_points = region.menu_camera_points()
	_menu_t = 0.0
	if not first:
		hud.close_dialog()
	main_menu.open(SaveService.has_save())


func _begin_play() -> void:
	mode = Mode.PLAYING
	main_menu.close()
	game_camera.cinematic = false
	game_camera.snap_to_target()
	hud.set_gameplay_visible(true)
	touch.set_active(true)
	player.set_controls_enabled(true)
	_autosave_t = 0.0


func _on_new_game() -> void:
	region.reset_state()
	systems.reset()
	for c in _placed_root.get_children():
		c.queue_free()
	for d in get_tree().get_nodes_in_group(&"world_drops"):
		d.queue_free()
	_death_t = -1.0
	hud.hide_death()
	player.equipment.load_dict({}, Registry.item_resolver())
	player.progression.load_dict({})
	player.inventory.clear()
	player.stats.load_dict({})
	player.load_dict({"position": _v3(region.get_spawn_transform().origin), "facing": 2})
	player.stats.revive(1.0)
	world_time.day = 1
	world_time.set_hour(8.5)
	world_time.day_changed.emit(1)
	systems.civ.load_dict({})  # again: clock and position are the new game's now
	systems.sim.resync()
	var value := main_menu.seed_entry.text.strip_edges()
	var number := randi() if value.is_empty() else (value.to_int() if value.is_valid_int() else value.hash())
	Settings.survival_mode = main_menu.hunger.selected
	frontier.restore({"seed":clampi(number,-9007199254740991,9007199254740991),"width":main_menu.extent.get_selected_id(),
		"version":Geography.VERSION,"name":main_menu.world_name.text.strip_edges(),"level":main_menu.difficulty.selected})
	_begin_play()
	var result := save_game()
	hud.notify("Follow the wisps south to Southreach." if result=="Game saved" else result)


func _on_continue() -> void:
	var msg := load_game()
	if msg not in ["Welcome back","Recovered from backup save"]:
		var warning := AcceptDialog.new()
		warning.dialog_text = msg
		warning.confirmed.connect(warning.queue_free)
		main_menu.add_child(warning)
		warning.popup_centered()
		return
	_begin_play()
	hud.notify(msg)


func _pause() -> void:
	if mode != Mode.PLAYING:
		return
	mode = Mode.PAUSED
	CombatFeel.clear_hitstop()
	get_tree().paused = true
	touch.set_active(false)
	pause_menu.open()


func _resume() -> void:
	if mode != Mode.PAUSED:
		return
	pause_menu.close()
	get_tree().paused = false
	mode = Mode.PLAYING
	touch.set_active(not _any_panel_open())


func _return_to_menu() -> void:
	save_game()
	pause_menu.close()
	_close_panels()
	_enter_menu()


func _quit() -> void:
	if mode != Mode.MENU:
		save_game()
	Settings.save_settings()
	get_tree().quit()


func _open_settings(from: String) -> void:
	_settings_return = from
	if from == "pause":
		pause_menu.visible = false
	else:
		main_menu.visible = false
	settings_panel.open()


func _on_settings_closed() -> void:
	if _settings_return == "pause":
		pause_menu.open()
	else:
		main_menu.visible = true
		main_menu.modulate.a = 1.0


# ================================================================== panels
func _any_panel_open() -> bool:
	return inventory_panel.visible or crafting_panel.visible or storage_panel.visible or production_panel.visible \
		or hud.is_dialog_open() or hud.is_death_open() or _civ_panel_open()


func _civ_panel_open() -> bool:
	return dialogue_box != null and (dialogue_box.visible or shop_panel.visible or board_panel.visible or journal_panel.visible)


func _open_panel(p: Control, arg: Variant = null) -> void:
	if mode != Mode.PLAYING or player.is_busy() or player.is_dead():
		return
	_close_panels()
	player.set_controls_enabled(false)
	touch.set_active(false)
	if p == crafting_panel:
		crafting_panel.open(arg if arg != null else &"")
	else:
		inventory_panel.open()


func _close_panels() -> void:
	if inventory_panel.visible:
		inventory_panel.close()
	if crafting_panel.visible:
		crafting_panel.close()
	if storage_panel.visible:
		storage_panel.close()
	if production_panel.visible:
		production_panel.close()
	if _civ_panel_open():
		for p in [dialogue_box, shop_panel, board_panel, journal_panel]:
			if p.visible:
				p.close()


func _on_panel_closed() -> void:
	if mode == Mode.PLAYING and not _any_panel_open():
		player.set_controls_enabled(true)
		touch.set_active(true)


func _on_station_opened(station_id: StringName, _station: CraftingStation) -> void:
	_open_panel(crafting_panel, station_id)


func _on_production_opened(state: ProductionState, _station: Node) -> void:
	if mode != Mode.PLAYING or player.is_dead():
		return
	_close_panels()
	systems.build_mode.close()
	player.set_controls_enabled(false)
	touch.set_active(false)
	production_panel.open(state)


## Phase 3 keys, added at runtime so project.godot input maps stay untouched.
func _add_input_actions() -> void:
	for spec in [[&"build", KEY_B, JOY_BUTTON_BACK], [&"rotate", KEY_R, JOY_BUTTON_RIGHT_SHOULDER],
			[&"journal", KEY_L, JOY_BUTTON_LEFT_STICK], [&"map", KEY_M, JOY_BUTTON_RIGHT_STICK]]:
		if InputMap.has_action(spec[0]):
			continue
		InputMap.add_action(spec[0])
		var k := InputEventKey.new()
		k.physical_keycode = spec[1]
		InputMap.action_add_event(spec[0], k)
		var j := InputEventJoypadButton.new()
		j.button_index = spec[2]
		InputMap.action_add_event(spec[0], j)


func _on_sign_read(title: String, body: String) -> void:
	hud.show_dialog(title, body)
	player.set_controls_enabled(false)
	touch.set_active(false)


func _unhandled_input(event: InputEvent) -> void:
	match mode:
		Mode.PLAYING:
			if hud.is_dialog_open():
				if event.is_action_pressed("interact") or event.is_action_pressed("pause"):
					hud.close_dialog()
					get_viewport().set_input_as_handled()
				return
			if _any_panel_open():
				return
			if event.is_action_pressed("pause"):
				_pause()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("inventory"):
				_open_panel(inventory_panel)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("crafting"):
				_open_panel(crafting_panel, _nearby_station())
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("journal"):
				_open_civ_panel(journal_panel, "Quests")
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("map"):
				_open_civ_panel(journal_panel, "Map")
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("build") and not systems.build_mode.is_active():
				if not player.is_busy() and not player.is_dead():
					systems.build_mode.open()
				get_viewport().set_input_as_handled()
		Mode.PAUSED:
			if event.is_action_pressed("pause") and not settings_panel.visible:
				_resume()
				get_viewport().set_input_as_handled()


## Station id if the player stands next to one (so C at the workbench shows its recipes).
func _nearby_station() -> StringName:
	for s in get_tree().get_nodes_in_group(&"stations"):
		if (s as Node3D).global_position.distance_to(player.global_position) < 2.6:
			return (s as CraftingStation).station_id
	return &""


# ================================================================== per frame
func _process(delta: float) -> void:
	if mode == Mode.MENU:
		_menu_camera(delta)
	elif mode == Mode.PLAYING:
		if _death_t >= 0.0:
			_death_t -= delta
			if _death_t < 0.0:
				hud.show_death(_penalty_text)
		_autosave_t += delta
		if _autosave_t >= AUTOSAVE_SECONDS and not player.is_busy() and not crafting_panel.visible \
				and not systems.build_mode.is_active() \
				and not player.is_dead() and not player.is_in_combat_action():
			_autosave_t = 0.0
			var result := save_game()
			hud.notify("Autosaved" if result=="Game saved" else result)


func _menu_camera(delta: float) -> void:
	if _menu_points.size() < 2:
		return
	_menu_t += delta
	var seg := int(_menu_t / MENU_PAN_SECONDS) % _menu_points.size()
	var t := fmod(_menu_t, MENU_PAN_SECONDS) / MENU_PAN_SECONDS
	var a := _menu_points[seg]
	var b := _menu_points[(seg + 1) % _menu_points.size()]
	game_camera.focus = a.lerp(b, smoothstep(0.0, 1.0, t))


# ================================================================== placement
func _on_place_requested(item: ItemDefinition, at: Vector3) -> void:
	# Phase 3: anything with a buildable definition is placed through build mode
	# (ghost preview, validation, rotation, atomic payment)
	var bdef := Registry.buildable_for_item(item.id)
	if bdef:
		systems.build_mode.open(bdef)
		return
	var pos := _find_placement(at)
	if pos == Vector3.INF:
		player.notify_text("Can't place that here", true)
		Sound.play(&"ui_error")
		return
	var slot := player.inventory.hotbar[player.inventory.selected_hotbar]
	if slot < 0 or not player.inventory.remove_from_slot(slot, 1):
		return
	var placed := _spawn_placed(item, pos)
	if placed:
		_hook_chest(placed)
	player.face_point(pos)
	player.notify_text("Placed %s" % item.display_name)
	Sound.play_at(&"craft", pos)


func _spawn_placed(item: ItemDefinition, pos: Vector3) -> Node3D:
	if item.placeable_scene == null:
		return null
	var n := item.placeable_scene.instantiate() as Node3D
	n.set_meta(&"item_id", String(item.id))
	n.add_to_group(&"placed_objects")
	_placed_root.add_child(n)
	n.global_position = pos
	return n


func _find_placement(at: Vector3) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 6.0, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
		return Vector3.INF
	var ground: Vector3 = hit.position
	if ground.y < -0.4:  # river bed / water
		return Vector3.INF
	var sq := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.55
	sq.shape = sphere
	sq.transform = Transform3D(Basis.IDENTITY, ground + Vector3.UP * 0.75)
	sq.collision_mask = 1 | 2
	sq.exclude = [player.get_rid()]
	if not space.intersect_shape(sq, 1).is_empty():
		return Vector3.INF
	for s in get_tree().get_nodes_in_group(&"stations"):
		if (s as Node3D).global_position.distance_to(ground) < 1.6:
			return Vector3.INF
	return ground


# ================================================================== save / load
func build_save_data() -> Dictionary:
	systems.sim.flush()
	return {
		"frontier": frontier.snapshot(),
		"region_id": String(region.region_id),
		"player": player.to_dict(),
		"inventory": player.inventory.to_dict(),
		"world_time": world_time.to_dict(),
		"regions": {String(region.region_id): region.collect_state()},
		"world": systems.to_dict(),
	}


func save_game() -> String:
	if player.is_busy():
		# never save mid-gather: rewards are granted atomically on completion
		player.machine.change(&"idle")
	var st := SaveService.save(build_save_data())
	return "Game saved" if st == SaveService.Status.OK else "Save failed!"


func load_game() -> String:
	var res := SaveService.load_save()
	var st: SaveService.Status = res[0]
	var data: Dictionary = res[1]
	match st:
		SaveService.Status.NOT_FOUND:
			return "No save found"
		SaveService.Status.CORRUPTED:
			return "Save file is damaged and no backup could be loaded"
		SaveService.Status.TOO_NEW:
			return "Save was made by a newer version"
	apply_save_data(data)
	return "Recovered from backup save" if st == SaveService.Status.RECOVERED_FROM_BACKUP else "Welcome back"


func apply_save_data(data: Dictionary) -> void:
	player.detector.clear_focus()
	for c in _placed_root.get_children():
		c.free()
	var regions: Dictionary = data.get("regions", {})
	var rs: Dictionary = regions.get(String(region.region_id), {})
	region.apply_state(rs)
	for e in rs.get("placed", []):
		if e is Dictionary:
			var item := Registry.get_item(StringName(str(e.get("item", ""))))
			var p: Array = e.get("pos", [])
			if item and p.size() == 3:
				var placed := _spawn_placed(item, Vector3(float(p[0]), float(p[1]), float(p[2])))
				if placed:
					_hook_chest(placed)
				if placed and placed.has_method("apply_save_state") and e.get("state") is Dictionary:
					placed.call("apply_save_state", e["state"])
	player.inventory.load_dict(data.get("inventory", {}), Registry.item_resolver())
	player.load_dict(data.get("player", {}))
	world_time.load_dict(data.get("world_time", {}))
	systems.load_dict(data.get("world", {}) if data.get("world") is Dictionary else {})
	frontier.restore(data.get("frontier",{}))
	systems.civ.backfill_collection(frontier)
	_death_t = -1.0
	hud.hide_death()
	for d in get_tree().get_nodes_in_group(&"world_drops"):
		d.queue_free()
	if player.is_dead():  # saved while down (should not happen): wake at the checkpoint
		player.respawn(respawn_point(), 0.6)
	game_camera.snap_to_target()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_quit()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			# Android may kill a backgrounded app and a browser tab can be closed at
			# any time: save immediately.
			if mode != Mode.MENU and (Settings.is_mobile() or Settings.is_web()):
				save_game()
				if mode == Mode.PLAYING:
					_pause()


# ================================================================== debug helpers
func debug_give_resources() -> void:
	for id in [&"wood", &"stone", &"fiber", &"herb"]:
		player.inventory.add_item(Registry.get_item(id), 10)
	hud.notify("+10 wood, stone, fibre, herbs")


func debug_give_tools() -> void:
	for id in [&"wooden_axe", &"stone_pickaxe", &"campfire_kit", &"wooden_sword", &"stone_sword",
			&"iron_sword", &"storage_chest", &"healing_potion", &"leather_cap", &"hide_vest", &"spirit_charm"]:
		player.inventory.add_item(Registry.get_item(id), 1)
	hud.notify("+ tools, swords, armour, potion, chest, campfire kit")


const DEBUG_GRANTS := {
	"build": [["wood", 60], ["stone", 40], ["fiber", 30], ["planks", 40], ["hammer", 1], ["iron_ingot", 6]],
	"seeds": [["wheat_seeds", 8], ["carrot_seeds", 8], ["potato_seeds", 8], ["tomato_seeds", 8],
		["turnip_seeds", 8], ["herb_seeds", 8], ["hoe", 1], ["watering_can", 1]],
	"fishing": [["fishing_rod", 1], ["copper_fishing_rod", 1], ["minnow", 3], ["trout", 2]],
	"ores": [["copper_ore", 10], ["iron_ore", 10], ["coal", 10], ["charcoal", 6], ["copper_pickaxe", 1]],
}


func debug_phase3_grant(kind: String) -> String:
	var got: PackedStringArray = []
	for e in DEBUG_GRANTS.get(kind, []):
		var it := Registry.get_item(StringName(e[0]))
		if it and player.inventory.add_item(it, int(e[1])) < int(e[1]):
			got.append("%s ×%d" % [it.display_name, e[1]])
	return "+ " + ", ".join(got) if not got.is_empty() else "Bag full or items missing"


func debug_phase3(what: String) -> String:
	match what:
		"unlock":
			player.progression.add_once_xp(5000, "debug_unlock", "debug")
			return "Level %d" % player.progression.level
		"free_build":
			systems.construction.free_build = not systems.construction.free_build
			return "Free build %s" % ("on" if systems.construction.free_build else "off")
		"clear_structures":
			var n := systems.construction.count()
			systems.construction.clear()
			systems.construction.changed.emit()
			return "Removed %d structures (contents discarded - debug only)" % n
		"advance":
			systems.sim.advance_hours(6.0)
			return "Advanced 6 h -> day %d %s" % [world_time.day, world_time.clock_text()]
		"grow":
			return "Grew %d crops" % systems.farm.grow_all()
		"water":
			return "Watered %d plots" % systems.farm.water_near(player.global_position, 8.0)
		"weather":
			systems.weather.set_kind((systems.weather.kind + 1) % WeatherSystem.Kind.size(), true, systems.sim.now())
			return "Weather: %s" % systems.weather.display_name()
		"bite":
			var fs := player.machine.current as FishingState
			if fs and fs.phase == FishingState.Phase.WAITING:
				fs.force_bite()
				return "Bite!"
			return "Cast a line first"
		"queues":
			var n2 := 0
			for id in ProductionService.states:
				var st: ProductionState = ProductionService.states[id]
				n2 += st.queue.size()
				st.burn_left += 100.0
				st.simulate(100.0)
			return "Completed %d queued jobs" % n2
		"deposits":
			systems.mine.reset_state()
			return "Mine deposits reset (%d)" % systems.regrowth.regrow_all()
		"mine":
			if systems.underground:
				systems.exit_mine(true)
			else:
				systems.enter_mine(true)
			return "Underground" if systems.underground else "Surface"
		"feed":
			player.survival.eat(100.0)
			return "Fed"
	return ""


func debug_spawn_enemy(id: StringName) -> Enemy:
	var def := load("res://data/enemies/%s.tres" % id) as EnemyDefinition
	if def == null:
		hud.notify("Unknown enemy %s" % id)
		return null
	var at := player.global_position + player.facing_vector() * 5.0
	var e: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[def.archetype].new()
	e.setup(def, at, 12.0, 1.0)
	e.name = "debug_%s" % id
	world.add_child(e)
	e.global_position = at + Vector3.UP * 0.3
	return e


func teleport_points() -> Dictionary:
	var out := {"Spawn": region.get_spawn_transform().origin}
	# offsets keep the player on solid ground in front of each landmark
	var offsets := {"Bridge": Vector3(-7.5, 1.0, 0.0), "Cottage": Vector3(0, 1.0, 3.2),
		"AbandonedCamp": Vector3(0, 1.0, 3.0), "Ruins": Vector3(0, 1.0, 3.5),
		"Sign_RidgeLookout": Vector3(0, 1.0, 2.0), "EasternGate": Vector3(-3.0, 1.0, 1.5)}
	for n in offsets:
		var node := region.get_node_or_null(n) as Node3D
		if node:
			out[String(n).trim_prefix("Sign_")] = node.global_position + offsets[n]
	return out


func teleport(name: String) -> void:
	var p: Vector3 = teleport_points().get(name, player.global_position)
	player.global_position = p
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()  # jump, don't glide from the old spot
	game_camera.snap_to_target()


func debug_save_test() -> String:
	var before := JSON.stringify(build_save_data()["inventory"])
	if SaveService.save(build_save_data()) != SaveService.Status.OK:
		return "Save test: write failed"
	var res := SaveService.load_save()
	var after := JSON.stringify((res[1] as Dictionary).get("inventory", {}))
	return "Save test: OK (round-trip matches)" if before == after else "Save test: MISMATCH"


static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
