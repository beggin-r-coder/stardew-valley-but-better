extends RefCounted
## Phase 4 unit tests: content validation, gold, relationships, reputation,
## merchants (atomic trades, anti-exploit pricing, restock), quests (states,
## possessed / acquired / delivered, rewards once), the guild (ranks, deterministic
## boards, claims), events, rumours, factions, schedules, dialogue graphs, the v4
## save migration, and the village + NPC registry (single instance per villager,
## logical simulation, navigation, 10 / 20 / 40 NPC spawn).

var runner: Node
var village: VillageArea
var npcs: NPCManager
var _ctx := {"hour": 10.0, "weather": "clear", "events": [], "day": 1, "gather_at": "", "gather_activity": "socialize"}


func _init(p_runner: Node) -> void:
	runner = p_runner


func check(cond: bool, msg: String) -> void:
	runner.check(cond, msg)


func item(id: String) -> ItemDefinition:
	return Registry.get_item(StringName(id))


func tests() -> Array:
	return [
		"test_content_valid", "test_wallet", "test_relationships", "test_reputation_separate",
		"test_merchant_atomic_trades", "test_no_buy_resell_profit", "test_prices_bounded",
		"test_restock_by_world_time_only", "test_durability_sell_scaling", "test_quest_flow_rewards_once",
		"test_quest_item_semantics", "test_quest_abandon_and_persistence", "test_guild",
		"test_events", "test_rumors", "test_factions", "test_schedules", "test_dialogue_graphs",
		"test_save_migration_v4", "test_village_navigation", "test_npc_registry_and_simulation",
		"test_npc_stress_spawn",
	]


func setup() -> void:
	CivData.reload()
	village = VillageArea.new()
	village.name = "TestVillage"
	runner.add_child(village)
	npcs = NPCManager.new()
	runner.add_child(npcs)
	npcs.setup(village, null, func() -> Dictionary: return _ctx)
	await runner.get_tree().physics_frame


func teardown() -> void:
	npcs.queue_free()
	village.queue_free()


func _merchants(now := 0.0) -> MerchantService:
	var m := MerchantService.new()
	m.setup(CivData.economy, now)
	return m


func _wallet(g: int) -> Wallet:
	var w := Wallet.new()
	w.load_dict({"gold": g})
	return w


# ------------------------------------------------------------------ content
func test_content_valid() -> void:
	check(CivData.errors.is_empty(), "Phase 4 content validates (%s)" % ", ".join(CivData.errors))
	check(CivData.npcs.size() == 12, "12 villagers defined")
	check(CivData.quests.size() >= 15, "at least 15 quests (%d)" % CivData.quests.size())
	check(CivData.events.size() == 5, "5 settlement events")
	for id in ["rowan", "mira", "garrick", "elara", "finn", "bruna", "tobias", "lyra", "kael", "rook", "niko", "sera"]:
		check(CivData.npcs.has(StringName(id)), "villager %s exists" % id)
	var interiors := 0
	for a in CivData.village.get("areas", {}):
		if a != "village":
			interiors += 1
	check(interiors >= 4, "at least 4 enterable interiors (%d)" % interiors)
	var doors: Array = CivData.village.get("doors", [])
	check(doors.size() == interiors, "every interior has exactly one door (no fake doors)")
	for m: MerchantDefinition in CivData.merchants.values():
		for e in m.stock:
			var it := item(str(e.item))
			check(it != null and it.value > 0, "%s stock %s has a value" % [m.id, e.item])


# ------------------------------------------------------------------ gold
func test_wallet() -> void:
	var w := _wallet(10)
	check(not w.spend(11, "x") and w.gold == 10, "spending more than you have fails and changes nothing")
	check(w.spend(10, "buy:a") and w.gold == 0, "exact spend succeeds")
	check(not w.spend(-5) and w.add(-5) == 0 and w.gold == 0, "negative amounts are rejected")
	w.max_gold = 100
	check(w.add(250, "sell:x") == 100 and w.gold == 100, "gold is capped")
	check(int(w.ledger.get("sell", 0)) == 100 and int(w.ledger.get("buy", 0)) == -10, "sources and sinks tracked by reason")
	w.load_dict({"gold": -40})
	check(w.gold == 0, "loaded negative gold is clamped")


