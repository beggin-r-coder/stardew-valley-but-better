extends SceneTree
## Original pixel sprites. Run godot --headless -s tools/art/meadow_props.gd
## then reimport. The offsets mirror the baked region's existing UVs.
const DIR := "res://assets/environments/props/"
const MAPS := {
	"vegetation": {"boulder_b":1014,"boulder_a":1102,"pebbles":1212},
	"decor": {"grass_sprout":0,"grass_short":18,"grass_fan":36,"grass_tall":64,
		"grass_wide":98,"grass_lush":124,"grass_wisp":158,"grass_stones":242,"pebbles":474}
}
const SLATE := ["222433","35344a","41445a","51576c","686f80","858b91","a3a699","c4bc9e","e2d9ae"]
const MOSS := ["243d33","395427","587523","83962c","a4b936","cbda62","eff593"]
const BLADE := ["213f31","316134","518332","79a431","a2c33e","d3e261","fff294"]
var rng := RandomNumberGenerator.new()
var canvas: Image
var colors := {}

func ink(p: Vector2i, ramp: Array, index: int) -> void:
	if not Rect2i(Vector2i.ZERO,canvas.get_size()).has_point(p): return
	var key: String = ramp[clampi(index,0,ramp.size()-1)]
	if not colors.has(key): colors[key] = Color(key)
	canvas.set_pixelv(p,colors[key])

# Tilted planes meet at chipped seams. Top facets collect islands of moss.
func stone(cx: int, base: int, radius: int, height: int, moss := false) -> void:
	var phase := rng.randf_range(0.,6.)
	var ridge := rng.randf_range(-.33,.24)
	var seam := rng.randf_range(-.54,.18)
	for y in range(-height,3):
		var v := -float(y)/height
		for x in range(-radius,radius+1):
			var u := float(x)/radius
			var rough := .024*sin(x*.46+y*.33+phase)+rng.randf_range(-.017,.017)
			var edge := minf(minf(1.-absf(u+.14*v),1.02-v-.15*absf(u+.28)),
				minf(1.28-absf(u)*.75-v*.84,v+.11-.16*absf(u)))
			edge += rough
			if edge<0: continue
			var p := Vector2i(cx+x,base+y)
			var cap := v-.72-.16*absf(u+.25)+rough
			var side := u-ridge-.32*v+rough
			var shade := 4 if side<0. else 2
			if u<-.5+.22*v+rough: shade = 5
			if side>.37+.28*v: shade = 1
			if cap>0: shade = 6 if u>.2 else 7
			elif cap>-.04 or absf(side)<.035: shade += 1
			if v<.2+rough: shade -= 1
			if v<.06 or edge<.025: shade = 0
			var crack := u-seam-.26*v+.17*absf(v-.55)+rough
			if height>15 and v>.32 and v<.89:
				if absf(crack)<.027: shade -= 3
				elif absf(crack+.05)<.024: shade += 1
			if rng.randf()<.095: shade += rng.randi_range(-1,1)
			ink(p,SLATE,shade)
			if moss and cap+.09*sin(.24*x)+.044*sin(.75*x+phase)+rough>.035+u*.16:
				ink(p,MOSS,clampi(int(cap*17)+2+rng.randi_range(-1,1),0,6))
				if rng.randf()<.055: ink(p+Vector2i.UP,MOSS,6)

func tuft(cx: int, base: int, span: int, height: int, blades: int, seeds: bool) -> void:
	for i in blades:
		var side := rng.randf_range(-1.,1.)
		var reach := maxi(3,roundi(height*(1.-.41*absf(side))*rng.randf_range(.54,1.)))
		var root := Vector2i(cx+roundi(side*span*.41),base+rng.randi_range(-1,1))
		var lean := side*span*.52
		var shine := rng.randi_range(-1,1)
		var tip := root
		for j in reach:
			var t := float(j)/reach
			tip = root+Vector2i(roundi(lean*t*t+t*1.4),-j)
			var shade := floori(4.6*t)+shine
			if t<.8: ink(tip+Vector2i.RIGHT,BLADE,shade-1)
			if t<.5: ink(tip+Vector2i.LEFT,BLADE,shade+1)
			ink(tip,BLADE,shade+1)
		if seeds and i%4==0:
			ink(tip,BLADE,5)
			ink(tip+Vector2i.UP,BLADE,6)
			ink(tip+Vector2i(1,-2),BLADE,6)

func draw_prop(id: String, info: Dictionary) -> Image:
	rng.seed = hash(id)
	var w := int(info.size[0])
	var base := int(info.anchor[1])
	canvas = Image.create(w,info.size[1],false,Image.FORMAT_RGBA8)
	match id:
		"boulder_a","boulder_b","stone_node":
			var green := id!="stone_node"
			stone(roundi(w*.56),base-3,roundi(w*.36),base-7,green)
			stone(roundi(w*.23),base,roundi(w*.21),roundi(base*.61),green)
			stone(roundi(w*.76),base+2,roundi(w*.21),roundi(base*.41),green)
			stone(roundi(w*.42),base+3,roundi(w*.12),roundi(base*.21))
			if green:
				for x in [.13,.29,.62,.85]:
					tuft(roundi(w*x),base+3,7,11,9,false)
		"pebbles","stone_node_depleted","grass_stones":
			stone(roundi(w*.38),base-1,roundi(w*.3),base-2)
			stone(roundi(w*.72),base+1,roundi(w*.18),maxi(4,base/2))
			stone(roundi(w*.18),base+2,roundi(w*.105),4)
			if id=="grass_stones": tuft(13,base,8,12,10,false)
		_:
			tuft(w/2,base,w/2-1,base-2,w/2,id in ["grass_tall","grass_wisp","grass_b"])
	return canvas

func _init() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR+"props.json"))
	var sprites := {}
	for id in MAPS.decor.keys()+["grass_a","grass_b","grass_c","stone_node","stone_node_depleted","boulder_a","boulder_b"]:
		var sprite := draw_prop(id,manifest[id])
		sprites[id] = sprite
		if sprite.save_png(DIR+id+".png")!=OK:
			quit(1)
			return
	for kind in MAPS:
		var path: String = "res://scenes/world/regions/verdant_wilds_data/"+kind+"_atlas.res"
		var tex: ImageTexture = load(path)
		var atlas := tex.get_image()
		for id in MAPS[kind]:
			var sprite: Image = sprites[id]
			atlas.blit_rect(sprite,Rect2i(Vector2i.ZERO,sprite.get_size()),Vector2i(MAPS[kind][id],0))
		tex.set_image(atlas)
		if ResourceSaver.save(tex,path)!=OK:
			quit(1)
			return
	quit()
