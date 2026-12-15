extends Node
## Dev probe: boots the game, visits Willowbrook and captures screenshots.
##   godot --path . res://tests/smoke/village_probe.tscn -- --out=DIR

var game: Game
var out_dir := "user://probe"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	SaveService.delete_save()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	_run.call_deferred()


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("  shot ", name, "  fps=", Performance.get_monitor(Performance.TIME_FPS),
		" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _run() -> void:
	await wait(2.0)
	game._on_new_game()
	await wait(1.0)
	var civ := game.systems.civ
	var p := game.player
	print("sign at ", civ.region_sign.global_position if civ.region_sign else Vector3.INF)
	p.global_position = civ.region_return_point()
	game.game_camera.snap_to_target()
	await wait(1.0)
	await shot("p00_region_sign")
	await civ.enter_village(true)
	await wait(1.5)
	await shot("p01_arrival")
	if "--ui" in OS.get_cmdline_user_args():
		await _ui(civ)
		get_tree().quit()
		return
	var v := civ.village
	for k in ["square", "store_door", "smithy_door", "tavern_door", "guild_door", "dock", "stage", "farm_a", "windmill"]:
		var at := v.anchor(k)
		if at == Vector3.INF:
			print("  no anchor ", k)
			continue
		p.global_position = at + Vector3(0, 0.3, 2.0)
		game.game_camera.snap_to_target()
		await wait(1.2)
		await shot("p02_" + k)
	for a in ["store", "smithy", "tavern", "guild"]:
		await civ.enter_building(a)
		await wait(1.5)
		await shot("p03_" + a)
		await civ.exit_building()
		await wait(0.5)
	game.world_time.set_hour(21.0)
	game.systems.sim.flush()
	p.global_position = v.anchor("square") + Vector3(0, 0.3, 2.0)
	game.game_camera.snap_to_target()
	await wait(1.5)
	await shot("p04_night")
	print("npc states:")
	for id in civ.npcs.states:
		var st: Dictionary = civ.npcs.states[id]
		print("  ", id, " ", st.area, " ", st.anchor, " ", st.activity, " hidden=", st.hidden)
	get_tree().quit()


func _ui(civ: Civilization) -> void:
	var p := game.player
	p.global_position = civ.village.anchor("square") + Vector3(0, 0.3, 2.0)
	game.game_camera.snap_to_target()
	await wait(1.0)
	game._open_civ_panel(game.dialogue_box, &"rowan")
	await wait(1.2)
	await shot("u01_dialogue_typing")
	for i in 6:
		game.dialogue_box.advance()
		await wait(0.4)
	await shot("u02_dialogue_menu")
	game.dialogue_box.close()
	await wait(0.3)
	for id in [&"wood", &"stone", &"fiber"]:
		p.inventory.add_item(Registry.get_item(id), 12)
	game._open_civ_panel(game.shop_panel, [&"mira", "buy"])
	await wait(0.8)
	await shot("u03_shop_buy")
	game.shop_panel._set_tab("sell")
	await wait(0.4)
	await shot("u04_shop_sell")
	game.shop_panel.close()
	civ.wallet.add(100, "debug")
	civ.guild.register(civ.wallet)
	civ.guild.generate_board(civ.now())
	game._open_civ_panel(game.board_panel, "contracts")
	await wait(0.8)
	await shot("u05_contracts")
	game.board_panel.close()
	game._open_civ_panel(game.board_panel, "notice")
	await wait(0.8)
	await shot("u06_notice")
	game.board_panel.close()
	civ.accept_quest(&"q_new_arrival")
	game._open_civ_panel(game.journal_panel, "Quests")
	await wait(0.8)
	await shot("u07_journal")
	game.journal_panel._set_tab("Map")
	await wait(0.5)
	await shot("u08_map")
	game.journal_panel.close()
	await wait(0.6)
	await shot("u09_hud_tracker")