# ------------------------------------------------------------------ relationships
func test_relationships() -> void:
	var r := Relationships.new()
	r.setup(CivData.gifts)
	check(r.first_meeting(&"mira"), "first meeting before any talk")
	var a := r.talk(&"mira", 1)
	var b := r.talk(&"mira", 1)
	check(a > 0 and b == 0, "talk bonus once per day")
	check(not r.first_meeting(&"mira"), "met after talking")
	check(r.talk(&"mira", 2) > 0, "talk bonus again the next day")
	check(r.gift_block_reason(&"mira", 2) == "", "a gift is allowed")
	var loved := r.record_gift(&"mira", 2, "loved")
	check(loved == int(CivData.gifts.points.loved), "loved gift points")
	check(r.gift_block_reason(&"mira", 2) != "", "second gift the same day refused")
	r.record_gift(&"mira", 3, "liked")
	check(r.gift_block_reason(&"mira", 4) != "", "weekly gift limit")
	check(r.gift_block_reason(&"mira", 10) == "", "limit resets after a week")
	var th: Array = r.thresholds()
	check(th.size() == 5, "5 relationship tiers")
	r.change(&"garrick", int(th[2]))
	check(r.tier(&"garrick") == 2, "tier from points")
	var dis := r.record_gift(&"finn", 1, "disliked")
	check(dis < 0, "disliked gifts lower the relationship")
	var saved := r.to_dict()
	var r2 := Relationships.new()
	r2.setup(CivData.gifts)
	r2.load_dict(saved)
	check(r2.get_points(&"mira") == r.get_points(&"mira") and r2.gift_block_reason(&"mira", 4) != "", "relationships persist with gift history")


func test_reputation_separate() -> void:
	var rep := Reputation.new()
	var rel := Relationships.new()
	rel.setup(CivData.gifts)
	var reached: Array = []
	rep.tier_reached.connect(func(_s: StringName, t: int) -> void: reached.append(t))
	rep.add(&"willowbrook", 120)
	check(rep.tier(&"willowbrook") == 1 and reached == [1], "reputation tier reached once")
	check(rel.get_points(&"rowan") == 0, "reputation does not change relationships")
	rep.add(&"willowbrook", 5000)
	check(rep.tier(&"willowbrook") == 4, "top reputation tier")
	var r2 := Reputation.new()
	r2.load_dict(rep.to_dict())
	check(r2.get_points(&"willowbrook") == rep.get_points(&"willowbrook"), "reputation persists")


# ------------------------------------------------------------------ merchants
func test_merchant_atomic_trades() -> void:
	var m := _merchants()
	var inv := Inventory.new(4, 0)
	var w := _wallet(3)
	var ctx := {"rep_tier": 0, "rel_tier": 0, "mods": {}}
	var stock0 := m.stock_of(&"general_store", &"wheat_seeds")
	var r := m.buy(&"general_store", &"wheat_seeds", 5, ctx, inv, w)
	check(not r.ok and r.reason == "Not enough gold" and w.gold == 3 and inv.count_item(&"wheat_seeds") == 0
		and m.stock_of(&"general_store", &"wheat_seeds") == stock0, "unaffordable purchase changes nothing")
	w.add(500)
	for i in 4:
		inv.add_item(item("stone"), 99)
	r = m.buy(&"general_store", &"wheat_seeds", 2, ctx, inv, w)
	check(not r.ok and r.reason == "Not enough bag space" and w.gold == 503, "full bag: nothing charged")
	inv.clear()
	r = m.buy(&"general_store", &"wheat_seeds", 2, ctx, inv, w)
	check(r.ok and inv.count_item(&"wheat_seeds") == 2 and w.gold == 503 - int(r.gold)
		and m.stock_of(&"general_store", &"wheat_seeds") == stock0 - 2, "purchase moves items, gold and stock together")
	check(m.buy_block_reason(&"general_store", &"wheat_seeds", 0, ctx, inv, w) == "Invalid quantity", "zero quantity refused")
	check(m.buy_block_reason(&"general_store", &"wheat_seeds", -3, ctx, inv, w) == "Invalid quantity", "negative quantity refused")
	check(m.buy_block_reason(&"general_store", &"tomato_seeds", 1, ctx, inv, w).begins_with("Requires reputation"), "reputation-gated stock")
	check(m.buy_block_reason(&"general_store", &"wheat_seeds", 999, ctx, inv, w) != "", "more than stock refused")
	inv.clear()
	inv.add_item(item("carrot"), 5)
	var before := w.gold
	r = m.sell(&"general_store", inv, 0, 3, ctx, w)
	check(r.ok and inv.count_item(&"carrot") == 2 and w.gold == before + int(r.gold) and int(r.gold) > 0, "sale is atomic")
	r = m.sell(&"general_store", inv, 0, 5, ctx, w)
	check(not r.ok and inv.count_item(&"carrot") == 2, "selling more than you hold fails")
	inv.clear()
	inv.add_item(item("wooden_sword"), 1)
	check(not m.sell(&"general_store", inv, 0, 1, ctx, w).ok, "merchants refuse goods they don't buy")


