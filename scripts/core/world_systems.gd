class_name WorldSystems
extends Node
## Phase 3 world services, created and wired in one place (Game owns one of these):
## WorldSimulation (the clock-driven update loop) and the systems registered with
## it, construction + build mode, farming, weather, production, resource regrowth,
## the mine and the surface features. Also implements the two flows that cut across
## systems: sleeping (one centralized time advance) and mine transitions.
## Persistent state lives in plain data owned by each system (see docs/SAVE_FORMAT.md).

signal location_changed(underground: bool)

## Landmarks nobody may build or till on: [centre, radius] (XZ).
const PROTECTED := [
	[Vector2(0.5, 4.5), 2.5],      # spawn
	[Vector2(11.8, -2.0), 4.5],    # bridge
	[Vector2(28.5, -22.5), 6.0],   # ruins
	[Vector2(-30.5, -21.0), 4.0],  # shrine
	[Vector2(40.0, -7.6), 4.0],    # eastern gate
	[Vector2(-17.0, 16.0), 4.0],   # abandoned camp
	[Vector2(25.5, 9.5), 4.5],     # cottage + workbench
]
## Sleeping at night always ends at this hour.
const WAKE_HOUR := 6.0
const NAP_HOURS := 3.0

var game: Node
var player: Player
var world: Node3D
var world_time: WorldTime
var day_night: DayNightController
var camera: GameCamera

var sim: WorldSimulation
var production: ProductionService
var regrowth: ResourceRegrowth
var construction: ConstructionManager
var build_mode: BuildMode
var farm: FarmManager
var weather: WeatherSystem
var mine: MineArea
var surface: SurfaceFeatures
var tool_use: ToolUse
var civ: Civilization
var underground := false
var surface_bounds := Rect2()
var region: WorldRegion
var seed_box: RewardCache
var _lantern: OmniLight3D
var _busy := false


func setup(p_game: Node, p_world: Node3D, p_player: Player, p_time: WorldTime, p_dn: DayNightController,
		p_cam: GameCamera, p_region: WorldRegion) -> void:
	game = p_game
	world = p_world
	player = p_player
	world_time = p_time
	day_night = p_dn
	camera = p_cam
	region = p_region
	surface_bounds = region.camera_bounds
	sim = WorldSimulation.new()
	sim.name = "WorldSimulation"
	sim.world_time = world_time
	world.add_child(sim)
	production = ProductionService.new()
	production.name = "ProductionService"
	world.add_child(production)
	construction = ConstructionManager.new()
	construction.name = "Construction"
	construction.player = player
	world.add_child(construction)
	farm = FarmManager.new()
	farm.name = "Farm"
	farm.construction = construction
	farm.player = player
	world.add_child(farm)
	regrowth = ResourceRegrowth.new()
	regrowth.name = "ResourceRegrowth"
	regrowth.sim = sim
	regrowth.construction = construction
	regrowth.farm = farm
	world.add_child(regrowth)
	weather = WeatherSystem.new()
	weather.name = "Weather"
	weather.follow = camera
	weather.day_night = day_night
	weather.farm = farm
	var season_now := func() -> int: return Seasons.index(world_time.day)
	weather.season_now = season_now
	farm.season_now = season_now
	world.add_child(weather)
	mine = MineArea.new()
	mine.name = "OldMine"
	world.add_child(mine)
	construction.underground_check = mine.contains
	surface = SurfaceFeatures.new()
	surface.name = "SurfaceFeatures"
	world.add_child(surface)
	build_mode = BuildMode.new()
	build_mode.name = "BuildMode"
	build_mode.construction = construction
	build_mode.player = player
	world.add_child(build_mode)
	tool_use = ToolUse.new()
	tool_use.name = "ToolUse"
	tool_use.player = player
	tool_use.farm = farm
	tool_use.build_mode = build_mode
	world.add_child(tool_use)
	_lantern = OmniLight3D.new()
	_lantern.name = "Lantern"
	_lantern.light_color = Color(1.0, 0.78, 0.5)
	_lantern.omni_range = 7.5
	_lantern.light_energy = 1.4
	_lantern.position = Vector3(0.3, 1.3, 0.2)
	_lantern.visible = false
	player.add_child(_lantern)
	sim.register(farm, FarmManager.SIM_INTERVAL, "farm")
	sim.register(production, ProductionService.INTERVAL_HOURS, "production")
	sim.register(regrowth, ResourceRegrowth.INTERVAL_HOURS, "regrowth")
	sim.register(player.survival, 0.1, "survival")
	sim.register(weather, WeatherSystem.INTERVAL_HOURS, "weather")
	world_time.day_changed.connect(_on_day_changed)
	look = SeasonLook.new()
	look.name = "SeasonLook"
	add_child(look)
	(func() -> void: SeasonLook.mark_foliage(world)).call_deferred()
	civ = Civilization.new()
	civ.name = "Civilization"
	world.add_child(civ)
	civ.setup(self)
	player.sleep_requested.connect(sleep)
	player.tool_use_requested.connect(tool_use.handle)
	production.job_completed.connect(_on_job_completed)
	_finish_setup.call_deferred()


