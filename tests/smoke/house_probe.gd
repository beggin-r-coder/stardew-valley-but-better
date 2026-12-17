extends Node
## Run with disposable XDG_DATA_HOME. Add -- --shots for in-engine captures.
var game: Game
var shots := false

func _ready() -> void:
	shots = "--shots" in OS.get_cmdline_user_args()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func capture(label: String, point: Vector3) -> void:
	game.systems._teleport(point)
	await frames(4)
	game.game_camera.snap_to_target()
	await frames(2)
	if shots:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/house_"+label+".png")
	print("view ",label)

func run() -> void:
	await frames(4)
	game.main_menu.seed_entry.text = "47"
	game._on_new_game()
	game.world_time.set_hour(12)
	var civ := game.systems.civ
	civ.enter_village(true)
	game.hud.root.hide()
	game.game_camera.set_zoom(0)
	await frames(7)
	var base := civ.village.origin
	await capture("cottage",base+Vector3(18.5,.2,16))
	await capture("store",base+Vector3(14,.2,42))
	await capture("tavern",base+Vector3(58,.2,41))
	game.world_time.set_hour(20.5)
	await capture("night",base+Vector3(12,.2,16))
	game.world_time.set_hour(12)
	game.game_camera.set_zoom(1)
	civ.leave_village(true)
	await frames(3)
	var f := game.frontier
	f.ensure(Vector2i.ZERO)
	await capture("stall",f.geo.at(Vector2(1.2,53))+Vector3.UP*.2)
	var site := f.geo.at(Vector2(-4.5,49))
	var parent := Node3D.new()
	game.world.add_child(parent)
	parent.position = site + Vector3.UP*.2
	for i in range(-1,2):
		add_piece(parent,"foundation",Vector3(i*2,0,0))
		add_piece(parent,"wall",Vector3(i*2,0,-1))
		add_piece(parent,"doorway" if i==0 else "window_wall",Vector3(i*2,0,1))
		add_piece(parent,"roof",Vector3(i*2,2.4,0))
	add_piece(parent,"door",Vector3.BACK)
	for side in [-1,1]:
		add_piece(parent,"wall",Vector3(side*3,0,0),PI/2)
	await capture("home",site+Vector3(-2,.3,4))
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit()

func add_piece(parent: Node3D,id: String,at: Vector3,angle := 0.) -> void:
	var part := Node3D.new()
	parent.add_child(part)
	part.position = at
	part.rotation.y = angle
	var result := BuildMaterials.build_parts(Registry.get_buildable(id),part)
	assert(not result.meshes.is_empty())