func test_no_buy_resell_profit() -> void:
	var m := _merchants()
	var best := {"rep_tier": 4, "rel_tier": 4, "mods": {"buy_mult": 0.9, "sell_mult": 1.1, "buy_mult_items": {},
		"sell_mult_items": {"planks": 1.3, "bread": 1.25}, "sell_mult_tags": {"crop": 1.2}}}
	var worst_buy := {"rep_tier": 4, "rel_tier": 4, "mods": {"buy_mult": 0.9}}
	var bad := 0
	for mm: MerchantDefinition in CivData.merchants.values():
		for e in mm.stock:
			var it := item(str(e.item))
			# cheapest anywhere, with every discount and an empty-demand shop
			var lowest := 1 << 30
			for m2: MerchantDefinition in CivData.merchants.values():
				if not m2.stock_entry(it.id).is_empty():
					m.state[m2.id].stock[it.id] = float(m2.stock_entry(it.id).get("max", 1))
					lowest = mini(lowest, m.buy_price(m2.id, it, worst_buy))
			for m3: MerchantDefinition in CivData.merchants.values():
				if m3.buys(it) and m.sell_price(m3.id, it, best) >= lowest:
					bad += 1
					print("    profit loop: buy %s %d, sell to %s %d" % [it.id, lowest, m3.id, m.sell_price(m3.id, it, best)])
	check(bad == 0, "no item can be bought and resold anywhere for a profit")


func test_prices_bounded() -> void:
	var m := _merchants()
	var ctx := {"rep_tier": 0, "rel_tier": 0, "mods": {}}
	var it := item("bread")
	var base := float(it.value) * (CivData.merchants[&"general_store"] as MerchantDefinition).sell_markup
	var p0 := m.buy_price(&"general_store", it, ctx)
	m.state[&"general_store"].stock[&"bread"] = 0.0
	m.state[&"general_store"].demand[&"bread"] = 99.0
	var p1 := m.buy_price(&"general_store", it, ctx)
	check(p1 >= p0 and p1 <= int(ceil(base * float(CivData.economy.price_max))), "scarcity/demand raise the price but stay capped")
	var total := m.total_buy(&"general_store", it, 5, ctx)
	check(total >= p1 * 5 - 5 and total <= int(ceil(base * float(CivData.economy.price_max))) * 5, "bulk total bounded")
	var c := item("carrot")
	var s0 := m.sell_price(&"general_store", c, ctx)
	m.state[&"general_store"].sat[&"carrot"] = 0.0
	var s1 := m.sell_price(&"general_store", c, ctx)
	check(s1 <= s0 and s1 >= 0, "selling a lot lowers what you get, never below zero")
	# cheap goods add up in bulk (fractional unit prices, rounded once) but never
	# beat buying them back
	var wood := item("wood")
	var m2 := _merchants()
	var bulk := m2.total_sell(&"lumber", wood, 20, ctx)
	check(bulk >= 10, "20 wood sells for a fair bundle price (%d gold)" % bulk)
	check(bulk < m2.total_buy(&"lumber", wood, 20, {"rep_tier": 4, "rel_tier": 4, "mods": {"buy_mult": 0.9}}),
		"bulk sale stays below the cheapest bulk buy-back")


