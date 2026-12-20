extends RefCounted
## Build one textured mesh per tree species and climate. The atlas is drawn
## directly in world pixels, with a separate patch for each crown layer.
const GRID := 24
const SIZE := 384
const SHADER := preload("res://assets/shaders/grove.gdshader")
const PALETTES := {
	"oak":["0c2936","103637","135345","327037","619531","98c238","d4e74b","fff59b"],
	"pine":["191c35","1d3240","1e494a","286350","3a815a","66a963","a0c870","d1e698"],
	"snow":["222340","313759","455c86","688bb2","87b7d2","b8dcf2","dff5fa","fffdef"],
	"amber":["331d34","63283b","95382c","bb5228","d77829","efa534","ffcf60","ffe690"],
	"willow":["182538","193a41","21534a","2a7861","3e9970","63b875","a0d07b","d3eeb5"],
	"astral":["231b3d","382450","5a376e","754785","a363ae","d18dc7","ffb6d1","ffe3d2"],
	"bloom":["402039","712747","ad3764","d65280","f37597","ff9aad","ffd2c2","fffbee"]
}
static var library := {}
var rng := RandomNumberGenerator.new()
var atlas := Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
var pen := Vector2i(1,1)
var line := 0
var palette: Array[Color] = []
var st := SurfaceTool.new()
var count := 0

## Mesh geometry and atlas painting are plain CPU work, so the frontier
## bakes them on a worker thread (request) before it commits a cell's trees;
## the main thread only uploads the result (finish).
static var lock := Mutex.new()
static var parts := {}
static var tasks := {}

static func key_of(id: String, climate := -1) -> String:
	var hue := "oak"
	if "pine" in id or "cypress" in id: hue = "pine"
	if "autumn" in id or climate==1: hue = "amber"
	if "willow" in id: hue = "willow"
	if climate==2: hue = "snow"
	if climate==6 or id=="corrupted_tree": hue = "astral"
	if id=="blossom": hue = "bloom"
	return id+"_"+hue

static func mesh_for(id: String, climate := -1) -> ArrayMesh:
	var key := key_of(id,climate)
	if not library.has(key):
		var baked: Variant = null
		if tasks.has(key):
			WorkerThreadPool.wait_for_task_completion(tasks[key])
			tasks.erase(key)
			lock.lock()
			baked = parts.get(key)
			parts.erase(key)
			lock.unlock()
		if baked == null:
			baked = new().build_parts(id,key.get_slice("_",key.get_slice_count("_")-1))
		library[key] = finish(baked)
	return library[key]

## Main thread: start baking a tree in the background unless it is built.
static func request(id: String, climate := -1) -> void:
	var key := key_of(id,climate)
	if library.has(key) or tasks.has(key) or OS.has_feature("web"): return
	PixelProps.manifest()  # read on this thread; the bake only looks it up
	var hue := key.get_slice("_",key.get_slice_count("_")-1)
	tasks[key] = WorkerThreadPool.add_task(func() -> void:
		var baked := new().build_parts(id,hue)
		lock.lock()
		parts[key] = baked
		lock.unlock())

## True once mesh_for(id, climate) will not have to wait or build.
static func ready(id: String, climate := -1) -> bool:
	var key := key_of(id,climate)
	return library.has(key) or not tasks.has(key) or WorkerThreadPool.is_task_completed(tasks[key])

static func drain() -> void:
	for t in tasks.values(): WorkerThreadPool.wait_for_task_completion(t)
	tasks.clear()
	lock.lock()
	parts.clear()
	lock.unlock()

static func finish(baked: Dictionary) -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("leaves",ImageTexture.create_from_image(baked.atlas))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,baked.arrays)
	mesh.surface_set_material(0,material)
	return mesh

func vertex(p: Vector3,n: Vector3,uv: Vector2,kind: float,shade: float) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(Vector2(kind,shade))
	st.add_vertex(p)
	count += 1

func face(a: int,b: int,c: int,d: int) -> void:
	for index in [a,b,c,b,d,c]: st.add_index(index)

