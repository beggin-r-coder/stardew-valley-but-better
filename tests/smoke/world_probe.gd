extends Node
## Living world: the seasonal calendar and its rules (crops, growth, weather,
## clock), the seasonal look, and Southreach travellers.
## Run headless with a disposable XDG_DATA_HOME:
##   godot --headless --fixed-fps 30 res://tests/smoke/world_probe.tscn
## Add `-- --shots=DIR` (with a display) to capture each season.
## Exits with the number of failed checks.
var game: Game
var failures := 0
var shots := ""

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func shot(label: String) -> void:
	if shots == "": return
	game.hud.root.hide()
	game.game_camera.snap_to_target()
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + label + ".png")
	game.hud.root.show()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func set_day(d: int) -> void:
	game.world_time.day = d
	game.world_time.day_changed.emit(d)

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "73"
	game._on_new_game()
	await frames(12)
	calendar()
	await seasons_in_world()
	await looks()
	if has_method(&"travellers"):
		await call(&"travellers")
	print("WORLD failures ", failures)
	get_tree().quit(failures)

# ------------------------------------------------------------------ calendar
func calendar() -> void:
	print("== calendar")
	check(Seasons.index(1) == Seasons.SPRING and Seasons.index(7) == Seasons.SPRING, "days 1-7 are spring")
	check(Seasons.index(8) == Seasons.SUMMER and Seasons.index(15) == Seasons.AUTUMN and Seasons.index(22) == Seasons.WINTER, "then summer, autumn, winter")
	check(Seasons.index(29) == Seasons.SPRING and Seasons.year(29) == 2, "day 29 starts year 2")
	check(Seasons.label(3) == "Spring 3" and Seasons.label(30) == "Spring 2, Year 2", "labels (%s, %s)" % [Seasons.label(3), Seasons.label(30)])
	check(Seasons.at_hours(7 * 24.0 + 1.0) == Seasons.SUMMER, "simulation hours map to seasons")
	var tomato := Registry.get_crop(&"tomato")
	var herb := Registry.get_crop(&"medicinal_herb")
	check(not Seasons.crop_allowed(tomato, Seasons.SPRING) and Seasons.crop_allowed(tomato, Seasons.SUMMER), "tomatoes are a summer crop")
	check(Seasons.crop_allowed(herb, Seasons.WINTER), "herbs grow in any season")
	check(Seasons.growth(tomato, Seasons.WINTER) < 1.0 and Seasons.growth(Registry.get_crop(&"turnip"), Seasons.WINTER) == 1.0,
		"winter slows tender crops, not hardy ones")
	var winter_crops := 0
	for id in Registry.crops:
		if Seasons.crop_allowed(Registry.crops[id], Seasons.WINTER): winter_crops += 1
	check(winter_crops >= 2, "%d crops can be planted in winter" % winter_crops)

