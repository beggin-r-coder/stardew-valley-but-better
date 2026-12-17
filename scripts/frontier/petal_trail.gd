extends Node3D
## Three old flowering trees. Collection is part of Frontier.seen, so the
## same save snapshot owns the reward and the map's checklist.
const Grove := preload("res://scripts/world/grove.gd")
const SITES := [Vector2(-5.05,2.2), Vector2(-7.7,52.1), Vector2(3.15,142.25)]
const HINTS := ["West of the clearing's winged stone", "West of Greenwatch's tent", "North of the Rimehold shop"]
const PINK := Color("ff94ad")
var frontier: Frontier
var sites := []
var spirit: Sprite3D
var clock := 0.
var focused := -1
var held := 0.
var awake := false

func setup(f: Frontier) -> void:
	frontier = f
	spirit = Sprite3D.new()
	spirit.texture = fox()
	spirit.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spirit.pixel_size = .04167
	spirit.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spirit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spirit.hide()
	add_child(spirit)
	refresh()

func install(root: Node3D,index: int,at: Vector3) -> void:
	var tree := MeshInstance3D.new()
	tree.name = "PetalTree"
	tree.mesh = Grove.mesh_for("blossom")
	tree.position = at
	root.add_child(tree)
	var petals := CPUParticles3D.new()
	petals.mesh = Effects.quad(.115,1.28)
	petals.material_override = Effects.material("leaf",.25,1.3)
	petals.position = Vector3(0,3.56,.48)
	petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	petals.emission_box_extents = Vector3(1.92,.4,.48)
	petals.direction = Vector3(1,-.45,0)
	petals.spread = 53.
	petals.initial_velocity_min = .17
	petals.initial_velocity_max = .61
	petals.gravity = Vector3(0,-.56,0)
	petals.lifetime = 3.1
	petals.preprocess = 2.6
	petals.amount = 29
	petals.color_ramp = Effects.ramp([Color("ffedce"),PINK,Color(PINK,0.)],[0.,.75,1.])
	petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals.emitting = Settings.particle_quality>0
	tree.add_child(petals)
	var flower := Sprite3D.new()
	flower.texture = blossom()
	flower.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flower.pixel_size = .048
	flower.position = Vector3(0,1.02,1.46)
	flower.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	flower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.add_child(flower)
	var label := Label3D.new()
	label.pixel_size = .0065
	label.font_size = 31
	label.outline_size = 10
	label.modulate = Color("ffebbc")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0,1.91,1.45)
	label.hide()
	tree.add_child(label)
	var site := {"index":index,"flower":flower,"petals":petals,"label":label}
	sites.append(site)
	tree.tree_exiting.connect(func() -> void: sites.erase(site))
	flower.visible = not taken(index)

func taken(index: int) -> bool:
	return frontier.seen.has("petal_%d"%index)

func count() -> int:
	var n := 0
	for i in SITES.size():
		if taken(i): n += 1
	return n

func hint() -> String:
	for i in SITES.size():
		if not taken(i): return HINTS[i]
	return "Mallow • wider wisp pickup range"

func refresh() -> void:
	focused = -1
	held = 0.
	awake = count()==SITES.size()
	frontier.game.player.windstep.pickup_radius = 1.8 if awake else 1.15
	for site in sites:
		site.flower.visible = not taken(site.index)
		site.label.hide()
	if spirit: spirit.visible = awake

func collect(index: int, point: Vector3) -> void:
	if taken(index): return
	frontier.seen["petal_%d"%index] = true
	var hero := frontier.game.player
	hero.progression.add_once_xp(25,"petal_%d"%index,"exploration")
	hero.stats.restore_stamina(25.)
	Sound.play(&"petals",[.75, .890899, 1.][count()-1])
	if Settings.particle_quality>0: Effects.burst(hero,point,PINK,18)
	refresh()
	if awake:
		frontier.game.hud.show_banner("Mallow joined you!")
		frontier.game.hud.notify("Your fox spirit draws in wisps from farther away.")
	else:
		frontier.game.hud.notify("Petal Trail  %d/3  •  %s"%[count(),hint()])

func _physics_process(delta: float) -> void:
	if not frontier: return
	var hero := frontier.game.player
	var p := hero.global_position
	clock += delta
	var active := hero.input_enabled and frontier.game.mode==Game.Mode.PLAYING
	var target := -1
	for site in sites:
		var flower: Sprite3D = site.flower
		var d := flower.global_position.distance_squared_to(p+Vector3.UP)
		var emit := d<24*24 and Settings.particle_quality>0.
		if site.petals.emitting!=emit: site.petals.emitting = emit
		if not flower.visible: continue
		flower.position.y = 1.02+sin(clock*2.9)*.089
		var near := active and d<3.4*3.4
		site.label.visible = near
		if not near: continue
		site.label.text = "Dodge through or stand by the bloom"
		if d>1.28*1.28: continue
		target = site.index
		if focused!=target: held = 0.
		if hero.machine.current_name==&"idle":
			held += delta
			site.label.text = "Gathering petals  %d%%"%mini(100,int(held/1.45*100))
		else: held = 0.
		if hero.machine.current_name==&"dodge" or held>=1.45:
			collect(target,flower.global_position)
			break
	focused = target
	if not awake: return
	# Follow without a collision body. Warp across doors, ease at walking speed.
	var dest := p+Vector3(-.91,.81+.12*sin(clock*3.),.23)
	if spirit.position.distance_to(dest)>5.: spirit.position = dest
	spirit.position = spirit.position.lerp(dest,1.-exp(-6.*delta))
	spirit.flip_h = spirit.position.x>p.x
	spirit.rotation.z = .08*sin(clock*3.)

static func pixels(rows: Array, colors: Dictionary) -> ImageTexture:
	var img := Image.create(rows[0].length(),rows.size(),false,Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var key: String = rows[y][x]
			if colors.has(key): img.set_pixel(x,y,Color(colors[key]))
	return ImageTexture.create_from_image(img)

static func blossom() -> ImageTexture:
	return pixels([
		"......www......",
		".....wpppw.....",
		"....wpplppw....",
		".www.wplpw.www.",
		"wpppwwplpwwpppw",
		"wplllpgggplllpw",
		"wppppgywygppppw",
		".wwwpgyyygpwww.",
		"...wplggglpw...",
		"..wpplpwplppw..",
		"..wplppwpplpw..",
		"..wpppw.wpppw..",
		"...www...www...",
	],{"w":"fffae0","p":"ff91b2","l":"d5437d","g":"bc522c","y":"ffce49"})

static func fox() -> ImageTexture:
	return pixels([
		".........kk......kk..",
		"....w....kok....kok..",
		"...www...kopkkkkpok..",
		"..wwpw...koroooorok..",
		".wwppwk.krooyyyyoork.",
		".wpppokkrooywyywyoork",
		"kwpooorkroyyyyyyyyork",
		"koooorrkrowkoyyokwork",
		"kyrorrkkwwwkwwwwkwwwk",
		".kyyrkrrpwwwwkkwwwwk.",
		"..krrkoorrwwwwwwwwk..",
		"...kkkooottttttttk...",
		".....kroyyyygwwk.....",
		".....kroryywwwrk.....",
		"......kkokk.kokk.....",
		"........kk...kk......",
	],{"k":"40213a","p":"ff9aa0","o":"ec703a","r":"ae3944","y":"ffae51","w":"fff0c7","t":"43dacc","g":"ffdb58"})
