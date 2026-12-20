extends Node
## Backdrop forest: the baked atlas cards beyond the clearing become grove
## trees (BackdropTrees). Needs a display (MultiMesh buffers are not kept
## headless):
##   xvfb-run -a godot --audio-driver Dummy --rendering-method gl_compatibility \
##     --resolution 1280x720 res://tests/smoke/backdrop_probe.tscn -- [--shots=DIR]
## Exits with the number of failed checks.
var game: Game
var failures := 0
var shots := ""

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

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

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "73"
	game._on_new_game()
	await frames(20)
	print("== backdrop trees")
	var backdrop: Node3D = game.region.get_node("Backdrop")
	var rects := BackdropTrees.atlas_rects()
	check(rects.size() == BackdropTrees.IDS.size(), "atlas rects rebuilt for %d species" % rects.size())
	var chunks := 0
	var cards := 0
	var groves := 0
	var placed_ok := true
	for child in backdrop.get_children():
		if not child.has_meta(&"cards"): continue
		chunks += 1
		var mmi := child as MultiMeshInstance3D
		cards += int(mmi.get_meta(&"cards"))
		for g in mmi.get_node("Grove").get_children():
			groves += (g as MultiMeshInstance3D).multimesh.instance_count
		# every grove tree stands inside its card's footprint, at the card's foot
		var mm := mmi.multimesh
		for i in mini(mm.instance_count, 12):
			var t := mm.get_instance_transform(i)
			var id := BackdropTrees.species(rects, mm.get_instance_custom_data(i).r)
			var base: Array = BackdropTrees.base_of(t, rects[id])
			var p: Vector3 = base[0]
			var h := t.basis.y.length()
			var w := absf(t.basis.x.x)
			if absf(p.x - t.origin.x) > w or p.y < t.origin.y or p.y > t.origin.y + h * 0.5:
				placed_ok = false
	check(chunks > 0 and cards > 0, "%d backdrop chunks upgraded (%d trees)" % [chunks, cards])
	check(groves == cards, "one grove tree per card (%d / %d)" % [groves, cards])
	check(placed_ok, "grove trees stand at their card's foot")
	var hidden_south := 0
	for child in backdrop.get_children():
		if child is MultiMeshInstance3D and not child.visible and child.has_meta(&"cards"): hidden_south += 1
	check(hidden_south == 0, "trimmed southern chunks are left alone")
	var any: MultiMeshInstance3D = null
	for child in backdrop.get_children():
		if child.has_meta(&"cards"):
			any = child
			break
	Settings.set_quality(Settings.Quality.LOW)
	await frames(2)
	check(any.multimesh.visible_instance_count == -1 and not any.get_node("Grove").visible, "Low quality shows the cards")
	var spots := [["north", Vector3(0, 0, -30)], ["west", Vector3(-34, 0, 0)]]
	for spot in spots:
		var at: Vector3 = spot[1]
		game.systems._teleport(at + Vector3.UP * 4.0)
		await frames(40)
		await shot("backdrop_%s_cards" % spot[0])
		Settings.set_quality(Settings.Quality.HIGH)
		await frames(2)
		await shot("backdrop_%s_groves" % spot[0])
		Settings.set_quality(Settings.Quality.LOW)
		await frames(2)
	Settings.set_quality(Settings.Quality.HIGH)
	await frames(2)
	check(any.multimesh.visible_instance_count == 0 and any.get_node("Grove").visible, "other presets show grove trees")
	print("BACKDROP failures ", failures)
	get_tree().quit(failures)