func test_restock_by_world_time_only() -> void:
	var m := _merchants(10.0)
	var inv := Inventory.new(24, 0)
	var w := _wallet(100000)
	var ctx := {"rep_tier": 0, "rel_tier": 0, "mods": {}}
	var n := m.stock_of(&"lumber", &"planks")
	check(m.buy(&"lumber", &"planks", n, ctx, inv, w).ok and m.stock_of(&"lumber", &"planks") == 0, "bought out")
	var saved := m.to_dict()
	var m2 := _merchants(10.0)
	m2.load_dict(saved, 10.0)
	check(m2.stock_of(&"lumber", &"planks") == 0, "save/load does not restock")
	m2.load_dict(saved, 10.0)
	check(m2.stock_of(&"lumber", &"planks") == 0, "reloading again still does not restock")
	m2.simulate(10.0, 34.0)
	var e := (CivData.merchants[&"lumber"] as MerchantDefinition).stock_entry(&"planks")
	var expect := mini(int(float(e.restock_per_day)), int(e.max))
	check(m2.stock_of(&"lumber", &"planks") == expect, "one day restocks by the daily rate (%d)" % m2.stock_of(&"lumber", &"planks"))
	m2.simulate(34.0, 34.0 + 24.0 * 30.0)
	check(m2.stock_of(&"lumber", &"planks") == int(e.max), "restock stops at max")
	var tampered := m2.to_dict()
	tampered["lumber"]["last"] = 99999.0
	tampered["lumber"]["stock"]["planks"] = 9999.0
	m2.load_dict(tampered, 40.0)
	check(m2.stock_of(&"lumber", &"planks") <= int(e.max), "loaded stock clamped to max")
	m2.simulate(40.0, 41.0)
	check(m2.stock_of(&"lumber", &"planks") <= int(e.max), "future timestamps cannot cause a restock burst")


func test_durability_sell_scaling() -> void:
	var m := _merchants()
	var ctx := {"rep_tier": 0, "rel_tier": 0, "mods": {}}
	var pick := item("stone_pickaxe")
	var full := m.sell_price(&"smithy", pick, ctx, 1.0)
	var half := m.sell_price(&"smithy", pick, ctx, 0.5)
	check(full > 0 and half <= int(ceil(full * 0.5)) and half < full, "worn tools sell for less (%d vs %d)" % [half, full])


# ------------------------------------------------------------------ quests
func _quests() -> QuestService:
	var q := QuestService.new()
	q.refresh(func(_r: Dictionary) -> bool: return true)
	return q


func test_quest_flow_rewards_once() -> void:
	var q := _quests()
	var inv := Inventory.new(10, 0)
	const S := QuestDefinition.State
	check(q.state(&"q_new_arrival") == S.AVAILABLE, "quest available")
	check(q.accept(&"q_new_arrival", 0.0, inv) and q.state(&"q_new_arrival") == S.IN_PROGRESS, "accepted -> in progress")
	check(not q.accept(&"q_new_arrival", 0.0, inv), "cannot accept twice")
	check(q.turn_in(&"q_new_arrival", inv).is_empty(), "cannot hand in early")
	for n in ["mira", "garrick", "kael"]:
		q.on_event("talk", StringName(n), 1, inv)
	q.on_event("talk", &"mira", 1, inv)
	check(q.state(&"q_new_arrival") == S.READY, "event-driven objectives make it ready")
	var r := q.turn_in(&"q_new_arrival", inv)
	check(int(r.get("gold", 0)) == 20, "rewards returned on hand-in")
	check(q.turn_in(&"q_new_arrival", inv).is_empty(), "rewards are granted only once")
	check(q.state(&"q_new_arrival") == S.COMPLETED, "completed")
	var q2 := QuestService.new()
	q2.load_dict(q.to_dict())
	check(q2.state(&"q_new_arrival") == S.COMPLETED and q2.turn_in(&"q_new_arrival", inv).is_empty(), "no re-grant after loading")
	q.on_event("complete_quest", &"q_new_arrival", 1, inv)
	var fq := QuestService.new()
	fq.records[&"q_rivers_bounty"] = {"state": S.AVAILABLE, "progress": [], "accepted_h": 0.0, "rewarded": false, "count": 0}
	check(fq.accept(&"q_rivers_bounty", 0.0, inv), "accept a second quest")