## Surface features need terrain collision in the physics space: one frame later.
func _finish_setup() -> void:
	await get_tree().physics_frame
	var avoid: Array = PROTECTED.duplicate(true)
	surface.water_y = construction.water_y
	surface.build(avoid)
	var zones: Array = PROTECTED.duplicate(true)
	if surface.pond_center != Vector3.INF:
		zones.append([Vector2(surface.pond_center.x, surface.pond_center.z), SurfaceFeatures.POND_RADIUS + 1.0])
	if surface.mine_entrance_pos != Vector3.INF:
		zones.append([Vector2(surface.mine_entrance_pos.x, surface.mine_entrance_pos.z), 3.5])
	construction.water_y = surface.water_y
	construction.protected_zones = zones
	construction.bounds = Rect2(surface_bounds.position.x - 6.0, surface_bounds.position.y - 5.0,
		surface_bounds.size.x + 12.0, surface_bounds.size.y + 10.0)
	farm.water_y = surface.water_y
	farm.protected_zones = zones
	farm.bounds = construction.bounds
	_add_seed_box()
	for e in get_tree().get_nodes_in_group(&"mine_exits"):
		var ex := e as MineExit
		if not ex.used.is_connected(_on_mine_exit):
			ex.used.connect(_on_mine_exit)


## A one-time cache of starter seeds by the cottage (the first source of seeds;
## later seeds come from harvests, foraging bonuses and the workbench).
func _add_seed_box() -> void:
	if seed_box or region == null:
		return
	seed_box = RewardCache.new()
	seed_box.name = "SeedBox"
	seed_box.persistent_id = "seed_box"
	seed_box.title = "Farmer's Seed Box"
	seed_box.xp = 10
	var t := LootTable.new()
	var arr: Array[LootEntry] = []
	for r in [["wheat_seeds", 6], ["turnip_seeds", 6], ["carrot_seeds", 6], ["potato_seeds", 4], ["tomato_seeds", 4], ["herb_seeds", 4]]:
		var e := LootEntry.new()
		e.item = Registry.get_item(StringName(r[0]))
		e.min_quantity = r[1]
		e.max_quantity = r[1]
		e.chance = 1.0
		e.guaranteed = true
		arr.append(e)
	t.entries = arr
	seed_box.loot = t
	region.add_child(seed_box)
	var at := Vector3(23.2, 0.0, 12.2)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	seed_box.global_position = hit.position if not hit.is_empty() else at


func _on_job_completed(state_id: String, recipe: CraftingRecipe) -> void:
	if recipe.output_item:
		GameEvents.crafted(recipe.output_item.id, recipe.output_quantity)
	if recipe.xp > 0:
		player.progression.add_repeatable_xp(recipe.xp, "prod_%s" % recipe.id, "production")
	# only announce what the player can see or is waiting on
	var st := ProductionService.get_state(state_id)
	var near := false
	for n in get_tree().get_nodes_in_group(&"production_stations"):
		if (n as ProductionStation).state_id == state_id and (n as Node3D).global_position.distance_to(player.global_position) < 14.0:
			near = true
	if near and st:
		player.notify_text("%s ready: %s" % [CraftingPanel.station_title(st.station_id), recipe.output_item.display_name],
			false, recipe.output_item.icon)


# ================================================================== sleep
## Hours slept from `hour`: to WAKE_HOUR at night, a short nap by day.
static func sleep_hours(hour: float) -> float:
	if hour >= 18.0:
		return 24.0 - hour + WAKE_HOUR
	if hour < WAKE_HOUR:
		return WAKE_HOUR - hour
	return NAP_HOURS


func can_sleep() -> String:
	if _busy:
		return "busy"
	if player.is_dead():
		return "You can't sleep now"
	if player.threat_nearby(12.0):
		return "You can't sleep with enemies nearby!"
	return ""


## The single sleep path (beds, campfires at night). Advances the world through
## WorldSimulation.advance_hours, so crops, moisture, stations, regrowth, weather
## and hunger all move by the same span. Sets the checkpoint and saves.
func sleep(spot: Node3D) -> void:
	var why := can_sleep()
	if why != "":
		if why != "busy":
			player.notify_text(why, true)
		return
	_busy = true
	var hours := sleep_hours(world_time.hour)
	player.set_controls_enabled(false)
	player.machine.change(&"idle")
	var hud: HUD = game.get(&"hud")
	if hud:
		await hud.fade(true, 0.6).finished
	sleep_now(hours, spot)
	if hud:
		await get_tree().create_timer(0.35).timeout
		hud.fade(false, 0.8)
		hud.show_title("Day %d" % world_time.day, "You wake rested · %s" % world_time.clock_text())
	player.set_controls_enabled(true)
	_busy = false


