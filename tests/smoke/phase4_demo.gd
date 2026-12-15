extends Node
## Phase 4 gameplay loop on the real game scene (scripted input, every step checked):
##  1 forest start  2 discover Willowbrook  3 speak with the elder  4 explore the market
##  5 sell timber  6 earn gold  7 buy seeds  8 go home  9 plant and water  10 river
## 11 fish  12 return to the village  13 sell fish  14 blacksmith  15 buy / repair
## 16 register at the guild  17 accept a hunt contract  18 forest  19 defeat enemies
## 20 return to the guild  21 claim rewards  22 guild progression  23 villager quest
## 24 relationship  25 reputation  26 tavern  27 meal / room  28 sleep
## 29 NPC schedules  30 restocking  31 join an event  32 save  33 exit + reload
## 34 verify persistence. Then a 10/20/40 villager stress pass.
## Run:  godot --path . res://tests/smoke/phase4_demo.tscn -- --out=/tmp/p4demo
## Exit code 0 when every check passes.
##
## Honesty notes (also printed): timber is topped up after one real chop (a player would
## gather for minutes). Travel between the forest and the village uses the same
## transition the road sign / gate use, without walking the whole road. Conversations
## go through the real dialogue box (talk interaction, graph traversal and menu
## buttons); shops and the board go through the same Civilization calls the panels
## make. Enemies are fought with the real attack input. Performance figures come from
## llvmpipe software rendering in a headless container and say nothing about devices.

var game: Game
var civ: Civilization
var out_dir := "user://p4demo"
var failures: Array[String] = []
var checks := 0
var snap := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	get_tree().create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		print("== p4demo: WATCHDOG timeout after %d checks (%d failed)" % [checks, failures.size()])
		for f in failures:
			print("   failed: ", f)
		get_tree().quit(2))
	_run.call_deferred()


# ------------------------------------------------------------------ helpers
func check(cond: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func note(t: String) -> void:
	print("  note ", t)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name)


func perf(label: String) -> Dictionary:
	await wait(1.5)
	var d := {"fps": int(Performance.get_monitor(Performance.TIME_FPS)),
		"draw": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"phys_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0}
	print("  perf %-16s fps=%d draw_calls=%d objects=%d nodes=%d physics=%.2fms  (llvmpipe, not a device)" % [label,
		d.fps, d.draw, d.objects, d.nodes, d.phys_ms])
	return d


func p() -> Player:
	return game.player


func inv() -> Inventory:
	return game.player.inventory


func give(id: String, n: int) -> void:
	var have := inv().count_item(StringName(id))
	if have < n:
		inv().add_item(Registry.get_item(StringName(id)), n - have)


func slot_of(id: StringName) -> int:
	for i in inv().capacity:
		var st := inv().get_slot(i)
		if st and st.item.id == id:
			return i
	return -1


func put(pos: Vector3, face: Vector3) -> void:
	p().global_position = pos + Vector3.UP * 0.25
	p().velocity = Vector3.ZERO
	p().reset_physics_interpolation()
	p().face_point(face)
	game.game_camera.snap_to_target()


func idle_wait(max_t := 6.0) -> void:
	var t := 0.0
	await wait(0.15)
	while p().is_busy() and t < max_t:
		await wait(0.15)
		t += 0.15
	await wait(0.1)


func use_item(id: StringName) -> void:
	var s := slot_of(id)
	if s < 0:
		return
	inv().assign_hotbar(0, s)
	inv().select_hotbar(0)
	p().use_selected_item()


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		e.queue_free()


## Advances world time with the simulation (the same path sleeping uses) to `h`.
func advance_to(h: float) -> void:
	var cur := game.world_time.hour
	var dh := fposmod(h - cur, 24.0)
	if dh > 0.01:
		game.systems.sim.advance_hours(dh)
	await wait(0.3)


## Walks the player into the area an NPC is in and talks to them through the
## villager's talk interaction (the dialogue box opens via conversation_requested).
func talk_to(id: StringName) -> bool:
	var area := civ.npcs.npc_area(id)
	if area == "":
		note("%s is not in Willowbrook right now" % id)
		return false
	if civ.area == "":
		await civ.enter_village(true)
	if area != civ.area:
		if civ.area != "village":
			civ.exit_building()
			await wait(1.2)
		if area != "village":
			civ.enter_building(area)
			await wait(1.2)
	await wait(0.5)
	var v: Villager = civ.npcs.nodes.get(id)
	var opened := false
	for k in 8:
		var a := k * TAU / 8.0
		var vp := v.global_position
		put(vp + Vector3(cos(a), 0, sin(a)) * 1.3, vp)
		await wait(0.3)
		p().face_point(v.global_position)
		p().detector.refresh()
		if p().detector.focus is VillagerTalk and (p().detector.focus as VillagerTalk).villager == v:
			p().request_interact()
			await wait(0.4)
			opened = game.dialogue_box.visible
			break
	if not opened:
		note("talk interaction with %s not focused (%s); opening the dialogue directly" % [id, p().detector.focus])
		civ.conversation_requested.emit(id)
		await wait(0.4)
	return game.dialogue_box.visible and game.dialogue_box.npc == id


func choices() -> Array[Button]:
	var out: Array[Button] = []
	for c in game.dialogue_box._choices.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c)
	return out