func test_quest_item_semantics() -> void:
	var q := _quests()
	var inv := Inventory.new(10, 0)
	const S := QuestDefinition.State
	# deliver (possessed now, taken at hand-in)
	inv.add_item(item("stone"), 10)
	inv.add_item(item("wood"), 6)
	q.accept(&"q_tools_trade", 0.0, inv)
	check(q.progress_of(&"q_tools_trade", 0, inv) == 10 and q.progress_of(&"q_tools_trade", 1, inv) == 6, "deliver progress counts carried items")
	check(q.state(&"q_tools_trade") == S.IN_PROGRESS, "not ready while short")
	inv.add_item(item("wood"), 4)
	q.refresh_ready(inv)
	check(q.state(&"q_tools_trade") == S.READY, "ready once carried")
	inv.remove_item(&"wood", 1)
	q.refresh_ready(inv)
	check(q.state(&"q_tools_trade") == S.IN_PROGRESS, "dropping items un-readies the quest")
	check(q.turn_in(&"q_tools_trade", inv).is_empty() and inv.count_item(&"stone") == 10, "hand-in with missing items takes nothing")
	inv.add_item(item("wood"), 1)
	q.refresh_ready(inv)
	check(not q.turn_in(&"q_tools_trade", inv).is_empty() and inv.count_item(&"stone") == 0 and inv.count_item(&"wood") == 0,
		"delivered items are removed at hand-in")
	# acquire: only what is obtained after accepting
	var acq := ""
	for id in CivData.quests:
		for o in (CivData.quests[id] as QuestDefinition).objectives:
			if str(o.type) == "acquire" and acq == "":
				acq = String(id)
	if acq != "":
		var qd: QuestDefinition = CivData.quests[StringName(acq)]
		var o2: Dictionary = qd.objectives[0]
		inv.add_item(item(str(o2.target)) if str(o2.get("target", "")) != "" else item("wood"), 5)
		q.accept(StringName(acq), 0.0, inv)
		var idx := 0
		for i in qd.objectives.size():
			if str(qd.objectives[i].type) == "acquire":
				idx = i
		check(q.progress_of(StringName(acq), idx, inv) == 0, "acquire ignores items carried before accepting")
		q.on_event("gather", StringName(str(qd.objectives[idx].get("target", "wood"))), 1, inv)
		check(q.progress_of(StringName(acq), idx, inv) == 1, "acquire counts newly obtained items")


func test_quest_abandon_and_persistence() -> void:
	var q := _quests()
	var inv := Inventory.new(10, 0)
	const S := QuestDefinition.State
	q.accept(&"q_rivers_bounty", 5.0, inv)
	q.on_event("fish", &"minnow", 1, inv)
	check(q.abandon(&"q_rivers_bounty") and q.state(&"q_rivers_bounty") == S.ABANDONED, "abandon")
	check(q.offers_for((CivData.quests[&"q_rivers_bounty"] as QuestDefinition).giver).has(&"q_rivers_bounty"), "abandoned quest offered again")
	check(q.accept(&"q_rivers_bounty", 6.0, inv) and q.progress_of(&"q_rivers_bounty", 0, inv) == 0, "re-accepting starts fresh")
	q.on_event("fish", &"minnow", 1, inv)
	q.pending.append({"quest": "x", "items": [["wood", 3]]})
	var q2 := QuestService.new()
	q2.load_dict(q.to_dict())
	check(q2.state(&"q_rivers_bounty") == S.IN_PROGRESS and q2.progress_of(&"q_rivers_bounty", 0, inv) == 1, "progress persists")
	check(q2.pending.size() == 1, "pending rewards persist")
	q.on_event("discover", &"stone_ruins", 1, inv)
	var q3 := QuestService.new()
	q3.load_dict(q.to_dict())
	q3.refresh(func(_r: Dictionary) -> bool: return true)
	q3.accept(&"q_forgotten_ruins", 0.0, inv)
	check(q3.progress_of(&"q_forgotten_ruins", 0, inv) >= 1, "discoveries made before accepting count")