# ------------------------------------------------------------------ rules in the game
func seasons_in_world() -> void:
	print("== seasons in the world")
	var farm: FarmManager = game.systems.farm
	var inv := game.player.inventory
	check(game.systems.season == Seasons.SPRING, "a new game starts in spring")
	check(game.hud._clock.text.begins_with("Spring 1"), "HUD clock shows the season (%s)" % game.hud._clock.text)
	# plant on a fake plot so the rule is tested without searching for soil
	var c := Vector2i(9999, 9999)
	farm.plots[c] = {"x": c.x, "z": c.y, "y": 0.0, "moist": 0.0, "crop": "", "prog": 0.0, "harv": 0, "idle": 0.0}
	inv.add_item(Registry.get_item(&"tomato_seeds"), 2)
	var why := farm.plant(c, Registry.get_item(&"tomato_seeds"), inv)
	check(why.contains("Summer"), "tomatoes refused in spring (%s)" % why)
	set_day(9)
	await frames(2)
	check(game.systems.season == Seasons.SUMMER, "day 9 is summer")
	check(farm.plant(c, Registry.get_item(&"tomato_seeds"), inv) == "", "tomatoes planted in summer")
	# winter: the same tomato grows at half speed while watered
	set_day(22)
	await frames(2)
	var pl: Dictionary = farm.plots[c]
	pl.moist = 100.0
	pl.prog = 0.0
	var t0 := (22 - 1) * 24.0 + 9.0
	farm.simulate(t0, t0 + 4.0)
	check(is_equal_approx(float(pl.prog), 4.0 * Seasons.WINTER_GROWTH), "winter growth is halved (%.2f h)" % float(pl.prog))
	check(farm.describe(c).contains("frost"), "the plot says it is slowed by frost")
	# weather: rain is snow in winter outside the desert
	var w := game.systems.weather
	w.set_climate(-1)
	w.set_kind(WeatherSystem.Kind.LIGHT_RAIN)
	check(w.display_name() == "Snow", "winter rain falls as snow (%s)" % w.display_name())
	set_day(9)
	await frames(2)
	check(w.display_name() == "Light rain", "summer rain is rain")
	# seasonal weather weights shift the odds
	var counts := [0, 0, 0, 0, 0]
	var counts_s := [0, 0, 0, 0, 0]
	var probe := WeatherSystem.new()
	probe.seed_value = 5
	for i in 4000:
		probe.kind = WeatherSystem.Kind.CLOUDY
		counts[probe._pick_next()] += 1
	probe.season_now = func() -> int: return Seasons.AUTUMN
	probe.steps = 0
	for i in 4000:
		probe.kind = WeatherSystem.Kind.CLOUDY
		counts_s[probe._pick_next()] += 1
	probe.free()
	check(counts_s[WeatherSystem.Kind.FOG] > counts[WeatherSystem.Kind.FOG], "autumn brings more fog (%d vs %d)" % [counts_s[4], counts[4]])
	farm.plots.erase(c)
	w.set_kind(WeatherSystem.Kind.CLEAR)
	set_day(1)
	await frames(2)

# ------------------------------------------------------------------ look
func looks() -> void:
	print("== seasonal look")
	var look := game.systems.look
	check(look != null and look.season == Seasons.SPRING, "SeasonLook follows the calendar")
	var flagged := SeasonLook.mark_foliage(game.world)
	check(flagged > 0, "baked foliage MultiMeshes flagged seasonal (%d)" % flagged)
	var spots := [["clearing", game.player.global_position]]
	var hills := game.frontier.geo.at(Vector2(4, 70))
	spots.append(["frontier", hills + Vector3.UP * 0.3])
	for spot in spots:
		game.systems._teleport(spot[1])
		await frames(20)
		for s in 4:
			set_day(1 + s * Seasons.DAYS)
			look.set_season(s, true)
			await frames(3)
			check(look.grade == SeasonLook.GRADES[s], "%s grade set" % Seasons.IDS[s])
			await shot("season_%s_%s" % [spot[0], Seasons.IDS[s]])
	set_day(1)
	look.set_season(0, true)
	check(LeafFall.season == Seasons.SPRING, "leaf fall follows the season")

