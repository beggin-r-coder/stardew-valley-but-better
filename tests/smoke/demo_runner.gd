extends Node
## Phase 2 gameplay demo: plays the required sequence on the real game scene with
## scripted input and checks every step:
##   spawn -> gather -> craft axe -> chop -> craft pickaxe -> mine -> craft sword ->
##   equip -> fight a slime -> dodge a boar charge and defeat it -> discover the ruins
##   and open the reward cache -> rest at a campfire (checkpoint + save) -> "exit"
##   (reset the world) -> continue from the save and verify everything came back.
## Also exercises death -> respawn at the checkpoint.
## Run (needs a display; xvfb-run on Linux):
##   godot --path . res://tests/smoke/demo_runner.tscn -- --out=/tmp/demo
## Exit code 0 when every check passes.
##
## Combat is driven through the same entry points as real input (attack / dodge
## buffer, movement actions); positions are set directly between steps to keep the
## run short. Timing on a software renderer is slow, so waits are generous.

var game: Game
var out_dir := "user://demo"
var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	# watchdog: a script error aborts the coroutine; fail instead of hanging
	get_tree().create_timer(540.0, true, false, true).timeout.connect(func() -> void:
		print("== demo: WATCHDOG timeout after %d checks (%d failed)" % [checks, failures.size()])
		get_tree().quit(2))
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name)


func perf(label: String) -> void:
	await wait(0.6)
	print("  perf %-14s fps=%d draw_calls=%d objects=%d nodes=%d enemies=%d" % [label,
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		get_tree().get_nodes_in_group(&"enemies").size()])


func p() -> Player:
	return game.player


func nearest(pred: Callable) -> ResourceNode:
	var best: ResourceNode = null
	var bd := INF
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var rn := n as ResourceNode
		if pred.call(rn):
			var d := rn.global_position.distance_to(p().global_position)
			if d < bd:
				bd = d
				best = rn
	return best


func gather(rn: ResourceNode) -> bool:
	for k in 8:
		var a := k * TAU / 8.0
		p().global_position = rn.global_position + Vector3(cos(a), 0, sin(a)) * 1.0 + Vector3.UP * 0.3
		p().reset_physics_interpolation()
		await wait(0.25)
		p().face_point(rn.global_position)
		p().detector.refresh()
		if p().detector.focus == rn:
			p().request_interact()
			await wait(0.5)
			var t := 0.0
			while p().is_busy() and t < 20.0:
				await wait(0.25)
				t += 0.25
			await wait(0.3)
			return true
	return false


func craft(id: String, station: StringName = &"") -> bool:
	var rec := load("res://data/recipes/%s.tres" % id) as CraftingRecipe
	var ok := CraftingService.craft(rec, p().inventory, station) == CraftingService.Result.OK
	if ok:
		game._on_crafted(rec)
	return ok


func slot_of(id: StringName) -> int:
	for i in p().inventory.capacity:
		var st := p().inventory.get_slot(i)
		if st and st.item.id == id:
			return i
	return -1


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		e.queue_free()


## Attacks `e` with light combos until it dies (or time runs out).
func fight(e: Enemy, max_t: float, dodge_charges := false) -> Dictionary:
	var t := 0.0
	var dodged := 0
	var hp_before := p().stats.health
	while is_instance_valid(e) and not e.is_dead() and t < max_t:
		if dodge_charges and e.state == Enemy.State.PREPARE:
			# dodge sideways out of the telegraphed lane just before the charge
			await wait(maxf(e.def.telegraph_time - e.state_t - 0.12, 0.0))
			var side := Vector3(-e._attack_dir.z, 0, e._attack_dir.x)
			p().face_point(p().global_position + side)
			Input.action_press("move_right")
			p().request_dodge()
			await wait(0.08)
			Input.action_release("move_right")
			dodged += 1
			await wait(0.5)
			t += 0.6
			continue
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
	return {"dead": is_instance_valid(e) and e.is_dead() or not is_instance_valid(e), "time": t,
		"dodged": dodged, "hp_lost": hp_before - p().stats.health}