## Immediate part of sleeping (no fades): used by sleep() and by tests.
func sleep_now(hours: float, spot: Node3D) -> String:
	sim.advance_hours(hours)
	GameEvents.slept.emit(hours)
	player.stats.heal(player.stats.max_health)
	player.stats.restore_stamina(player.stats.max_stamina)
	player.survival.rest(hours)
	player.buffs.clear()
	if spot:
		player.checkpoint = spot.global_position
	Sound.play(&"rest")
	var msg: String = game.call(&"save_game") if game and game.has_method(&"save_game") else ""
	player.notify_text("Slept %.1f hours. Checkpoint set. %s" % [hours, msg])
	return msg


# ================================================================== mine
func _on_mine_exit(ex: MineExit) -> void:
	if _busy:
		return
	if ex.surface:
		enter_mine()
	else:
		exit_mine()


func enter_mine(instant := false) -> void:
	if underground:
		return
	_busy = true
	var hud: HUD = game.get(&"hud")
	player.set_controls_enabled(false)
	if hud and not instant:
		await hud.fade(true, 0.45).finished
	set_underground(true)
	_teleport(mine.spawn_point)
	mine.spawn_enemies(world)
	GameEvents.discovered(&"old_mine")
	if hud and not instant:
		hud.fade(false, 0.6)
		hud.show_title("The Old Mine", "Mind the dark")
	player.set_controls_enabled(true)
	_busy = false


func exit_mine(instant := false) -> void:
	if not underground:
		return
	_busy = true
	var hud: HUD = game.get(&"hud")
	player.set_controls_enabled(false)
	if hud and not instant:
		await hud.fade(true, 0.45).finished
	mine.clear_enemies()
	set_underground(false)
	_teleport(surface.mine_return_point())
	if hud and not instant:
		hud.fade(false, 0.6)
	player.set_controls_enabled(true)
	_busy = false


## Switches lighting / weather / camera bounds without moving the player (load path).
func set_underground(on: bool) -> void:
	underground = on
	day_night.underground = on
	day_night.refresh()
	weather.set_underground(on)
	_lantern.visible = on
	camera.bounds = mine.bounds if on else surface_bounds
	location_changed.emit(on)


func _teleport(p: Vector3) -> void:
	player.windstep.clear()
	player.detector.clear_focus()
	player.global_position = p
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	camera.snap_to_target()


# ================================================================== save / load
func to_dict() -> Dictionary:
	sim.flush()
	return {
		"structures": construction.to_dict(),
		"farm": farm.to_dict(),
		"production": production.to_dict(),
		"weather": weather.to_dict(),
		"mine": {"state": mine.collect_state()},
		"location": "mine" if underground else (civ.area if civ.area != "" else "surface"),
		"civ": civ.to_dict(),
		"saved_unix": Time.get_unix_time_from_system(),
	}


func load_dict(d: Dictionary) -> void:
	build_mode.close()
	production.load_dict(d.get("production", {}) if d.get("production") is Dictionary else {})
	construction.load_dict(d.get("structures", {}) if d.get("structures") is Dictionary else {})
	farm.load_dict(d.get("farm", {}) if d.get("farm") is Dictionary else {})
	weather.load_dict(d.get("weather", {}) if d.get("weather") is Dictionary else {}, sim.now())
	var m: Dictionary = d.get("mine", {}) if d.get("mine") is Dictionary else {}
	mine.apply_state(m.get("state", {}) if m.get("state") is Dictionary else {})
	var under := mine.contains(player.global_position)
	if under != underground:
		set_underground(under)
	if under:
		mine.spawn_enemies(world)
	else:
		mine.clear_enemies()
	civ.load_dict(d.get("civ", {}) if d.get("civ") is Dictionary else {})
	sim.resync(float(d.get("saved_unix", 0.0)))


func reset() -> void:
	build_mode.close()
	construction.clear()
	ProductionService.states.clear()
	farm.clear()
	mine.reset_state()
	mine.clear_enemies()
	weather.load_dict({}, sim.now())
	if underground:
		set_underground(false)
	player.survival.load_dict({})
	player.buffs.clear()
	civ.load_dict({})
	sim.resync()


# ------------------------------------------------------------------ seasons
var season := -1
var look: SeasonLook
signal season_changed(season: int)


## A new day: when the season turns, the weather looks and the world tint
## follow, and the player hears about it (not on load or a new game).
func _on_day_changed(day: int) -> void:
	var s := Seasons.index(day)
	if s == season:
		return
	var announce: bool = season >= 0 and game.get(&"mode") == Game.Mode.PLAYING
	season = s
	if look:
		look.set_season(s, not announce)
	weather._apply()
	season_changed.emit(s)
	var h: HUD = game.get(&"hud")
	if announce and h:
		h.show_title(Seasons.NAMES[s], Seasons.SUBTITLES[s])