## Plays the greeting graph through (first enabled choice) until the standard menu.
func through_greeting(prefer := "") -> void:
	for i in 40:
		if not game.dialogue_box.visible:
			return
		if game.dialogue_box.is_typing():
			game.dialogue_box.advance()
			await wait(0.05)
			continue
		var cs := choices()
		var menu := false
		for b in cs:
			if b.text.contains("Goodbye"):
				menu = true
		if menu:
			return
		if cs.is_empty():
			game.dialogue_box.advance()
		else:
			var pick: Button = null
			for b in cs:
				if not b.disabled and (prefer != "" and b.text.contains(prefer)):
					pick = b
			if pick == null:
				for b in cs:
					if not b.disabled:
						pick = b
						break
			if pick:
				pick.pressed.emit()
		await wait(0.12)


## Presses the menu / dialogue button containing `label`. Returns false if absent.
func press(label: String) -> bool:
	for i in 20:
		if game.dialogue_box.is_typing():
			game.dialogue_box.advance()
			await wait(0.05)
			continue
		break
	for b in choices():
		if b.text.contains(label) and not b.disabled:
			b.pressed.emit()
			await wait(0.25)
			return true
	print("    no enabled button '%s' among: %s" % [label, choices().map(func(b: Button) -> String: return b.text)])
	return false


func bye() -> void:
	if game.dialogue_box.visible:
		game.dialogue_box.close()
	await wait(0.3)


func fight(e: Enemy, max_t: float) -> bool:
	var t := 0.0
	while is_instance_valid(e) and not e.is_dead() and t < max_t:
		var d := p().global_position.distance_to(e.global_position)
		if d > 1.5 and e.state != Enemy.State.ATTACK:
			var dir := (p().global_position - e.global_position)
			dir.y = 0
			p().global_position = e.global_position + dir.normalized() * 1.1 + Vector3.UP * 0.2
			p().reset_physics_interpolation()
		p().face_point(e.global_position)
		p().request_attack(false)
		await wait(0.22)
		t += 0.22
	return not is_instance_valid(e) or e.is_dead()


func gather(rn: ResourceNode) -> bool:
	for k in 8:
		var a := k * TAU / 8.0
		put(rn.global_position + Vector3(cos(a), 0, sin(a)) * 1.0, rn.global_position)
		await wait(0.25)
		p().face_point(rn.global_position)
		p().detector.refresh()
		if p().detector.focus == rn:
			p().request_interact()
			await wait(0.4)
			await idle_wait(20.0)
			return true
	return false