# ------------------------------------------------------------------ guild
func test_guild() -> void:
	var g := GuildService.new()
	g.setup(CivData.guild)
	var w := _wallet(5)
	check(g.register(w) == "Not enough gold" and not g.registered, "registration needs the fee")
	w.add(100)
	check(g.register(w) == "" and g.registered and w.gold == 85, "registration charges once")
	check(g.register(w) != "" and w.gold == 85, "no double registration")
	g.seed_value = 77
	g.generate_board(6.0)
	var b1 := JSON.stringify(g.board())
	check(g.board().size() >= 3 and g.board().size() <= 6, "board has 3-6 contracts")
	for c in g.board():
		check(int(c.gold) <= int(CivData.guild.reward_cap) and int(c.gold) > 0, "reward bounded")
	var g2 := GuildService.new()
	g2.setup(CivData.guild)
	g2.load_dict(g.to_dict())
	check(JSON.stringify(g2.board()) == b1, "board identical after reload (no reroll)")
	var g3 := GuildService.new()
	g3.setup(CivData.guild)
	g3.seed_value = 77
	g3.board_index = 0
	g3.generate_board(6.0)
	check(JSON.stringify(g3.board()) == b1, "generation deterministic for the same seed")
	var c0: Dictionary = g.board()[0]
	check(g.accept(str(c0.id)) == "", "accept a contract")
	var inv := Inventory.new(10, 0)
	if str(c0.type) == "deliver":
		inv.add_item(item(str(c0.target)), int(c0.count))
	else:
		g.on_event(QuestService.OBJECTIVE_EVENTS[str(c0.type)][0], StringName(str(c0.target)), int(c0.count))
	var got := g.claim(str(c0.id), inv)
	check(int(got.get("gold", 0)) == int(c0.gold) and g.points == int(c0.points), "claim pays gold and points")
	check(g.claim(str(c0.id), inv).is_empty(), "claim only once")
	g.add_points(5000)
	check(g.rank_name() == "Mythril", "top rank Mythril")
	var exp: Dictionary = g.board()[0] if not g.board().is_empty() else {}
	if not exp.is_empty():
		g.simulate(6.0, float(exp.expires_h) + 1.0)
		check(g.find(str(exp.id)).is_empty() or int(g.find(str(exp.id)).state) == GuildService.CState.EXPIRED, "contracts expire")
	var nc := 0
	for f: ContractGenerationDefinition in CivData.contracts:
		if not f.combat:
			nc += 1
	check(nc >= 3, "non-combat contract families exist")


# ------------------------------------------------------------------ events / rumours / factions
func test_events() -> void:
	var ev := EventService.new()
	var md: SettlementEventDefinition = CivData.events[&"market_day"]
	var day := 1
	while not md.scheduled_on(day, "clear"):
		day += 1
	var now := (day - 1) * 24.0 + 10.0
	var started: Array = []
	ev.started.connect(func(id: StringName) -> void: started.append(id))
	ev.evaluate(now, "clear")
	check(ev.is_active(&"market_day"), "market day active on its day (%d)" % day)
	check(float(ev.price_mods().buy_mult) < 1.0, "market day lowers prices")
	ev.evaluate(now + 0.5, "clear")
	check(started.count(&"market_day") == 1, "start announced once")
	check(ev.join(&"market_day", now) and not ev.join(&"market_day", now + 1.0), "join rewarded once per event")
	ev.evaluate(now + 10.0, "clear")
	check(not ev.is_active(&"market_day"), "ends after its hours")
	var ev2 := EventService.new()
	ev2.load_dict(ev.to_dict(now))
	check(not ev2.join(&"market_day", now), "join state persists")
	var a := 0
	for d in range(1, 60):
		if (CivData.events[&"forest_threat"] as SettlementEventDefinition).scheduled_on(d, "clear"):
			a += 1
	var b := 0
	for d in range(1, 60):
		if (CivData.events[&"forest_threat"] as SettlementEventDefinition).scheduled_on(d, "clear"):
			b += 1
	check(a == b and a > 0, "random events are deterministic per day")
	check(ev.force(&"harvest_gathering", 100.0) and (func() -> bool:
		ev.evaluate(101.0, "clear")
		return ev.is_active(&"harvest_gathering")).call(), "debug force event")


