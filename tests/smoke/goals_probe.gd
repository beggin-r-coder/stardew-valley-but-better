extends Node
## Long-term goals: collection log and milestones, weekly guild commissions,
## regional contract targets and the copper/iron farming tools.
## Run headless with a disposable XDG_DATA_HOME:
##   godot --headless --fixed-fps 30 res://tests/smoke/goals_probe.tscn
## Exits with the number of failed checks.
var game: Game
var failures := 0
var shots := ""   ## --shots=DIR captures the journal tab and the guild board (needs a display)

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func shot(label: String) -> void:
	if shots == "": return
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + label + ".png")

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func give(id: String, n := 1) -> int:
	var inv := game.player.inventory
	inv.add_item(Registry.get_item(StringName(id)), n)
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st and not st.is_empty() and String(st.item.id) == id:
			return i
	return -1

func idle(max_t := 3.0) -> void:
	var t := 0.0
	await frames(2)
	while game.player.is_busy() and t < max_t:
		await get_tree().physics_frame
		t += 1.0 / 30.0
	await frames(2)

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "61"
	game._on_new_game()
	await frames(12)
	await collection()
	await weekly()
	regional()
	await tools()
	await persistence()
	if shots != "":
		game.systems.civ.guild.registered = true
		game._open_civ_panel(game.journal_panel, "Collection")
		await shot("goals_collection")
		game.journal_panel.collection_cat = "items"
		game.journal_panel._refresh()
		await shot("goals_collection_items")
		game.journal_panel.close()
		game.systems.civ.guild.weekly.parts[0].progress = 1
		game._open_civ_panel(game.board_panel, "contracts")
		await shot("goals_board")
	print("GOALS failures ", failures)
	get_tree().quit(failures)

# ------------------------------------------------------------------ collection
func collection() -> void:
	print("== collection")
	var civ := game.systems.civ
	var log := civ.collection
	for c in CollectionLog.CATEGORIES:
		check(log.total(c) > 0, "%s catalog has %d entries" % [c, log.total(c)])
	check(log.total("creatures") == 9, "every enemy definition is a creature entry (%d)" % log.total("creatures"))
	check(log.total("fish") == Registry.fish.size(), "every fish is listed (%d)" % log.total("fish"))
	check(not log.has("items", "carp"), "fish are not double-listed as items")
	check(log.place_key("relic_3,4") == "", "relic cells need their landmark type")
	check(log.place_key("post_2,1") == "post", "travel posts count once as a kind")
	check(log.place_key("frostpeak") == "frostpeak", "biomes are places")
	# kills by the player count, others do not
	GameEvents.enemy(&"rime_warden", false, Vector3.ZERO)
	check(not log.has("creatures", "rime_warden"), "a kill by someone else is not collected")
	var gold0 := civ.wallet.gold
	var need := ceili(0.25 * log.total("creatures"))
	var ids := ["forest_slime", "wild_boar", "corrupted_spirit", "rime_warden", "bog_lantern"]
	for i in need:
		GameEvents.enemy(StringName(ids[i]), true, Vector3.ZERO)
	await frames(3)
	check(log.count("creatures") == need, "%d creatures collected" % need)
	check(log.granted.has("creatures:0"), "25%% creature milestone granted")
	check(civ.wallet.gold == gold0 + 40, "milestone paid 40 gold once (%d -> %d)" % [gold0, civ.wallet.gold])
	GameEvents.enemy(&"forest_slime", true, Vector3.ZERO)
	await frames(3)
	check(civ.wallet.gold == gold0 + 40 and log.count("creatures") == need, "a repeat kill adds nothing")
	# places through location events, fish through catches, items through the bag
	GameEvents.discovered(&"landmark_seal")
	GameEvents.discovered(&"post_4,-2")
	GameEvents.fished(&"trout")
	give("crystal")
	await frames(3)
	check(log.has("places", "landmark_seal") and log.has("places", "post"), "landmark type and travel post collected")
	check(log.has("fish", "trout"), "a caught fish is collected")
	check(log.has("items", "crystal"), "an item in the bag is collected")
	# backfill from an older save: once-only keys -> entries
	log.load_dict({})
	game.player.progression.add_once_xp(0, "first_kill_dune_tusk")
	game.player.progression.add_once_xp(0, "discover_discover_stone_ruins")
	game.player.progression.add_once_xp(0, "sunscar")
	civ.backfill_collection(game.frontier)
	await frames(2)
	check(log.has("creatures", "dune_tusk"), "backfill: first kill keys become creatures")
	check(log.has("places", "stone_ruins") and log.has("places", "sunscar"), "backfill: discovery keys become places")
	check(log.has("items", "crystal"), "backfill: the bag is scanned")
	var g1 := civ.wallet.gold
	log.granted["creatures:0"] = true   # as an older save that already had it
	civ._grant_collection()
	check(civ.wallet.gold == g1, "granted milestones are not paid twice")

