extends Node
## Regional enemy traits, per-climate caverns and the sealed vault loop.
## Run headless with a disposable XDG_DATA_HOME:
##   godot --headless --fixed-fps 30 res://tests/smoke/vault_probe.tscn
## Exits with the number of failed checks.
var game: Game
var failures := 0
var shots := ""   ## --shots=DIR captures the door and the fight (needs a display)

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().physics_frame

func shot(label: String) -> void:
	if shots == "": return
	game.hud.root.hide()
	game.game_camera.snap_to_target()
	for i in 10: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots + "/" + label + ".png")
	game.hud.root.show()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func spawn(id: String, at: Vector3) -> Enemy:
	var d := load("res://data/enemies/%s.tres" % id) as EnemyDefinition
	var e: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[d.archetype].new()
	e.setup(d, at, 8.0, 1.0)
	e.force_direct = true
	game.world.add_child(e)
	e.global_position = at
	return e

func strike(e: Enemy, amount: float) -> HitInfo:
	var h := HitInfo.new()
	h.attacker = game.player
	h.attack = AttackDefinition.new()
	h.amount = amount
	e.receive_hit(h)
	return h

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	await frames(10)
	var f := game.frontier
	var g := f.geo
	var p := game.player
	var here := g.at(Vector2(0, 60)) + Vector3.UP * 0.3
	game.systems._teleport(here)
	await frames(6)

	print("== traits")
	var lantern := spawn("bog_lantern", here + Vector3(3, 0.3, 0))
	await frames(3)
	var before := get_tree().get_nodes_in_group(&"enemies").size()
	strike(lantern, 9999.0)
	await frames(3)
	var after := get_tree().get_nodes_in_group(&"enemies").size()
	check(after == before + 1, "bog lantern splits in two (%d -> %d)" % [before, after])
	var kids := get_tree().get_nodes_in_group(&"enemies").filter(func(n: Node) -> bool: return (n as Enemy).offspring)
	check(kids.size() == 2 and (kids[0] as Enemy).def.size < 1.0, "split offspring are smaller")
	for k in kids:
		strike(k, 9999.0)
	await frames(3)
	check(get_tree().get_nodes_in_group(&"enemies").filter(func(n: Node) -> bool: return (n as Enemy).offspring).is_empty(), "offspring do not split again")

	var pearl := spawn("tide_pearl", here + Vector3(-3, 0.3, 0))
	await frames(3)
	var hp0 := pearl.stats.health
	strike(pearl, 10.0)
	var shut := hp0 - pearl.stats.health
	pearl.set_state(Enemy.State.RECOVER)
	var hp1 := pearl.stats.health
	strike(pearl, 10.0)
	var open := hp1 - pearl.stats.health
	check(shut > 0.0 and open > shut * 2.5, "tide pearl shell: %.1f shut vs %.1f while recovering" % [shut, open])
	pearl.queue_free()

	var warden := spawn("rime_warden", here + Vector3(0, 0.3, 3))
	await frames(3)
	warden._on_hit_landed(p.hurtbox)
	check(p.buffs.has(&"chilled"), "rime warden chills the player")
	check(p.stats.speed < 1.0, "chill slows the player (speed %.2f)" % p.stats.speed)
	warden.queue_free()

	var tusk := spawn("dune_tusk", here + Vector3(0, 0.3, -4)) as BoarEnemy
	await frames(3)
	tusk._charges = 1
	tusk._second = true
	check(tusk._next_cooldown() == 0.0 and tusk._recover_time() < 0.5, "dune tusk owes a quick second charge")
	tusk._charges = 2
	check(tusk._next_cooldown() > 0.5, "then cools down normally")
	tusk.queue_free()

	var wisp := spawn("star_wisp", here + Vector3(4, 0.3, 4)) as SpiritEnemy
	await frames(3)
	wisp.target = p
	var w0 := wisp.global_position
	wisp._blink()
	check(wisp.global_position.distance_to(w0) > 0.5, "star wisp blinks")
	check(wisp.has_trait("glow") and wisp.visual.get_children().any(func(n: Node) -> bool: return n is OmniLight3D), "glow trait carries a light")
	wisp.queue_free()

	print("== caverns")
	for b in Geography.BIOMES.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + b
		var base := g.cavern(Vector2i(0, 1))
		var dressed: Array = g.dress_cavern(base, b, rng)
		var counts := {}
		for row in dressed:
			for ch in (row as String):
				counts[ch] = counts.get(ch, 0) + 1
		check(Geography.connected(dressed), "%s cavern stays connected %s" % [Geography.BIOMES[b].id, str(counts)])
	var legacy := Geography.new(47, 512, PackedFloat32Array(), 2)
	check(legacy.cavern(Vector2i(0, 4)) == legacy.cavern(Vector2i(0, 4)) and not legacy.cavern(Vector2i(0, 4)).is_empty(), "generator 2 caverns unchanged path")

	print("== vault")
	var seal_index := -1
	for i in Geography.LANDMARKS.size():
		if Geography.LANDMARKS[i].id == "seal": seal_index = i
	var cell := Vector2i(999, 999)
	for y in range(1, 16):
		for x in range(-11, 4):
			var c := Vector2i(x, y)
			if cell == Vector2i(999, 999) and g.valid(c) and g.landmark(c) == seal_index: cell = c
	check(cell != Vector2i(999, 999), "found a sealed vault at %s" % str(cell))
	if cell == Vector2i(999, 999):
		await finish()
		return
	f.ensure(cell)
	game.systems._teleport(g.at(g.center(cell) + f.VAULT_DOOR + Vector2(0, 1)) + Vector3.UP * 0.3)
	await frames(8)
	var door := f.live[cell].get_node_or_null("VaultDoor") as CivInteractable
	check(door != null, "vault door built")
	check(not f.use_vault(cell, door), "closed without an offering")
	var essence := Registry.get_item(&"spirit_essence")
	p.inventory.add_item(essence, 4)
	game.world_time.set_hour(19)
	await shot("vault_door_sealed")
	check(f.use_vault(cell, door) and f.vault_state(cell).get("open", false), "offering opens the seal")
	await shot("vault_door_open")
	check(p.inventory.count_item(&"spirit_essence") == 1, "offering consumed %d essence" % f.VAULT_PRICE)
	f.use_vault(cell, door)
	await frames(8)
	check(f.vault and f.cave != null and game.systems.underground, "entered the vault arena")
	check(Geography.connected(f.vault_layout()), "arena connected")
	var boss: Enemy = null
	for e in get_tree().get_nodes_in_group(&"vault_enemies"):
		if (e as Enemy).def.boss: boss = e
	check(boss != null and f.boss_bar != null, "warden and boss bar present")
	if boss and shots != "":
		game.systems._teleport(boss.global_position + Vector3(0, 0, 5))
		await frames(20)
		game.hud.root.show()
		game.game_camera.snap_to_target()
		for i in 10: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/vault_arena.png")
		game.systems._teleport(f.VAULT_ORIGIN + MineArea.cell_center(5, 4) + Vector3(0, 0.3, 0))
		await frames(10)
		game.game_camera.snap_to_target()
		for i in 10: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/vault_corner.png")
	if boss:
		var n0 := get_tree().get_nodes_in_group(&"vault_enemies").size()
		strike(boss, boss.stats.max_health * 0.4)
		await frames(3)
		check(get_tree().get_nodes_in_group(&"vault_enemies").size() > n0, "warden summons at two thirds")
		for e in get_tree().get_nodes_in_group(&"vault_enemies"):
			if e != boss: (e as Enemy).queue_free()
		strike(boss, 99999.0)
		await frames(6)
	check(f.vault_state(cell).get("beaten", false), "vault marked beaten")
	check(p.inventory.count_item(&"spirit_charm") >= 1, "unique reward granted")
	# Save while inside, reload, and come back out.
	var data := game.build_save_data()
	check(SaveService.save(data, "vault_probe") == SaveService.Status.OK, "save inside the vault")
	var res := SaveService.load_save("vault_probe")
	game.apply_save_data(res[1])
	await frames(8)
	check(f.vault and f.cave != null, "reload resumes inside the vault")
	check(get_tree().get_nodes_in_group(&"vault_enemies").filter(func(n: Node) -> bool: return (n as Enemy).def.boss).is_empty(), "beaten warden stays gone")
	f.leave()
	await frames(6)
	check(not f.vault and not game.systems.underground, "left the vault")
	check(g.cell(p.global_position) == cell, "back at the vault door")
	var charms := p.inventory.count_item(&"spirit_charm")
	f._vault_won(cell)
	check(p.inventory.count_item(&"spirit_charm") == charms, "reward cannot be claimed twice")
	SaveService.delete_save("vault_probe")
	await finish()

func finish() -> void:
	print("VAULT failures ", failures)
	game.queue_free()
	await get_tree().process_frame
	get_tree().quit(failures)