func _run() -> void:
	print("== demo: boot")
	await wait(2.5)
	game._on_new_game()
	await wait(1.5)
	clear_enemies()
	check(game.mode == Game.Mode.PLAYING, "new game")
	for d in get_tree().get_nodes_in_group(&"discoveries"):
		(d as DiscoveryArea).discovered.connect(func(a: DiscoveryArea) -> void:
			print("    [discovered] %s at player %s" % [a.title, p().global_position]))
	check(p().progression.level == 1 and p().equipment.items.is_empty(), "fresh character: level 1, nothing equipped")
	await shot("d01_spawn")
	await perf("spawn")

	print("== demo: gather")
	var inv := p().inventory
	var got := 0
	for i in 4:
		var n := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"branch_pile" and r.can_interact(p()))
		if n and await gather(n):
			got += 1
	for i in 3:
		var n := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"fiber_grass" and r.can_interact(p()))
		if n:
			await gather(n)
	check(inv.count_item(&"wood") >= 3 and inv.count_item(&"fiber") >= 2,
		"gathered wood %d, fibre %d" % [inv.count_item(&"wood"), inv.count_item(&"fiber")])
	var xp_after_gather := p().progression.xp
	check(xp_after_gather > 0, "gathering grants XP (%d)" % xp_after_gather)

	print("== demo: craft axe, chop")
	# top up so the run never depends on which nodes were nearby
	inv.add_item(Registry.get_item(&"wood"), maxi(0, 3 - inv.count_item(&"wood")))
	inv.add_item(Registry.get_item(&"fiber"), maxi(0, 2 - inv.count_item(&"fiber")))
	check(craft("wooden_axe"), "craft wooden axe by hand")
	check(p().progression.has_claimed("craft_wooden_axe"), "first craft grants one-time XP")
	var tree := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"young_tree" and r.can_interact(p()))
	check(tree != null, "a choppable tree is reachable with the axe")
	if tree:
		var w := inv.count_item(&"wood")
		check(await gather(tree), "chop focus on tree")
		await shot("d02_chopped")
		check(inv.count_item(&"wood") > w and tree.is_depleted(), "tree felled for wood (%d -> %d)" % [w, inv.count_item(&"wood")])

	print("== demo: pickaxe, mine")
	game.teleport("Cottage")
	await wait(0.8)
	inv.add_item(Registry.get_item(&"stone"), 6)
	inv.add_item(Registry.get_item(&"fiber"), 6)
	check(craft("rope") and craft("stone_pickaxe", &"workbench"), "craft rope and stone pickaxe at the workbench")
	var rock := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"stone_node" and r.can_interact(p()))
	if rock:
		var s := inv.count_item(&"stone")
		await gather(rock)
		check(inv.count_item(&"stone") > s, "mined stone with the pickaxe")
	var iron := nearest(func(r: ResourceNode) -> bool: return r.data.id == &"iron_deposit" and r.can_interact(p()))
	check(iron != null, "iron deposit is minable with a pickaxe")

	print("== demo: sword, equip")
	inv.add_item(Registry.get_item(&"wood"), 4)
	inv.add_item(Registry.get_item(&"fiber"), 2)
	check(craft("wooden_sword"), "craft wooden sword")
	check(p().equipment.equip_from_inventory(slot_of(&"wooden_sword")) == "", "equip wooden sword")
	check(p().equipment.weapon() != null and p().equipment.weapon().id == &"wooden_sword", "sword in main hand")
	game._open_panel(game.inventory_panel)
	await wait(0.6)
	await shot("d03_equipment")
	game.inventory_panel.close()
	await wait(0.3)

	print("== demo: slime fight")
	game.teleport("Spawn")
	await wait(0.4)
	p().global_position += Vector3(0, 0, 14)  # out of the safe clearing
	p().reset_physics_interpolation()
	await wait(0.6)
	clear_enemies()
	var xp0 := p().progression.xp + p().progression.level * 10000
	var slime := game.debug_spawn_enemy(&"forest_slime")
	await wait(0.6)
	check(slime != null, "slime spawned")
	if slime:
		await shot("d04_slime")
		var r := await fight(slime, 25.0)
		check(r.dead, "slime defeated with the sword in %.1f s (hp lost %.0f)" % [r.time, r.hp_lost])
		await wait(1.0)
		check(p().progression.xp + p().progression.level * 10000 > xp0, "slime kill grants XP")
		check(get_tree().get_nodes_in_group(&"world_drops").size() > 0 or inv.count_item(&"slime_gel") > 0, "slime drops loot")
		await shot("d05_slime_loot")
		# loot pickup: walk onto the drops
		for d in get_tree().get_nodes_in_group(&"world_drops"):
			if not is_instance_valid(d):
				continue
			p().global_position = (d as Node3D).global_position + Vector3.UP * 0.2
			await wait(0.6)
		check(inv.count_item(&"slime_gel") > 0, "slime gel picked up")

	print("== demo: boar with dodge")
	clear_enemies()
	await wait(0.3)
	var boar := game.debug_spawn_enemy(&"wild_boar")
	await wait(0.4)
	check(boar != null, "boar spawned")
	if boar:
		p().stats.revive(1.0)
		# stand at charge range and wait for the telegraph, then dodge sideways
		var dodged := 0
		var hp0 := p().stats.health
		var t := 0.0
		boar.global_position = p().global_position + Vector3(4.5, 0.3, 0)
		boar.reset_physics_interpolation()
		while dodged == 0 and t < 15.0:
			if boar.state == Enemy.State.PREPARE:
				await shot("d06a_boar_telegraph")
				while boar.state == Enemy.State.PREPARE and boar.state_t < boar.def.telegraph_time - 0.15:
					await get_tree().physics_frame
				var side := Vector3(-boar._attack_dir.z, 0, boar._attack_dir.x)
				p().face_point(p().global_position + side)
				p().request_dodge()
				dodged = 1
				await wait(0.9)
			else:
				await wait(0.1)
				t += 0.1
		check(dodged == 1, "boar telegraphed a charge and the player dodged")
		check(p().stats.health >= hp0, "dodge avoided the charge (hp %.0f -> %.0f)" % [hp0, p().stats.health])
		var r := await fight(boar, 60.0, false)
		await shot("d06_boar")
		check(r.dead, "boar defeated in %.1f s (hp lost %.0f)" % [r.time, r.hp_lost])
		check(not p().is_dead(), "player survived the boar")
		

	print("== demo: discover ruins + cache")
	clear_enemies()
	var lvl_before := p().progression.level
	var xp_before := p().progression.xp
	game.teleport("Ruins")
	await wait(2.0)
	var ruins: DiscoveryArea = null
	for d in get_tree().get_nodes_in_group(&"discoveries"):
		if (d as DiscoveryArea).persistent_id == "discover_stone_ruins":
			ruins = d
	check(ruins != null and ruins.is_discovered, "stone ruins discovered")
	check(p().progression.has_claimed("discover_discover_stone_ruins"), "discovery XP claimed once")
	# leave and come back: the title and XP must not repeat. Measure from here:
	# the boar fight sometimes drifts into the ruins and discovers them first.
	lvl_before = p().progression.level
	xp_before = p().progression.xp
	game.teleport("Bridge")
	await wait(1.0)
	game.teleport("Ruins")
	await wait(1.5)
	check(p().progression.level == lvl_before and p().progression.xp == xp_before,
		"re-entering a discovered place grants no XP (Lv %d xp %d -> Lv %d xp %d)" % [lvl_before, xp_before, p().progression.level, p().progression.xp])
	await shot("d07_ruins_title")
	var cache: RewardCache = null
	for c in get_tree().get_nodes_in_group(&"persistent"):
		# By id: frontier landmark caches can be loaded too, in any group order.
		if c is RewardCache and (c as RewardCache).persistent_id == "ruin_cache":
			cache = c
	check(cache != null, "reward cache exists")
	if cache:
		clear_enemies()
		p().global_position = cache.global_position + Vector3(0, 0.3, 1.0)
		p().reset_physics_interpolation()
		await wait(0.4)
		p().face_point(cache.global_position)
		p().detector.refresh()
		p().request_interact()
		await wait(2.5)
		check(cache.opened, "reward cache opened")
		await shot("d08_cache")
		for d in get_tree().get_nodes_in_group(&"world_drops"):
			if not is_instance_valid(d):
				continue  # already magnetised into the bag
			p().global_position = (d as Node3D).global_position + Vector3.UP * 0.2
			p().reset_physics_interpolation()
			await wait(0.7)
		check(inv.count_item(&"stone_sword") > 0 or inv.count_item(&"healing_potion") > 0, "cache reward picked up")

	print("== demo: rest at campfire")
	clear_enemies()
	game.teleport("AbandonedCamp")
	await wait(1.0)
	clear_enemies()
	var fire: RestSpot = null
	for r in get_tree().get_nodes_in_group(&"rest_spots"):
		if r is RestSpot and (fire == null or (r as Node3D).global_position.distance_to(p().global_position) < fire.global_position.distance_to(p().global_position)):
			fire = r
	check(fire != null, "campfire rest spot found")
	if fire:
		# a threatening enemy nearby blocks resting
		p().global_position = fire.global_position + Vector3(0, 0.3, 1.2)
		p().reset_physics_interpolation()
		var guard := game.debug_spawn_enemy(&"forest_slime")
		var tt := 0.0
		while guard and not guard.is_threatening() and tt < 6.0:
			await wait(0.2)
			tt += 0.2
		check(guard != null and not fire.can_interact(p()), "rest refused while an enemy threatens ('%s')" % fire.get_block_reason(p()))
		# then: no enemies, zones paused so nothing wanders in during the test
		for z in get_tree().get_nodes_in_group(&"encounter_zones"):
			z.set_physics_process(false)
		clear_enemies()
		await wait(0.3)
		p().stats.take_damage(30.0)
		p().global_position = fire.global_position + Vector3(0, 0.3, 1.2)
		p().reset_physics_interpolation()
		await wait(0.4)
		p().face_point(fire.global_position)
		p().detector.refresh()
		check(p().detector.focus is RestSpot, "rest prompt focused (%s)" % p().detector.focus)
		p().request_interact()
		await wait(0.3)
		print("    after interact: state=%s threat=%s" % [p().machine.current_name, p().threat_nearby(9.0)])
		await wait(1.2)
		await shot("d09_resting")
		var t := 0.0
		while p().checkpoint == Vector3.INF and t < 8.0:
			await wait(0.25)
			t += 0.25
		check(p().checkpoint != Vector3.INF, "resting sets a checkpoint")
		check(p().stats.health >= p().stats.max_health - 1.0, "resting heals")
		check(SaveService.has_save(), "resting saves the game")
		for z in get_tree().get_nodes_in_group(&"encounter_zones"):
			z.set_physics_process(true)

	print("== demo: death and respawn")
	var cp := p().checkpoint
	game.teleport("Spawn")
	await wait(0.5)
	var wood_before := inv.count_item(&"wood")
	p().stats.take_damage(9999.0)
	await wait(2.0)
	var dt := 0.0
	while not game.hud.is_death_open() and dt < 4.0:
		await wait(0.25)
		dt += 0.25
	check(p().is_dead() and game.hud.is_death_open(), "death screen shown")
	check(Settings.death_penalty == 0 or inv.count_item(&"wood") <= wood_before, "death penalty applied to materials")
	await shot("d10_death")
	game._on_respawn_pressed()
	await wait(0.8)
	check(not p().is_dead() and p().global_position.distance_to(cp) < 3.0, "respawned at the checkpoint")

	print("== demo: exit and continue")
	var snap := {"level": p().progression.level, "xp": p().progression.xp,
		"weapon": p().equipment.weapon().id if p().equipment.weapon() else &"",
		"inv": JSON.stringify(inv.to_dict()), "cp": p().checkpoint}
	check(game.save_game() == "Game saved", "save")
	game._return_to_menu()
	await wait(0.8)
	# simulate a fresh session: wipe runtime state before continuing
	p().equipment.load_dict({}, Registry.item_resolver())
	p().progression.load_dict({})
	inv.clear()
	game.region.reset_state()
	await wait(0.3)
	game._on_continue()
	await wait(1.2)
	check(p().progression.level == snap.level and p().progression.xp == snap.xp, "level and XP restored")
	check(p().equipment.weapon() != null and p().equipment.weapon().id == snap.weapon, "equipped weapon restored")
	check(JSON.stringify(inv.to_dict()) == snap.inv, "inventory restored")
	check(p().checkpoint.distance_to(snap.cp) < 0.01, "checkpoint restored")
	if ruins:
		check(ruins.is_discovered, "discovery stays discovered after load")
	if cache:
		check(cache.opened, "opened cache stays opened after load")
	await shot("d11_continued")
	await perf("continued")

	print("== demo: crowd perf")
	game.teleport("Spawn")
	p().global_position += Vector3(0, 0, 14)
	await wait(0.5)
	var crowd: Array = []
	for id in [&"forest_slime", &"forest_slime", &"forest_slime", &"wild_boar", &"corrupted_spirit", &"forest_slime"]:
		var e := game.debug_spawn_enemy(id)
		if e:
			e.global_position += Vector3(randf_range(-3, 3), 0, randf_range(-2, 2))
			crowd.append(e)
	p().stats.invulnerable = true
	for i in 6:
		p().request_attack(i % 3 == 2)
		await wait(0.35)
	await perf("crowd_6")
	await shot("d12_crowd")
	var q0 := Settings.quality
	Settings.set_quality(Settings.Quality.MEDIUM)
	await wait(0.8)
	await perf("crowd_6_medium")
	Settings.set_quality(q0)
	p().stats.invulnerable = false

	SaveService.delete_save()
	print("== demo: %d checks, %d failed" % [checks, failures.size()])
	for f in failures:
		print("   - ", f)
	get_tree().quit(1 if failures.size() > 0 else 0)