# ------------------------------------------------------------------ weekly
func weekly() -> void:
	print("== weekly commission")
	var civ := game.systems.civ
	var g := civ.guild
	check(not g.weekly.is_empty(), "a commission is posted (%s)" % g.weekly.get("title", "?"))
	check(int(g.weekly.week) == GuildService.week_of(civ.now()), "for this week")
	var before := g.weekly.duplicate(true)
	g.weekly = {}
	g.generate_weekly(civ.now())
	check(str(g.weekly.title) == str(before.title), "the same week and seed give the same commission")
	# unregistered players don't progress
	g.registered = false
	var first: Dictionary = g.weekly.parts[0]
	_feed(first)
	check(int(first.progress) == 0, "no progress before guild registration")
	g.registered = true
	for part in g.weekly.parts:
		for i in int(part.count):
			_feed(part)
	check(int(g.weekly.state) == GuildService.CState.READY, "all parts done -> ready to claim")
	var gold0 := civ.wallet.gold
	var pts0 := g.points
	var r := civ.claim_weekly()
	check(r.ok, "commission claimed: %s" % ", ".join(r.get("lines", [])))
	check(civ.wallet.gold > gold0 and g.points == pts0 + int(before.points if str(before.title) == str(g.weekly.title) else g.weekly.points),
		"gold and guild points paid")
	check(not civ.claim_weekly().ok, "a second claim is refused")
	# next week brings a new one
	var wk := int(g.weekly.week)
	g.simulate(civ.now(), float(wk + 1) * 168.0 + 1.0)
	check(int(g.weekly.week) == wk + 1 and int(g.weekly.state) == GuildService.CState.ACTIVE, "a new commission the next week")
	# a finished, unclaimed commission waits for its claim
	for part in g.weekly.parts:
		part.progress = part.count
	g.weekly.state = GuildService.CState.READY
	g.simulate(0.0, float(wk + 2) * 168.0 + 1.0)
	check(int(g.weekly.week) == wk + 1, "an unclaimed finished commission is kept past its week")
	civ.claim_weekly()
	var now_wk := GuildService.week_of(civ.now())
	check(int(g.weekly.week) == now_wk and int(g.weekly.state) == GuildService.CState.ACTIVE,
		"claiming it then posts the current week's (week %d)" % now_wk)
	# save round trip keeps progress
	g.weekly.parts[0].progress = 1
	var d := g.to_dict()
	g.weekly = {}
	g.load_dict(d)
	check(int(g.weekly.parts[0].progress) == 1 and int(g.weekly.week) == now_wk, "progress survives save and load")

func _feed(part: Dictionary) -> void:
	var t := StringName(str(part.target)) if str(part.target) != "" else &"anything"
	match str(part.type):
		"defeat": GameEvents.enemy(t, true, Vector3.ZERO)
		"reach": GameEvents.entered(t)
		"acquire": GameEvents.gathered(t, 1)
		"fish": GameEvents.fished(t)
		"harvest": GameEvents.harvested(t, 1)
		"craft": GameEvents.crafted(t, 1)
		"construct": GameEvents.built(t)

# ------------------------------------------------------------------ regional contracts
func regional() -> void:
	print("== regional contracts")
	var hunt: ContractGenerationDefinition = null
	var explore: ContractGenerationDefinition = null
	for f in CivData.contracts:
		if f.kind == &"hunt": hunt = f
		if f.kind == &"explore": explore = f
	var at := func(fam: ContractGenerationDefinition, r: int) -> Array:
		return fam.targets_for_rank(r).map(func(t: Dictionary) -> String: return str(t.target))
	check(not "rime_warden" in at.call(hunt, 0), "regional hunts need Iron rank")
	check("rime_warden" in at.call(hunt, 1) and "dune_tusk" in at.call(hunt, 2), "regional hunts open with rank")
	check("golden_meadows" in at.call(explore, 0) and "astral_grove" in at.call(explore, 2), "frontier biomes are explore targets")
	var pool: Array = CivData.guild.get("weekly", [])
	var all_ok := true
	for t in pool:
		for part in t.parts:
			if str(part[0]) == "defeat" and load("res://data/enemies/%s.tres" % part[1]) == null: all_ok = false
			if not QuestService.OBJECTIVE_EVENTS.has(str(part[0])): all_ok = false
		for e in t.get("items", []):
			if Registry.get_item(StringName(str(e[0]))) == null: all_ok = false
	check(pool.size() >= 6 and all_ok, "%d weekly templates name real enemies, items and objectives" % pool.size())