# Rings share a grain coordinate along each bend. Uneven buttresses
# merge into the stem instead of intersecting it as separate cones.
func stem(points: Array, widths: Array, sides: int, foot := false) -> void:
	var start := count
	var arc := 0.
	var phase := rng.randf_range(0.,TAU)
	for j in points.size():
		var p: Vector3 = points[j]
		if j: arc += p.distance_to(points[j-1])
		var axis: Vector3 = (points[mini(j+1,points.size()-1)]-points[maxi(0,j-1)]).normalized()
		var tangent := axis.cross(Vector3.BACK).normalized()
		for i in sides+1:
			var angle := i*TAU/sides
			var n := tangent.rotated(axis,angle)
			var ridge := .5+.5*cos(angle*5.+phase)
			var flare := pow(ridge,2.)*maxf(0.,1.-p.y/.51) if foot else 0.
			var r := float(widths[j])*(1.+.076*sin(3.*angle+phase)+.65*flare)
			vertex(p+n*r,n,Vector2(angle*widths[1],arc),0.,clampf(1.26-p.y*.31,.24,1.))
			if j and i:
				var k := start+j*(sides+1)+i
				face(k-sides-2,k-1,k-sides-1,k)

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
			var cut := cluster*.28 + .067*sin(x*.35+phase)*cos(y*.35) + .038*sin(x*1.6+y*.42+phase)
			var edge := 1.-sqrt(u*u+pow((v-.5)*2.,2.))
			if needle:
				edge = minf(.93-v+.055*cos(x*.54+phase),.06+v*.98-absf(u))
			elif weep:
				edge = minf(edge+.12,.78-v+.14*sin(x*.68+phase))
			if edge+cut<.06: continue
			var light := .97-v*.82-u*.19-u*u*.24 + cluster*.47
			var tone := clampi(floori(light*6.)+1,1,6)
			if edge+cut<.12: tone = 1 if v>.4 else tone-1
			dab(img,x,y,tone)
	for i in int(w*h*.086):
		var x := rng.randi_range(2,w-3)
		var y := rng.randi_range(2,h-3)
		if img.get_pixel(x,y).a==0: continue
		var tone := clampi(floori((1.-float(y)/h)*5.8-x/float(w)*1.6)+rng.randi_range(1,3),1,7)
		# Small overlapping three-leaf fans, with a shadow under the stem.
		var side := 1 if i%2 else -1
		dab(img,x,y+1,tone-3)
		dab(img,x+side,y,tone-1)
		dab(img,x,y,tone)
		dab(img,x+side,y-1,tone+1)
		dab(img,x-side,y-1,tone-1)
		if i%3==0:
			dab(img,x-side*2,y-1,tone)
			dab(img,x,y-2,tone+1)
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
	for j in 3:
		for i in 3:
			var f := Vector2(i,j)/2.
			var t := f*2.-Vector2.ONE
			var depth := width*.155*(1.-t.length_squared())
			var n := Vector3(t.x*.7,-t.y*.63,1.).normalized()
			vertex(center+Vector3(t.x*width*.5,-t.y*height*.5,depth),n,(Vector2(pen)+f*Vector2(w,h))/SIZE,1.,shade)
			if i and j:
				var k := start+j*3+i
				face(k-4,k-3,k-1,k)
	pen.x += w+2
	line = maxi(line,h)

func build(id: String,hue: String) -> ArrayMesh:
	return finish(build_parts(id,hue))

func build_parts(id: String,hue: String) -> Dictionary:
	rng.seed = hash(id)
	for rgb in PALETTES[hue]: palette.append(Color(rgb))
	var size := Vector2(4.7,4.6) if id=="blossom" else PixelProps.size_m(id)
	var h := size.y
	var w := size.x
	var radius := minf(.268,w*.062)
	var lean := rng.randf_range(-.09,.09)*w
	var pine := "pine" in id or "cypress" in id
	var willow := "willow" in id
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bend := rng.randf_range(-.55,.55)*radius
	var fork := Vector3(-bend*.4,h*.284,.02)
	stem([Vector3(0,-.075,0), Vector3(0,.14,0), Vector3(bend*.5,.41,.012),
			Vector3(bend,h*.20,0),fork, Vector3(-bend,h*.46,.04), Vector3(lean*.5,h*.74,0)],
			[radius*1.62,radius*1.25,radius*.94,radius*.84,radius*.8,radius*.57,.04],12,true)
	if pine:
		for i in 5:
			crown(Vector3(0,h*(.332+i*.133),.09+i*.074),w*(1.10-i*.164),h*.355,.72+i*.08,true)
	else:
		for side in [-1,1]:
			var joint := Vector3(side*w*.12,h*rng.randf_range(.35,.405),.01)
			stem([fork-Vector3.UP*(.08 if side>0 else .23),
					fork+Vector3(side*w*.056,.035,.05),joint,
					joint+Vector3(side*w*.116,h*.072,.056), Vector3(side*w*.30,h*.65,-.04)],
					[radius*.64,radius*.55,radius*.44,radius*.29,.02],6)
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
	return {"arrays":st.commit_to_arrays(),"atlas":atlas}
