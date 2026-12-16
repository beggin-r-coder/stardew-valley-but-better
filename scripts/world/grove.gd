extends RefCounted
## Build one textured mesh per tree species and climate. The atlas is drawn
## directly in world pixels, with a separate patch for each crown layer.
const GRID := 24
const SIZE := 384
const SHADER := preload("res://assets/shaders/grove.gdshader")
const PALETTES := {
	"oak":["202039","193139","215044","367045","559344","82b747","b4d75a","e1e98a"],
	"pine":["191c35","1d3240","1e494a","286350","3a815a","66a963","a0c870","d1e698"],
	"snow":["222340","313759","455c86","688bb2","87b7d2","b8dcf2","dff5fa","fffdef"],
	"amber":["331d34","63283b","95382c","bb5228","d77829","efa534","ffcf60","ffe690"],
	"willow":["182538","193a41","21534a","2a7861","3e9970","63b875","a0d07b","d3eeb5"],
	"astral":["231b3d","382450","5a376e","754785","a363ae","d18dc7","ffb6d1","ffe3d2"],
	"bloom":["351d3a","622b50","9e3e66","c75377","e7798c","ff9eaa","ffcbbd","fff1da"]
}
static var library := {}
var rng := RandomNumberGenerator.new()
var atlas := Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
var pen := Vector2i(1,1)
var line := 0
var palette: Array[Color] = []
var st := SurfaceTool.new()
var count := 0

static func mesh_for(id: String, climate := -1) -> ArrayMesh:
	var hue := "oak"
	if "pine" in id or "cypress" in id: hue = "pine"
	if "autumn" in id or climate==1: hue = "amber"
	if "willow" in id: hue = "willow"
	if climate==2: hue = "snow"
	if climate==6 or id=="corrupted_tree": hue = "astral"
	if id=="blossom": hue = "bloom"
	var key := id+"_"+hue
	if not library.has(key):
		var builder := new()
		library[key] = builder.build(id,hue)
	return library[key]

func vertex(p: Vector3,n: Vector3,uv: Vector2,kind: float,shade: float) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(Vector2(kind,shade))
	st.add_vertex(p)
	count += 1

func face(a: int,b: int,c: int,d: int) -> void:
	for index in [a,b,c,b,d,c]: st.add_index(index)

func limb(a: Vector3,b: Vector3,r0: float,r1: float) -> void:
	var axis := (b-a).normalized()
	var tangent := axis.cross(Vector3.BACK).normalized()
	var start := count
	for i in 8:
		var n := tangent.rotated(axis,i*TAU/7.)
		for j in 2:
			var p := a+n*r0 if j==0 else b+n*r1
			vertex(p,n,Vector2(i*r0*.90,p.y),0.,clampf(1.4-p.y*.3,.22,1.))
		if i>0:
			var k := start+i*2
			face(k-2,k,k-1,k+1)

func dab(img: Image,x: int,y: int,level: int) -> void:
	if x>=0 and y>=0 and x<img.get_width() and y<img.get_height():
		img.set_pixel(x,y,palette[clampi(level,0,7)])

func paint(w: int,h: int,needle: bool,weep: bool) -> Image:
	var img := Image.create(w,h,false,Image.FORMAT_RGBA8)
	# Offset scallops and a light-facing crest on each spray.
	var phase := rng.randf_range(0.,TAU)
	var cols := ceili(w/4.)+1
	var noise := PackedFloat32Array()
	for i in cols*(ceili(h/3.)+1): noise.append(rng.randf()-.5)
	for y in range(1,h-1):
		var v := (y+.5)/h
		for x in range(1,w-1):
			var u := (x+.5)/w*2.-1.
			var cluster := noise[(y/3)*cols+x/4]
			var cut := cluster*.155 + .067*sin(x*.35+phase)*cos(y*.35) + .038*sin(x*1.6+y*.42+phase)
			var edge := 1.-sqrt(u*u+pow((v-.5)*2.,2.))
			if needle:
				edge = minf(.93-v+.055*cos(x*.54+phase),.06+v*.98-absf(u))
			elif weep:
				edge = minf(edge+.12,.78-v+.14*sin(x*.68+phase))
			if edge+cut<.06: continue
			var light := .97-v*.82-u*.19-u*u*.24 + cluster*.26
			var tone := clampi(floori(light*6.)+1,1,6)
			if edge+cut<.12: tone = 1 if v>.4 else tone-1
			dab(img,x,y,tone)
	for i in int(w*h*.042):
		var x := rng.randi_range(2,w-3)
		var y := rng.randi_range(2,h-3)
		if img.get_pixel(x,y).a==0: continue
		var tone := clampi(floori((1.-float(y)/h)*5.)+rng.randi_range(0,2),2,7)
		dab(img,x,y,tone)
		dab(img,x+1,y-1,tone)
		dab(img,x-1,y-1,tone-1)
		if i%3==0: dab(img,x,y+1,tone-2)
	# One native pixel of cool ink along the silhouette.
	for y in range(1,h-1):
		for x in range(1,w-1):
			if img.get_pixel(x,y).a<.9: continue
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if img.get_pixel(x+d.x,y+d.y).a==0:
					img.set_pixel(x+d.x,y+d.y,Color(palette[0],.72))
	return img