# ------------------------------------------------------------------ tools
func tools() -> void:
	print("== farming tools")
	var p := game.player
	var farm: FarmManager = game.systems.farm
	var tu: ToolUse = game.systems.tool_use
	for id in ["copper_hoe", "iron_hoe", "copper_watering_can", "iron_watering_can"]:
		var r := Registry.recipes_by_id.get(StringName(id)) as CraftingRecipe
		check(Registry.get_item(StringName(id)) != null and r != null and r.required_station == &"anvil",
			"%s exists with an anvil recipe" % id)
	# find a 3 x 6 patch of tillable ground facing north (-z), on cell centres
	var base := Vector3.INF
	var cm := game.systems.construction
	var o := p.global_position.floor() + Vector3(0.5, 0, 0.5)
	for dz in range(-6, 14, 2):
		for dx in range(-14, 14, 2):
			var c := o + Vector3(dx, 0, dz)
			var ok := true
			for k in 6:
				for j in [-1, 0, 1]:
					var q := c + Vector3(j, 0, -k)
					var gy := cm.ground_at(q)
					if gy.is_empty() or farm.can_till(Vector3(q.x, float(gy.y), q.z)) != "":
						ok = false
			if ok:
				base = c
				break
		if base != Vector3.INF: break
	check(base != Vector3.INF, "found open ground for the tool test")
	if base == Vector3.INF: return
	var stand := func(at: Vector3) -> void:
		var gy := cm.ground_at(at)
		game.systems._teleport(Vector3(at.x, float(gy.y) + 0.1, at.z))
		p.face_point(p.global_position + Vector3(0, 0, -3))
	p.stats.restore_stamina(999.0)
	var n0 := farm.plots.size()
	var slot := give("copper_hoe")
	stand.call(base + Vector3(0, 0, 0.9))
	await frames(3)
	tu.handle(p.inventory.get_slot(slot).item, slot)
	await idle()
	check(farm.plots.size() - n0 == 3, "copper hoe tills a row of three (%d)" % (farm.plots.size() - n0))
	var n1 := farm.plots.size()
	slot = give("iron_hoe")
	stand.call(base + Vector3(0, 0, -2.1))
	await frames(3)
	tu.handle(p.inventory.get_slot(slot).item, slot)
	await idle()
	check(farm.plots.size() - n1 == 9, "iron hoe tills a 3 × 3 patch (%d)" % (farm.plots.size() - n1))
	# watering: copper waters three of the tilled cells, iron nine
	slot = give("iron_watering_can")
	var can := p.inventory.get_slot(slot)
	if can.charge < 0: can.charge = can.item.max_charge
	var c0 := can.charge
	stand.call(base + Vector3(0, 0, -2.1))
	await frames(3)
	tu.handle(can.item, slot)
	await idle()
	var wet := 0
	for c in farm.plots:
		if float(farm.plots[c].get("moist", 0.0)) > 0.0:
			wet += 1
	check(c0 - can.charge == 9, "iron can used 9 waterings (%d -> %d)" % [c0, can.charge])
	check(wet >= 9, "nine plots are watered (%d)" % wet)
	can.charge = 2
	stand.call(base + Vector3(0, 0, 0.9))
	await frames(3)
	tu.handle(can.item, slot)
	await idle()
	check(can.charge == 0, "a nearly empty can stops when it runs dry")

# ------------------------------------------------------------------ persistence
func persistence() -> void:
	print("== save and reload")
	var civ := game.systems.civ
	var log := civ.collection
	var have := log.count("creatures") + log.count("places") + log.count("items") + log.count("fish")
	var granted := log.granted.size()
	var week := civ.guild.weekly.duplicate(true)
	check(game.save_game() == "Game saved", "game saved")
	log.load_dict({})
	civ.guild.weekly = {}
	var msg := game.load_game()
	await frames(6)
	var again := log.count("creatures") + log.count("places") + log.count("items") + log.count("fish")
	check(again >= have and log.granted.size() == granted, "collection reloaded (%d entries, %d milestones)" % [again, granted])
	check(str(civ.guild.weekly.get("title", "")) == str(week.title) and int(civ.guild.weekly.week) == int(week.week),
		"weekly commission reloaded (%s)" % msg)
