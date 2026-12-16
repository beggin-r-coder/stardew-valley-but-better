extends Node3D
## Cosmetic species share textures. No navigation agents or collision bodies.
const PATTERNS := [
	["....xx.xx","....xwxwx","....xpwp x","..xxxxwwxx",".xwwwswwwox","xxwwwwswwwx","xwswwwwssx",".xxssxwxx","..xxx.xxx"],
	["........x..x",".......x.x.x","........x.xx",".......x.xax","........xaox",".......xaaaax","xx....xasxxx","xwxxxxaasx",".xawaaaasx",".xaaawasx",".xsaasssx","..xsxxxax","..xa..xax","..xx..xxx"],
	["......xxx",".....xbbox","xxxxxbwwwxy",".xbbsbbwwx","..xssbwwx","....xxxy"],
	["xx...xx","xyx.xyx","xyyxyyx",".xpxpx.",".xyxyx.","..x.x.."],
	["....xx.xx","...xggxggx","..xgggogox",".xgggswwx","xgssgggsx",".xx.xx.xx"],
	["x...xxx","xx.xbbbx","xbxbbwbox","xx.xwwwx","x...xxx"]]
const PALETTE := {"x":"302338","w":"fff0ce","s":"99605a","p":"ed8a82","a":"d48747","o":"180f27","y":"ffc144","g":"85cc65","b":"47b7c2"}
const SCALE := [0.05,0.085,0.048,0.035,0.038,0.04]
static var textures := {}
var geo: Geography
var eye: Node3D
var animals := []
var clock := 0.0
var wait := 0.0

func spawn(species: int,p: Vector2) -> void:
	if not textures.has(species):
		var img := Image.create(14,14,false,Image.FORMAT_RGBA8)
		var rows: Array = PATTERNS[species]
		for y in rows.size():
			for x in rows[y].length():
				var k: String = rows[y][x]
				if PALETTE.has(k): img.set_pixel(x,14-rows.size()+y,Color(PALETTE[k]))
		textures[species] = ImageTexture.create_from_image(img)
	var sprite := Sprite3D.new()
	sprite.texture = textures[species]
	sprite.pixel_size = SCALE[species]
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.offset.y = 7
	sprite.visible = false
	add_child(sprite)
	animals.append({"view":sprite,"species":species,"home":p,"point":p,"phase":p.x+p.y})

func _process(dt: float) -> void:
	wait+=dt
	if wait<0.05: return
	var elapsed := wait
	wait = 0
	clock+=elapsed
	for i in animals.size():
		var a: Dictionary = animals[i]
		var sprite: Sprite3D = a.view
		var player := Vector2(eye.position.x,eye.position.z)
		var p: Vector2 = a.point
		var h: Vector2 = a.home
		var kind: int = a.species
		var t: float = clock+a.phase
		sprite.visible = Settings.ambient_life>i*0.5 and eye.position.y > -5 and h.distance_squared_to(player)<625 and (i==0 or Settings.quality>Settings.Quality.LOW)
		if not sprite.visible: continue
		var flee := p.distance_to(player)<3
		var target := h+Vector2(cos(t*0.6),sin(t*0.85))*1.3
		if flee: target = h+(p-player).normalized()*3
		var moving := flee or sin(t*0.81)>-0.35 or kind in [2,3,5]
		var next := p.move_toward(target,elapsed*(3.6 if flee else 0.84)) if moving else p
		var y := geo.height(next.x,next.y)
		if (kind==5 and y>=-0.31) or (kind in [0,1,4] and y<0): next = h
		if absf(next.x-p.x)>0.001: sprite.flip_h = next.x<p.x
		a.point = next
		sprite.position = geo.at(next)
		if kind==5: sprite.position.y = -0.24
		elif kind in [2,3]:
			sprite.position.y+=1.2+0.3*sin(t*3)
			sprite.scale.x = 0.72+0.27*sin(t*13)
		elif moving: sprite.position.y+=absf(sin(t*9))*0.12
		else: sprite.rotation.z = 0.16*sin(t*2)