func test_rumors() -> void:
	var r := RumorLog.new()
	var first := r.next_unknown(func(_c: Variant) -> bool: return false)
	check(not first.is_empty(), "a rumour is available")
	check(r.learn(str(first.id)) and not r.learn(str(first.id)), "a rumour is learned once")
	var cond := r.next_unknown(func(_c: Variant) -> bool: return false)
	check(str(cond.get("id", "")) != "r_iron", "conditional rumours wait for their condition")
	for x in CivData.rumors:
		r.learn(str(x.id))
	check(r.next_unknown(func(_c: Variant) -> bool: return true).is_empty(), "no rumour sold twice")
	check(r.revealed.has("old_mine"), "rumours reveal map locations")


func test_factions() -> void:
	check(not Factions.hostile(&"villagers", &"villagers"), "no friendly fire within a faction")
	check(not Factions.hostile(&"villagers", &"player") and not Factions.hostile(&"guards", &"player"), "villagers and guards never hostile to the player")
	check(Factions.hostile(&"guards", Factions.of_enemy(&"forest_slime")), "guards fight monsters")
	check(not Factions.hostile(&"guards", &"villagers"), "guards protect villagers")


# ------------------------------------------------------------------ schedules / dialogue
func test_schedules() -> void:
	var mira: NPCDefinition = CivData.npcs[&"mira"]
	var ctx := {"weather": "clear", "events": [], "day": 1}
	check(String(mira.entry_at(10.0, ctx).destination) == "store_counter", "Mira works at the counter at 10:00")
	check(mira.entry_at(2.0, ctx).activity == &"sleep", "Mira sleeps at 2:00 (wrapping entry)")
	var niko: NPCDefinition = CivData.npcs[&"niko"]
	check(niko.entry_at(10.0, ctx).activity == &"away", "Niko is away without the event")
	check(niko.entry_at(10.0, {"weather": "clear", "events": ["travelling_merchant"], "day": 2}).activity == &"work",
		"Niko trades at the wagon during the event")
	var any_alt := false
	for d: NPCDefinition in CivData.npcs.values():
		check(d.validate(CivData.anchors()).is_empty(), "%s schedule valid (24 h, anchors exist)" % d.id)
		for e in d.schedule:
			if e.alt_destination != &"":
				any_alt = true
	check(any_alt, "schedules define rain alternatives")


func test_dialogue_graphs() -> void:
	for d: NPCDefinition in CivData.npcs.values():
		var g: DialogueGraph = CivData.dialogues.get(d.dialogue_id)
		check(g != null, "%s has dialogue" % d.id)
		if g:
			check(g.validate().is_empty(), "%s dialogue graph valid" % d.id)
			check(g.entry_node(func(_c: Variant) -> bool: return false) != "", "%s has a fallback greeting" % d.id)


func test_save_migration_v4() -> void:
	var v3 := {"save_version": 3, "player": {"position": [0, 0, 0], "progression": {"level": 2}, "equipment": {}},
		"inventory": {}, "world": {"structures": {}, "farm": {}, "production": {}, "weather": {}, "mine": {}, "location": "surface"}}
	var d := SaveService.migrate(JSON.parse_string(JSON.stringify(v3)))
	check(int(d.save_version) == 4 and SaveService.SAVE_VERSION == 4, "migrated to v4")
	check(d.world.civ is Dictionary and (d.world.civ as Dictionary).is_empty(), "empty civ block added")
	check(str(d.world.location) == "surface", "location kept")
	var again := SaveService.migrate(JSON.parse_string(JSON.stringify(d)))
	check(again.world.civ is Dictionary, "migration idempotent")