func crown(center: Vector3,width: float,height: float,shade: float,needle := false,weep := false) -> void:
	var w := maxi(10,roundi(width*GRID))
	var h := maxi(10,roundi(height*GRID))
	if pen.x+w>=SIZE:
		pen = Vector2i(1,pen.y+line+2)
		line = 0
	assert(pen.y+h<SIZE)
	atlas.blit_rect(paint(w,h,needle,weep),Rect2i(0,0,w,h),pen)
	# A bowed grid lets the leaves project towards the viewer, casting
	# shadows on the limbs and overlapping the sprays behind them.
	var start := count
	for j in 5:
		for i in 5:
			var f := Vector2(i,j)/4.
			var t := f*2.-Vector2.ONE
			var depth := width*.155*(1.-t.length_squared())
			var n := Vector3(t.x*.7,-t.y*.63,1.).normalized()
			vertex(center+Vector3(t.x*width*.5,-t.y*height*.5,depth),n,(Vector2(pen)+f*Vector2(w,h))/SIZE,1.,shade)
			if i and j:
				var k := start+j*5+i
				face(k-6,k-5,k-1,k)
	pen.x += w+2
	line = maxi(line,h)

func build(id: String,hue: String) -> ArrayMesh:
	rng.seed = hash(id)
	for rgb in PALETTES[hue]: palette.append(Color(rgb))
	var size := Vector2(4.7,4.6) if id=="blossom" else PixelProps.size_m(id)
	var h := size.y
	var w := size.x
	var radius := minf(.32,w*.077)
	var lean := rng.randf_range(-.09,.09)*w
	var pine := "pine" in id or "cypress" in id
	var willow := "willow" in id
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(.065,h*.30,0)
	limb(Vector3(0,-.12,0),fork,radius*1.26,radius*.76)
	limb(fork,Vector3(-.07,h*.88,.03),radius*.87,.055)
	for i in 6:
		var end := Vector3(cos(i*TAU/6.),0,sin(i*TAU/6.))*radius*2.18
		limb(Vector3(0,.59,0),end,radius*.78,.042)
	if pine:
		for i in 5:
			crown(Vector3(0,h*(.332+i*.133),.09+i*.074),w*(1.10-i*.164),h*.355,.72+i*.08,true)
	else:
		for side in [-1,1]:
			var joint := Vector3(side*w*.164,h*.42,0)
			limb(fork-Vector3.UP*.13,joint,radius*.68,radius*.51)
			limb(joint,Vector3(side*w*.32,h*.66,-.08),radius*.56,.06)
		crown(Vector3(0,h*.56,-.30),w*.9,h*.47,.61)
		for side in [-1,1]:
			crown(Vector3(side*w*.303,h*(.556+side*.048),.11),w*.455,h*.41,.91, false,willow)
			crown(Vector3(side*w*.202,h*(.745-side*.04),.18),w*.524,h*.352,.97)
		crown(Vector3(lean,h*.845,.32),w*.61,h*.351,1.05)
		crown(Vector3(-lean,h*.627,.57),w*.552,h*.375,.92)
		for side in [-1,1]:
			crown(Vector3(side*w*.236,h*(.50+rng.randf_range(-.039,.04)),.59),w*.353,h*(.52 if willow else .236),.83,false,willow)
		if willow:
			for i in 7:
				crown(Vector3((i-3)*w*.125,h*.406,.75),w*.142,h*(.47+.13*sin(i*1.24)),.89,false,true)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("leaves",ImageTexture.create_from_image(atlas))
	st.set_material(material)
	return st.commit()
