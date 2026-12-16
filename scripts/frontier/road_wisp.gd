extends Node3D
## A hand-pixelled winged amber seed. Anchored in the world, never on the HUD.
const ROWS := [
	"..........w..........",
	".........wgw.........",
	"..........w..........",
	".....................",
	".tt.......a.......tt.",
	".twtt....aga....ttwt.",
	"..twwtt.agwga.ttwwt..",
	"...tmmtagggggatmmt...",
	".ttttmagwwwwwgamtttt.",
	"...twwmagwwwgamwwt...",
	"....ttm.agwga.mtt....",
	"......t..aga..t......",
	"..........a..........",
]
const COLORS := {"t":"226474","m":"4ceed1","w":"fffbd5","a":"be5a26","g":"ffbe36"}
static var atlas: ImageTexture
var hero: Player
var seed_view: Sprite3D
var clock := 0.
var cooldown := 0.

func setup(player: Player, point: Vector3) -> void:
	hero = player
	position = point
	clock = point.x + point.z
	if not atlas:
		var img := Image.create(21,13,false,Image.FORMAT_RGBA8)
		for y in ROWS.size():
			var row: String = ROWS[y]
			for x in row.length():
				if COLORS.has(row[x]): img.set_pixel(x,y,Color(COLORS[row[x]]))
		atlas = ImageTexture.create_from_image(img)
	seed_view = Sprite3D.new()
	seed_view.texture = atlas
	seed_view.pixel_size = .052
	seed_view.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	seed_view.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	seed_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(seed_view)

func _physics_process(delta: float) -> void:
	cooldown = maxf(0.,cooldown-delta)
	var dist := hero.global_position.distance_squared_to(global_position)
	visible = cooldown<=0 and dist<26*26
	if not visible: return
	clock += delta
	seed_view.position.y = .92 + roundf(3.*sin(clock*3.))*.045
	seed_view.scale.y = 1. + .08*roundf(sin(clock*11.))
	if dist < hero.windstep.pickup_radius*hero.windstep.pickup_radius and hero.input_enabled and hero.machine.current_name in [&"walk",&"run",&"dodge"]:
		hero.windstep.collect()
		cooldown = 14.
		visible = false
