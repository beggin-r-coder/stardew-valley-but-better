class_name Wayhouse
extends RefCounted
## 112 x 96 pixel guild stalls. Paint once per climate and reuse the texture.
const HUES := ["317768","b44832","365a8e","ca5731","375766","327697","76448a"]
const INK := Color("27172a")
const WOOD := Color("703c32")
const OAK := Color("ab6240")
const GOLD := Color("ffbe58")
static var textures := {}
var pixels := Image.create(112,96,false,Image.FORMAT_RGBA8)

func rect(x: int,y: int,w: int,h: int,c: Color) -> void:
	pixels.fill_rect(Rect2i(x,y,w,h),c)

func draw(b: int) -> Texture2D:
	if textures.has(b): return textures[b]
	var roof := Color(HUES[b])
	var rng := RandomNumberGenerator.new()
	rng.seed = 342+b
	# Fieldstone footings, oak frame, recessed hatch.
	rect(10,42,92,53,INK)
	for j in 3:
		for i in 10:
			rect(11+i*9,83+j*4,8,3,Color("80605b").lightened(rng.randf()*0.25))
	for i in 14:
		rect(14+i*6,48,5,35,WOOD.lightened(rng.randf()*0.17))
		rect(14+i*6,51,1,31,OAK)
	for x in [11,26,82,97]:
		rect(x-1,46,6,42,INK)
		rect(x,47,4,40,WOOD)
		rect(x,50,1,34,Color("d98a51"))
		for y in [55,77,84]:
			rect(x-1,y,6,3,INK)
			rect(x,y,2,1,GOLD)
	rect(30,52,52,25,INK)
	for x in [33,46,59,72]:
		rect(x,54,8,18,Color("d25e35"))
		rect(x,55,7,13,GOLD)
		rect(x,55,6,5,Color("fff2ad"))
		rect(x+3,53,1,18,WOOD)
		rect(x,61,8,2,WOOD)
	rect(25,73,62,6,INK)
	rect(26,74,60,3,OAK)
	rect(26,74,59,1,Color("ffca79"))
	for i in 10:
		var x := 31+i*5
		var color := [Color("4eab93"),Color("b63747"),Color("9e67cb")][i%3] as Color
		rect(x,69,4,5,INK)
		rect(x+1,68,2,2,GOLD)
		rect(x+1,70,3,3,color)
		rect(x+1,70,1,1,Color.WHITE)
	# Chimney with alternating sandstone courses.
	rect(77,6,14,25,INK)
	for j in 5:
		rect(79,7+j*4,10,3,Color("975249"))
		rect(80+(j%2)*5,7+j*4,4,3,Color("c97b60"))
	rect(75,4,18,5,INK)
	rect(76,5,16,2,OAK)
	# Staggered scalloped shingles.
	for j in 9:
		var start := 17-j*2
		var y := 12+j*4
		rect(start,y,112-start*2,7,INK)
		for x in range(start+1,109-start,7):
			var col := roof.lightened(rng.randf()*0.18)
			if b==2 and (j<2 or rng.randf()<0.28): col = Color("bee2eb")
			rect(x,y,6,4,col)
			rect(x+1,y+4,4,1,col.darkened(0.22))
			rect(x,y+1,5,1,col.lightened(0.18))
	rect(14,9,84,5,INK)
	rect(15,10,82,2,OAK)
	for side in [-1,1]:
		for i in 35:
			var x: int = 55+side*i
			var y := 2+i
			rect(x-2,y,5,12,INK)
			rect(x,y+4,1,40-y if y<40 else 1,WOOD)
			rect(x-1,y+1,3,4,OAK)
			rect(x,y+1,1,2,Color("ffc878") if b!=2 else Color("effcff"))
	for r in [11,9,8,6]:
		for y in range(-r,r+1):
			var w := floori(sqrt(r*r-y*y))
			rect(56-w,26+y,2*w+1,1,{11:INK,9:GOLD,8:INK,6:roof}[r])
	for i in range(-5,6):
		var w := 2 if absi(i)<2 else 0
		rect(56-w,26+i,1+2*w,1,Color("fff2a5"))
	# Striped canvas valance with brass drops.
	for i in 12:
		var x := 8+i*8
		var c := Color("ffe0a5") if i%2 else roof.lightened(0.18)
		rect(x,42,8,12,INK)
		rect(x,43,8,6,c)
		rect(x+1,49,6,3,c.darkened(0.24))
		rect(x+3,53,2,2,GOLD)
	for x in [15,91]:
		rect(x,55,6,13,INK)
		rect(x+1,57,4,8,GOLD)
		rect(x+2,58,2,6,Color("fff7c5"))
		rect(x-1,56,8,1,INK)
		rect(x-1,65,8,1,INK)
	textures[b] = ImageTexture.create_from_image(pixels)
	return textures[b]

func build(parent: Node3D,p: Vector3,b: int) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = draw(b)
	sprite.pixel_size = 0.041
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.position = p+Vector3.UP*1.85
	sprite.shaded = true
	parent.add_child(sprite)
	var body := StaticBody3D.new()
	body.position = p
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.8,3.6,0.9)
	cs.shape = shape
	cs.position.y = 1.5
	body.add_child(cs)