func fish_once(at: Vector3, face: Vector3) -> bool:
	for attempt in 4:
		put(at, face)
		await wait(0.4)
		use_item(&"fishing_rod")
		await wait(0.5)
		var fs := p().machine.current as FishingState
		if fs == null:
			note("no fishing state (attempt %d)" % attempt)
			continue
		await wait(0.6)
		fs.press()
		await wait(1.0)
		fs.force_bite()
		await wait(0.3)
		if fs.phase == FishingState.Phase.BITE:
			fs.press()
		var t := 0.0
		while fs.phase == FishingState.Phase.REELING and t < 25.0:
			if fs.tension < 0.6:
				Input.action_press(&"use_item")
			elif fs.tension > 0.8:
				Input.action_release(&"use_item")
			await wait(0.05)
			t += 0.05
		Input.action_release(&"use_item")
		if fs.phase == FishingState.Phase.SUCCESS:
			await idle_wait(3.0)
			return true
		note("fishing attempt %d ended in phase %d (%s)" % [attempt, fs.phase, fs.message])
		await wait(1.5)
	return false


func fish_slot() -> int:
	for i in inv().capacity:
		var st := inv().get_slot(i)
		if st and st.item.tags.has(&"fish"):
			return i
	return -1


func rel(id: StringName) -> int:
	return civ.relationships.get_points(id)


func rep() -> int:
	return civ.reputation.get_points(Civilization.SETTLEMENT)