# ------------------------------------------------------------------ village / NPCs
func test_village_navigation() -> void:
	check(village.is_built, "village built")
	for a in ["store", "smithy", "tavern", "guild"]:
		var d := village.door_for(a)
		check(not d.is_empty() and village.anchor(str(d.outside)) != Vector3.INF and village.anchor(str(d.inside)) != Vector3.INF,
			"%s door has both sides" % a)
	var p := village.find_path("village", village.anchor("entrance"), "tavern_door")
	check(p.size() >= 2, "path from the entrance to the tavern (%d points)" % p.size())
	var p2 := village.find_path("tavern", village.anchor("tavern_door_in") if village.anchor("tavern_door_in") != Vector3.INF \
		else village.anchor(str(village.door_for("tavern").inside)), "tavern_bar")
	check(p2.size() >= 1, "path inside the tavern")
	check(village.area_at(village.anchor("square")) == "village" and village.area_at(village.anchor("tavern_bar")) == "tavern", "area lookup")
	check(village.is_interior(village.anchor("tavern_bar")) and not village.is_interior(village.anchor("square")), "interior check")


func test_npc_registry_and_simulation() -> void:
	check(npcs.nodes.size() == 12, "one node per villager")
	var group := runner.get_tree().get_nodes_in_group(&"villagers").size()
	check(group == 12, "no duplicate villager instances (%d)" % group)
	npcs.set_player_area("")
	for h in [2.0, 7.5, 10.0, 13.0, 18.5, 21.0]:
		_ctx.hour = h
		npcs.simulate(0.0, h)
		var bad := 0
		for id in npcs.states:
			var st: Dictionary = npcs.states[id]
			if st.anchor != "" and village.anchor(st.anchor) == Vector3.INF:
				bad += 1
		check(bad == 0, "all villagers at valid places at %.1f h" % h)
	_ctx.hour = 10.0
	npcs.simulate(0.0, 10.0)
	check(npcs.npc_area(&"mira") == "store", "Mira in the store at 10:00 (logical)")
	_ctx.hour = 2.0
	npcs.simulate(0.0, 2.0)
	check(bool(npcs.states[&"mira"].hidden) or npcs.states[&"mira"].activity == &"sleep", "Mira asleep at night")
	check(not (npcs.nodes[&"mira"] as Villager).talk.available, "sleeping villagers cannot be talked to")
	_ctx.events = ["harvest_gathering"]
	_ctx.gather_at = "stage"
	_ctx.gather_activity = "celebrate"
	_ctx.hour = 17.0
	npcs.simulate(0.0, 17.0)
	var at_stage := 0
	for id in npcs.states:
		if npcs.states[id].anchor == "stage":
			at_stage += 1
	check(at_stage >= 3, "villagers gather at the stage for the festival (%d)" % at_stage)
	_ctx.events = []
	_ctx.gather_at = ""
	var saved := npcs.to_dict()
	npcs.load_dict(saved)
	check(npcs.nodes.size() == 12 and runner.get_tree().get_nodes_in_group(&"villagers").size() == 12, "load keeps a single instance each")


func test_npc_stress_spawn() -> void:
	npcs.set_player_area("village")
	for target in [20, 40]:
		npcs.spawn_extras(target - npcs.nodes.size())
		check(npcs.nodes.size() == target, "%d villagers spawned" % target)
	# a crowd sharing one anchor spreads out instead of stacking
	var spots: Array[Vector3] = []
	for id in npcs.states:
		npcs.states[id].anchor = "square"
	for id in npcs.states:
		spots.append(npcs.spot(id, "square", &"socialize"))
	var closest := INF
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			closest = minf(closest, Vector2(spots[i].x - spots[j].x, spots[i].z - spots[j].z).length())
	check(closest >= 0.5, "40 villagers at one anchor stand apart (closest %.2f m)" % closest)
	npcs.clear_extras()
	npcs.resync_all()
	check(npcs.nodes.size() == 12, "extras removed")
	npcs.set_player_area("")