# ------------------------------------------------------------------ travellers
func travellers() -> void:
	print("== travellers")
	var fr := game.frontier
	var tv := fr.travellers
	var posts := tv.known_posts()
	check(posts.has("0,0"), "the first post is always on the roster's map")
	var a := Travellers.make_roster(fr.geo, posts, 5)
	var b := Travellers.make_roster(fr.geo, posts, 5)
	var c := Travellers.make_roster(fr.geo, posts, 6)
	check(a.size() > 0 and a == b, "a day's roster is deterministic (%d travellers)" % a.size())
	check(a != c, "the next day brings different travellers")
	var roads_ok := true
	for t in a:
		var o := Travellers._parse(t.from)
		var d := Travellers._parse(t.to)
		var step := (d - o).abs()
		roads_ok = roads_ok and fr.is_stop(o) and fr.is_stop(d) and fr.geo.valid(d) and step.x + step.y == 3
	check(roads_ok, "every traveller walks between neighbouring posts")
	var t0: Dictionary = a[0]
	var early := Travellers.position_at(fr.geo, t0, float(t0.depart) - 1.0)
	var mid := Travellers.position_at(fr.geo, t0, float(t0.depart) + float(t0.hours) * 0.5)
	var late := Travellers.position_at(fr.geo, t0, 20.0)
	var night := Travellers.position_at(fr.geo, t0, 22.0)
	var from := fr.geo.center(Travellers._parse(t0.from))
	var to := fr.geo.center(Travellers._parse(t0.to))
	check(early.shown and not early.walking and (early.p as Vector2).distance_to(from) < 9.0, "waits at the origin post before setting out")
	check(mid.walking and (mid.p as Vector2).distance_to(from.lerp(to, 0.5)) < 4.0, "walks the road at midday")
	check(late.shown and not late.walking and (late.p as Vector2).distance_to(to) < 9.0, "rests at the destination post in the evening")
	check(not night.shown, "camps out of sight at night")
	# find a day whose first traveller has a request, then meet them on the road
	var day := 2
	while day < 60:
		var r := Travellers.make_roster(fr.geo, posts, day)
		if not r.is_empty() and int(r[0].ask) >= 0: break
		day += 1
	set_day(day)
	tv.ensure_day(day)
	var t: Dictionary = tv.roster[0]
	var h := float(t.depart) + float(t.hours) * 0.4
	game.world_time.set_hour(h)
	var at := Travellers.position_at(fr.geo, t, h)
	game.systems._teleport(fr.geo.at(at.p + Vector2(-1.8, 0.3)) + Vector3.UP * 0.3)
	await frames(45)
	var actor: Villager = tv.actors.get(0)
	check(actor != null and is_instance_valid(actor) and actor.visible, "traveller %s appears on the road near the player" % t.name)
	if actor: check(actor.global_position.distance_to(fr.geo.at(at.p)) < 2.0, "standing where the clock puts them")
	var line := tv.talk(0)
	check(tv.met.has(t.id) and line.begins_with(Travellers.KINDS[t.kind].hello), "first talk: greeting and rumour (%s)" % line)
	check(line.contains("Could you spare"), "the request is asked on first meeting")
	var ask: Array = Travellers.KINDS[t.kind].asks[t.ask]
	check(tv.talk(0).contains("Could you spare"), "without the goods the request is repeated")
	var inv := game.player.inventory
	inv.add_item(Registry.get_item(StringName(ask[0])), int(ask[1]))
	var gold := game.systems.civ.wallet.gold
	var thanks := tv.talk(0)
	check(tv.done.has(t.id) and game.systems.civ.wallet.gold == gold + int(ask[2]), "hand-over pays %d gold (%s)" % [int(ask[2]), thanks])
	check(not inv.has_item(StringName(ask[0]), 1) or inv.count_item(StringName(ask[0])) < int(ask[1]), "the goods leave the bag")
	await shot("traveller_road")
	# rumours point at real places or the season
	var rumour := tv.rumour(t)
	check(rumour.length() > 20, "rumour: %s" % rumour)
	check(Travellers.compass(Vector2(1, 0)) == "east" and Travellers.compass(Vector2(0, 1)) == "south" and Travellers.compass(Vector2(-1, -1)) == "north-west", "compass words match the map (+x east, +z south)")
	# save round trip
	var snap: Dictionary = fr.snapshot()
	check(snap.has("travel") and snap.travel.done.has(t.id), "travellers are saved with the frontier")
	var copy := Travellers.new()
	copy.load_dict(JSON.parse_string(JSON.stringify(snap.travel)))
	check(copy.day == day and copy.roster.size() == tv.roster.size() and copy.done.has(t.id) and copy.met.has(t.id), "and restored after JSON")
	check(typeof(copy.roster[0].kind) == TYPE_INT, "kinds load back as integers")
	copy.free()
	var broken := Travellers.new()
	broken.load_dict({"day": 4, "roster": [{"id": "x"}]})
	check(broken.day == -1, "a damaged roster is rebuilt")
	broken.free()
	set_day(1)
	await frames(4)
	check(tv.day == 1 and not tv.roster.has(t), "a new day replaces the roster")