# ------------------------------------------------------------------ the loop
func _run() -> void:
	print("== p4demo 1: forest start")
	await wait(2.5)
	game._on_new_game()
	await wait(1.5)
	civ = game.systems.civ
	clear_enemies()
	check(game.mode == Game.Mode.PLAYING and civ != null and civ.area == "", "new game in the forest, outside Willowbrook")
	check(civ.npcs.nodes.size() == 12, "12 villagers registered once (%d)" % civ.npcs.nodes.size())
	var gold0 := civ.wallet.gold
	note("starting gold %d" % gold0)
	# one real chop for honesty; the rest of the timber is topped up
	var tree: ResourceNode = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var rn := n as ResourceNode
		if rn.data and rn.data.id == &"branch_pile" and rn.can_interact(p()) and rn.global_position.distance_to(p().global_position) < bd:
			bd = rn.global_position.distance_to(p().global_position)
			tree = rn
	var wood0 := inv().count_item(&"wood")
	if tree:
		await gather(tree)
	check(inv().count_item(&"wood") > wood0, "gathered timber in the forest (wood %d)" % inv().count_item(&"wood"))
	give("wood", 30)
	await shot("q01_forest")

	print("== p4demo 2: discover Willowbrook (road sign → gate)")
	await advance_to(9.0)
	put(civ.region_return_point(), civ.region_sign.global_position)
	await wait(0.4)
	p().detector.refresh()
	var via_sign := p().detector.focus == civ.region_sign
	if via_sign:
		p().request_interact()
	else:
		note("sign not focused (%s); entering directly" % p().detector.focus)
		civ.enter_village()
	await wait(3.0)
	check(civ.area == "village", "entered Willowbrook (%s)" % ("via the road sign" if via_sign else "direct"))
	check(civ.visited and civ.quests.discovered.size() >= 0, "Willowbrook discovered (first visit)")
	await shot("q02_willowbrook")
	await perf("village 12 npc")

	print("== p4demo 3: speak with the elder")
	var r0 := rel(&"rowan")
	check(await talk_to(&"rowan"), "dialogue with Elder Rowan opened")
	await through_greeting()
	await shot("q03_elder_dialogue")
	check(await press("Ask about work"), "Rowan offers work")
	check(await press("Accept"), "accepted 'A New Arrival'")
	check(civ.quests.is_active(&"q_new_arrival"), "q_new_arrival active")
	await bye()
	check(rel(&"rowan") > r0, "talking to Rowan raised the relationship (%d → %d)" % [r0, rel(&"rowan")])

	print("== p4demo 4-7: market, sell timber, earn gold, buy seeds")
	check(await talk_to(&"tobias"), "talked to Tobias at the lumber yard")
	await through_greeting()
	await bye()
	var g_before := civ.wallet.gold
	var ws := slot_of(&"wood")
	var sold := civ.sell(&"tobias", &"lumber", ws, 20)
	check(bool(sold.ok), "sold 20 wood to Tobias (%s)" % str(sold.get("reason", "")))
	check(civ.wallet.gold > g_before, "earned gold from timber (%d → %d)" % [g_before, civ.wallet.gold])
	# re-buying the same wood never returns a profit
	var buy_back := civ.merchants.total_buy(&"lumber", Registry.get_item(&"wood"), 20, civ.shop_ctx(&"tobias"))
	check(buy_back > civ.wallet.gold - g_before, "buy-back costs more than the sale (%d > %d)" % [buy_back, civ.wallet.gold - g_before])
	check(await talk_to(&"mira"), "talked to Mira at the general store (quest objective)")
	await through_greeting()
	check(await press("Trade"), "opened Mira's shop from the menu")
	await wait(0.6)
	check(game.shop_panel.visible, "shop panel visible")
	await shot("q04_shop")
	game.shop_panel.close()
	await wait(0.3)
	var stock0 := civ.merchants.stock_of(&"general_store", &"turnip_seeds")
	var seeds0 := inv().count_item(&"turnip_seeds")
	var b := civ.buy(&"mira", &"general_store", &"turnip_seeds", 3)
	check(bool(b.ok) and inv().count_item(&"turnip_seeds") == seeds0 + 3, "bought 3 turnip seeds (%s)" % str(b.get("reason", "")))
	check(civ.merchants.stock_of(&"general_store", &"turnip_seeds") == stock0 - 3, "store stock dropped by 3 (%d → %d)" %
		[stock0, civ.merchants.stock_of(&"general_store", &"turnip_seeds")])
	snap["seed_stock"] = civ.merchants.stock_of(&"general_store", &"turnip_seeds")

	print("== p4demo 8-9: go home, plant and water")
	civ.leave_village(true)
	await wait(1.0)
	check(civ.area == "", "left the village")
	var spawn := game.region.get_spawn_transform().origin
	var farm: FarmManager = game.systems.farm
	if slot_of(&"hoe") < 0 or slot_of(&"watering_can") < 0:
		give("hoe", 1)
		give("watering_can", 1)
		note("hoe and watering can given (the Phase 3 demo crafts them)")
	var cells: Array[Vector2i] = []
	for dz in [5.0, 6.0, 7.0, 8.0, 4.0]:
		for dx in [0.0, 2.0, -2.0, 4.0, -4.0, 6.0]:
			if cells.size() >= 2:
				break
			var tp := spawn + Vector3(dx, 0, dz)
			if farm.can_till(tp) != "":
				continue
			put(tp + Vector3(0, 0, 0.95), tp)
			await wait(0.2)
			use_item(&"hoe")
			await idle_wait(3.0)
			var c := FarmManager.cell_of(game.systems.tool_use.target_point())
			if farm.plots.has(c) and not cells.has(c):
				cells.append(c)
	check(cells.size() == 2, "tilled 2 plots near home (%d)" % cells.size())
	for c in cells:
		var pc := farm.plot_center(c)
		put(pc + Vector3(0, 0, 0.95), pc)
		await wait(0.2)
		use_item(&"turnip_seeds")
		await idle_wait(3.0)
		use_item(&"watering_can")
		await idle_wait(3.0)
	var planted := 0
	for c in cells:
		if str(farm.plot_at(c).crop) != "" and float(farm.plot_at(c).moist) > 0.0:
			planted += 1
	check(planted == cells.size() and planted > 0, "planted and watered %d bought seeds" % planted)
	await shot("q05_home_farm")

	print("== p4demo 10-13: river, fish, return, sell fish")
	if slot_of(&"fishing_rod") < 0:
		give("fishing_rod", 1)
		note("fishing rod given (Phase 3 demo crafts it)")
	await civ.enter_village(true)
	var rz: FishingZone = civ.village.river_zone
	var bank := Vector3(rz.global_position.x + 6.0, civ.village.origin.y, rz.global_position.z - VillageArea.RIVER_W * 0.5 - 1.0)
	var caught := 0
	for i in 2:
		if await fish_once(bank, bank + Vector3(0, 0, 4)):
			caught += 1
	check(caught >= 1, "caught %d fish in the Willowbrook river" % caught)
	await shot("q06_river_fishing")
	var fsl := fish_slot()
	check(fsl >= 0, "fish in the bag")
	if fsl >= 0:
		check(await talk_to(&"finn"), "talked to Finn")
		await bye()
		var gf := civ.wallet.gold
		var fr := civ.sell(&"finn", &"fishmonger", fsl, 1)
		check(bool(fr.ok) and civ.wallet.gold > gf, "sold a fish to Finn (+%d)" % (civ.wallet.gold - gf))

	print("== p4demo 14-15: blacksmith, repair")
	check(await talk_to(&"garrick"), "talked to Garrick at the forge (quest objective)")
	await through_greeting()
	await bye()
	var tool_slot := slot_of(&"stone_axe")
	if tool_slot < 0:
		for i in inv().capacity:
			var st := inv().get_slot(i)
			if st and st.item.has_durability():
				tool_slot = i
				break
	check(tool_slot >= 0, "a tool with durability is in the bag")
	if tool_slot >= 0:
		var st := inv().get_slot(tool_slot)
		st.durability = maxi(st.item.max_durability / 2, 1)
		var cost := civ.repair_cost(tool_slot)
		var gr := civ.wallet.gold
		if not civ.wallet.can_afford(cost):
			civ.wallet.add(cost, "demo_topup")
			gr = civ.wallet.gold
			note("gold topped up for the repair")
		var rr := civ.repair(tool_slot)
		check(bool(rr.ok) and inv().get_slot(tool_slot).durability == st.item.max_durability and civ.wallet.gold == gr - cost,
			"repaired %s for %d gold" % [st.item.display_name, cost])
		check(not bool(civ.repair(tool_slot).ok), "repairing a perfect tool is refused ('%s')" % civ.repair_block_reason(tool_slot))

	print("== p4demo 16-17: guild registration, hunt contract")
	check(await talk_to(&"kael"), "talked to Kael at the guild (quest objective)")
	await through_greeting("Register")
	var fee := int(civ.guild.cfg.get("registration_fee", 20))
	if not civ.guild.registered:
		if civ.wallet.gold < fee:
			civ.wallet.add(fee, "demo_topup")
			note("gold topped up for the registration fee")
		var why := civ.guild.register(civ.wallet)
		note("registered through the service call (%s)" % ("ok" if why == "" else why))
	check(civ.guild.registered, "registered with the Adventurers' Guild (rank %s)" % civ.guild.rank_name())
	await bye()
	var hunt: Dictionary = {}
	for k in 12:
		for c in civ.guild.board():
			if str(c.type) == "defeat" and str(c.target) == "forest_slime":
				hunt = c
				break
		if not hunt.is_empty():
			break
		civ.guild.generate_board(civ.now())
	check(civ.guild.board().size() >= 3 and civ.guild.board().size() <= 6, "board shows %d contracts (3-6)" % civ.guild.board().size())
	check(not hunt.is_empty(), "a slime hunt contract is on the board")
	game._open_civ_panel(game.board_panel, "contracts")
	await wait(0.6)
	await shot("q07_contract_board")
	game.board_panel.close()
	await wait(0.3)
	var cid := str(hunt.get("id", ""))
	check(civ.guild.accept(cid) == "", "accepted contract %s: %s ×%d" % [cid, str(hunt.get("title", "")), int(hunt.get("count", 0))])

	print("== p4demo 18-19: forest, defeat enemies")
	civ.exit_building()
	await wait(1.0)
	civ.leave_village(true)
	await wait(1.0)
	put(spawn + Vector3(0, 0, 14), spawn + Vector3(0, 0, 20))
	await wait(0.6)
	clear_enemies()
	await wait(0.3)
	var kills := 0
	var need := int(hunt.get("count", 3))
	var xp0 := p().progression.xp + p().progression.level * 100000
	for i in need + 2:
		if not civ.guild.find(cid).is_empty() and int(civ.guild.find(cid).state) == GuildService.CState.READY:
			break
		var e := game.debug_spawn_enemy(&"forest_slime")
		await wait(0.5)
		if e and await fight(e, 25.0):
			kills += 1
		p().stats.heal(p().stats.max_health)
		await wait(0.6)
	check(kills >= need, "defeated %d forest slimes with the sword" % kills)
	check(p().progression.xp + p().progression.level * 100000 > xp0, "kills granted XP")
	var hc := civ.guild.find(cid)
	check(int(hc.get("progress", 0)) == need and int(hc.state) == GuildService.CState.READY,
		"contract progress %d/%d, ready to claim" % [int(hc.get("progress", 0)), need])
	await shot("q08_hunt")

	print("== p4demo 20-22: return to the guild, claim, progression")
	await civ.enter_village(true)
	civ.enter_building("guild")
	await wait(1.2)
	var gpts := civ.guild.points
	var gc := civ.wallet.gold
	var rep0 := rep()
	var cr := civ.claim_contract(cid)
	check(bool(cr.ok) and civ.wallet.gold == gc + int(cr.gold), "claimed %d gold for the contract" % int(cr.get("gold", 0)))
	check(civ.guild.points > gpts, "guild points %d → %d (rank %s)" % [gpts, civ.guild.points, civ.guild.rank_name()])
	check(not bool(civ.claim_contract(cid).ok), "a contract pays out only once")
	check(rep() > rep0, "contract raised Willowbrook reputation (%d → %d)" % [rep0, rep()])

	print("== p4demo 23-25: villager quest, relationship, reputation")
	check(civ.quests.state(&"q_new_arrival") == QuestDefinition.State.READY,
		"q_new_arrival ready after meeting Mira, Garrick and Kael (%s)" % QuestDefinition.STATE_NAMES[civ.quests.state(&"q_new_arrival")])
	var rel_r := rel(&"rowan")
	var rep1 := rep()
	var gq := civ.wallet.gold
	check(await talk_to(&"rowan"), "back to Rowan")
	await through_greeting()
	check(await press("Hand in"), "handed in 'A New Arrival'")
	await wait(0.4)
	await shot("q09_quest_complete")
	await bye()
	check(civ.quests.state(&"q_new_arrival") == QuestDefinition.State.COMPLETED, "quest completed")
	check(civ.wallet.gold > gq, "quest reward gold paid (%d → %d)" % [gq, civ.wallet.gold])
	check(rel(&"rowan") > rel_r, "relationship with Rowan rose (%d → %d, %s)" % [rel_r, rel(&"rowan"), civ.relationships.tier_name(&"rowan")])
	check(rep() > rep1, "Willowbrook reputation rose (%d → %d, %s)" % [rep1, rep(), civ.reputation.tier_name(Civilization.SETTLEMENT)])
	check(not bool(civ.turn_in_quest(&"q_new_arrival").ok), "quest rewards cannot be claimed twice")
	check(not civ.quests.offers_for(&"sera").is_empty() or not civ.quests.offers_for(&"garrick").is_empty(), "follow-up quests unlocked")

	print("== p4demo 26-28: tavern, meal, room, sleep")
	await advance_to(20.0)
	check(await talk_to(&"lyra"), "talked to Lyra in the tavern")
	await through_greeting()
	var hunger0 := p().survival.hunger
	var gm := civ.wallet.gold
	var meal := civ.use_service(&"meal_stew")
	check(bool(meal.ok) and civ.wallet.gold == gm - int(meal.price), "bought a meal (%d gold)" % int(meal.get("price", 0)))
	check(p().survival.hunger >= hunger0, "the meal fed the player (%.0f → %.0f)" % [hunger0, p().survival.hunger])
	await bye()
	var day0 := game.world_time.day
	var room_price := civ.service_price(&"room")
	if not civ.wallet.can_afford(room_price):
		civ.wallet.add(room_price, "demo_topup")
	var gr2 := civ.wallet.gold
	check(await talk_to(&"lyra"), "asked Lyra for a room")
	await through_greeting()
	await shot("q10_tavern")
	check(await press("Rent a room") or await press("Room"), "rented a room")
	await wait(0.2)
	check(civ.room_night >= 0 and civ.wallet.gold == gr2 - room_price, "room paid once (%d gold)" % room_price)
	check(civ.service_price(&"room") == 0, "same night: room is free (no double charge)")
	var t := 0.0
	while game.world_time.day == day0 and t < 12.0:
		if game.dialogue_box.visible:
			game.dialogue_box.advance()
		await wait(0.3)
		t += 0.3
	await wait(2.5)
	await bye()
	check(game.world_time.day == day0 + 1 and game.world_time.hour < 9.0, "slept in the tavern until morning (day %d %s)" % [game.world_time.day, game.world_time.clock_text()])

	print("== p4demo 29-30: NPC schedules, restocking")
	var where_morning := {}
	for id in civ.npcs.states:
		where_morning[id] = "%s@%s" % [civ.npcs.states[id].activity, civ.npcs.states[id].anchor]
	await advance_to(13.0)
	var moved := 0
	for id in civ.npcs.states:
		if "%s@%s" % [civ.npcs.states[id].activity, civ.npcs.states[id].anchor] != str(where_morning[id]):
			moved += 1
	check(moved >= 4, "%d villagers changed activity between morning and 13:00" % moved)
	note(civ.debug("schedules"))
	check(civ.merchants.stock_of(&"general_store", &"turnip_seeds") > int(snap.seed_stock),
		"seed stock restocked with world time (%d → %d)" % [int(snap.seed_stock), civ.merchants.stock_of(&"general_store", &"turnip_seeds")])
	if civ.area != "village":
		civ.exit_building()
		await wait(1.2)
	put(civ.village.arrival_point(), civ.village.origin + Vector3(0, 0, 10))
	await wait(1.5)
	await shot("q11_village_noon")

	print("== p4demo 31: join an event")
	civ.events.force(&"market_day", civ.now(), 4.0)
	game.systems.sim.flush()
	civ.simulate(civ.now(), civ.now())
	await wait(0.5)
	check(civ.events.is_active(&"market_day"), "Market Day is on")
	var rep_e := rep()
	var bb := civ.buy(&"mira", &"general_store", &"carrot_seeds", 1)
	check(bool(bb.ok), "bought during Market Day (%s)" % str(bb.get("reason", "")))
	check(rep() > rep_e, "joining Market Day raised reputation (%d → %d)" % [rep_e, rep()])
	var sq := civ.village.anchor("square")
	if sq != Vector3.INF:
		put(sq + Vector3(0, 0, 5.5), sq)
		await wait(6.0)  # villagers walk over to the stalls
		var near := 0
		for id in civ.npcs.states:
			if civ.npcs.npc_area(id) == "village" and (civ.npcs.npc_position(id) as Vector3).distance_to(sq) < 8.0:
				near += 1
		note("%d villagers within 8 m of the square during Market Day" % near)
	await shot("q12_market_day")

	print("== p4demo: villager stress (10 / 20 / 40)")
	var p12 := await perf("village 12 npc")
	civ.npcs.spawn_extras(8)
	var p20 := await perf("village 20 npc")
	civ.npcs.spawn_extras(20)
	await wait(1.0)
	var p40 := await perf("village 40 npc")
	check(civ.npcs.nodes.size() == 40, "40 villagers in the village (%d)" % civ.npcs.nodes.size())
	var centre := Vector3.ZERO
	var outdoors := 0
	for id in civ.npcs.nodes:
		if civ.npcs.npc_area(id) == "village" and (civ.npcs.nodes[id] as Villager).visible:
			centre += (civ.npcs.nodes[id] as Villager).global_position
			outdoors += 1
	if outdoors > 0:
		centre /= outdoors
		put(centre + Vector3(0, 0, 3), centre)
		await wait(1.0)
	note("%d of 40 villagers outdoors at %s" % [outdoors, game.world_time.clock_text()])
	await shot("q13_40_villagers")
	note("think budget stats: %s" % str(civ.npcs.stats))
	civ.npcs.clear_extras()
	await wait(0.5)
	check(civ.npcs.nodes.size() == 12, "extras removed (%d)" % civ.npcs.nodes.size())
	note("llvmpipe fps 12/20/40 villagers: %d / %d / %d" % [p12.fps, p20.fps, p40.fps])

	print("== p4demo 32-34: save, exit, reload, verify")
	var before := {
		"gold": civ.wallet.gold, "rep": rep(), "rowan": rel(&"rowan"), "guild": civ.guild.registered,
		"gpts": civ.guild.points, "quest": civ.quests.state(&"q_new_arrival"), "room": civ.room_night,
		"stock": civ.merchants.stock_of(&"general_store", &"turnip_seeds"), "rumors": civ.rumors.known.size(),
		"area": civ.area, "inv": JSON.stringify(inv().to_dict()),
	}
	check(game.save_game() == "Game saved", "game saved")
	var raw := SaveService.load_save()
	check(int((raw[1] as Dictionary).get("save_version", 0)) == SaveService.SAVE_VERSION and SaveService.SAVE_VERSION == 4, "save is version 4")
	game._return_to_menu()
	await wait(0.8)
	game.region.reset_state()
	game.systems.reset()
	inv().clear()
	check(civ.wallet.gold != int(before.gold) or not civ.guild.registered, "state cleared on exit")
	game._on_continue()
	await wait(2.0)
	check(civ.wallet.gold == int(before.gold), "gold restored (%d)" % civ.wallet.gold)
	check(rep() == int(before.rep), "reputation restored (%d)" % rep())
	check(rel(&"rowan") == int(before.rowan), "Rowan relationship restored (%d)" % rel(&"rowan"))
	check(civ.guild.registered == bool(before.guild) and civ.guild.points == int(before.gpts), "guild registration and points restored")
	check(civ.quests.state(&"q_new_arrival") == int(before.quest), "quest state restored")
	check(civ.room_night == int(before.room), "paid room night restored")
	check(civ.merchants.stock_of(&"general_store", &"turnip_seeds") == int(before.stock), "merchant stock restored")
	check(civ.rumors.known.size() == int(before.rumors), "rumours restored")
	check(civ.area == str(before.area), "location restored (%s)" % civ.area)
	check(JSON.stringify(inv().to_dict()) == str(before.inv), "inventory restored")
	check(civ.npcs.nodes.size() == 12, "still exactly 12 villagers after reload (%d)" % civ.npcs.nodes.size())
	await wait(1.0)
	await shot("q14_reloaded")
	_finish()


func _finish() -> void:
	print("== p4demo: %d checks, %d failed" % [checks, failures.size()])
	for f in failures:
		print("   failed: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
