extends RefCounted
## Local +Z points toward the street. The ridge runs along X, so the
## front roof slope and projecting gable both read at the 22 degree pitch.
const SHADER := preload("res://assets/shaders/house_pixels.gdshader")
const INK := Color("352031")
const BEAM := Color("673638")
const OAK := Color("ab5a36")
const GOLD := Color("efaa4c")
const CREAM := Color("f6d198")
const LIGHT := Color("ffbc4e")
const STONE := Color("83727a")
const LEAF := Color("49804a")
const TILE := 1
const STRAW := 2
const WOOD := 3
const GLASS := 4
const BRICK := 5
static var material: ShaderMaterial
static var stock := {}
var vertices := 0
var tool := SurfaceTool.new()

func _init() -> void:
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func face(p: Vector3, u: Vector3, v: Vector3, color: Color, style: int) -> void:
	var a := p-(u+v)*0.5
	tool.set_normal(u.cross(v).normalized())
	tool.set_color(color)
	tool.set_uv2(Vector2(style,v.length()))
	var w := u.length()
	var h := v.length()
	var first := vertices
	vertices += 4
	tool.set_uv(Vector2(0,h))
	tool.add_vertex(a)
	tool.set_uv(Vector2(w,h))
	tool.add_vertex(a+u)
	tool.set_uv(Vector2(w,0))
	tool.add_vertex(a+u+v)
	tool.set_uv(Vector2.ZERO)
	tool.add_vertex(a+v)
	for i in [0,2,1,0,3,2]: tool.add_index(first+i)

func box(p: Vector3, size: Vector3, color: Color, style := 0, rot := Basis.IDENTITY) -> void:
	var x := rot.x*size.x
	var y := rot.y*size.y
	var z := rot.z*size.z
	face(p+z*.5,x,y,color,style)
	face(p-z*.5,-x,y,color,style)
	face(p+x*.5,-z,y,color.darkened(.12),style)
	face(p-x*.5,z,y,color.darkened(.12),style)
	face(p+y*.5,x,-z,color.lightened(.06),style)
	face(p-y*.5,x,z,color.darkened(.35),style)

func mesh() -> ArrayMesh:
	if not material:
		material = ShaderMaterial.new()
		material.shader = SHADER
	return tool.commit()

func mount(parent: Node3D, at: Vector3, id := "") -> MeshInstance3D:
	var view := MeshInstance3D.new()
	if id!="" and stock.has(id):
		view.mesh = stock[id]
	else:
		view.mesh = mesh()
		if id!="": stock[id] = view.mesh
	view.name = "HouseArt"
	view.material_override = material
	view.position = at
	parent.add_child(view)
	return view

func chimney(p: Vector3, scale := 1.0) -> void:
	box(p-Vector3.UP*scale,Vector3(.68,2.1,.65)*scale,Color("ad5945"),BRICK)
	box(p,Vector3(.86,.2,.82)*scale,INK)
	box(p+Vector3.UP*.12*scale,Vector3(.9,.13,.86)*scale,STONE,BRICK)
	box(p+Vector3.UP*.2*scale,Vector3(.57,.045,.54)*scale,INK)

func lamp(p: Vector3) -> void:
	box(p+Vector3(0,.32,-.14),Vector3(.1,.1,.42),BEAM)
	box(p+Vector3(0,.21,0),Vector3(.045,.2,.045),INK)
	box(p,Vector3(.2,.29,.2),LIGHT,GLASS)
	for side in [-1,1]:
		box(p+Vector3(0,side*.17,0),Vector3(.29,.075,.29),INK)
		box(p+Vector3(.1*side,0,.1),Vector3(.035,.31,.035),OAK)
	box(p+Vector3.UP*.23,Vector3(.13,.07,.13),GOLD)

func window(p: Vector3, accent: Color, flowers := true) -> void:
	box(p,Vector3(1.29,1.24,.16),INK)
	box(p+Vector3.BACK*.091,Vector3(1.02,.96,.05),LIGHT,GLASS)
	for side in [-1,1]:
		box(p+Vector3(.56*side,0,.115),Vector3(.095,1.1,.12),OAK,WOOD)
		box(p+Vector3(0,.55*side,.12),Vector3(1.4,.13,.21),OAK,WOOD)
		var sh := p+Vector3(.83*side,0,.065)
		box(sh,Vector3(.36,.99,.12),BEAM,WOOD)
		box(sh+Vector3.BACK*.061,Vector3(.28,.88,.04),accent,WOOD)
		for y in [-.3,.3]: box(sh+Vector3(0,y,.1),Vector3(.32,.07,.06),INK)
	box(p+Vector3.BACK*.145,Vector3(.075,1,.08),BEAM)
	box(p+Vector3(0,.09,.15),Vector3(1.1,.08,.08),BEAM)
	if not flowers: return
	var pot := p+Vector3(0,-.61,.25)
	box(pot,Vector3(1.25,.26,.33),BEAM,WOOD)
	box(pot+Vector3.UP*.1,Vector3(1.34,.09,.38),OAK,WOOD)
	for i in 9:
		var bud := pot+Vector3((i-4)*.14,.21+.05*(i%3),.07+.05*(i%2))
		box(bud,Vector3(.18,.15,.22),LEAF.lightened(.08*(i%3)))
		if i%2==0:
			box(bud+Vector3(0,.08,.085),Vector3(.12,.11,.11),Color("f46965") if i%4 else CREAM)
			box(bud+Vector3(0,.08,.15),Vector3(.05,.05,.03),GOLD)

# The local origin of a roof is at wall height, midway along the depth.
func roof(p: Vector3,w: float,d: float,rise: float,color: Color,straw := false,modular := false) -> void:
	var eave := .14 if modular else .42
	var span := w if modular else w+.82
	var run := d*.5+eave
	var angle := atan2(rise,d*.5)
	var length := run/cos(angle)
	var ridge := p+Vector3.UP*rise
	for side in [-1,1]:
		var rot := Basis(Vector3.RIGHT,angle*side)
		var center: Vector3 = ridge+rot.z*length*.5*side
		box(center,Vector3(span,.145,length),color,STRAW if straw else TILE,rot)
		var edge: Vector3 = ridge+rot.z*length*side
		box(edge-Vector3.UP*.08,Vector3(span,.17,.18),BEAM,WOOD)
		box(edge+Vector3(0,.008,.083*side),Vector3(span,.053,.063),OAK)
		for i in int(span/.58):
			box(edge+Vector3((i-(int(span/.58)-1)*.5)*.58,-.175,-.13*side),Vector3(.115,.15,.37),BEAM,WOOD)
		if not modular:
			for sign_x in [-1,1]:
				box(center+Vector3(sign_x*span*.5,.04,0),Vector3(.15,.24,length+.12),BEAM,WOOD,rot)
		# Clad the gable ends in stepped board courses.
		var rows := ceili(rise/.19)
		for i in rows:
			var height := rise/rows
			box(p+Vector3((w*.5-.055)*side,height*(i+.5),0),Vector3(.1,height,d*(1.-float(i+1)/rows)+.055),OAK,WOOD)
	box(ridge+Vector3.UP*.056,Vector3(span,.19,.29),BEAM,WOOD)
	box(ridge+Vector3.UP*.163,Vector3(span,.055,.21),color.lightened(.23))

func dormer(p: Vector3, half: float, slope: float, accent: Color) -> void:
	# Project a smaller roof perpendicular to the main ridge, burying its
	# back edge in the larger slope instead of painting a triangle on it.
	var rise := half*.87
	var depth := (rise+.35)/slope
	var top := p+Vector3.UP*rise
	var rows := ceili(rise/.10)
	for i in rows:
		var dy := rise/rows
		box(p+Vector3(0,(i+.5)*dy,-depth*.5),Vector3(2*half*(1.-float(i)/rows),dy,depth),CREAM,WOOD)
	for side in [-1,1]:
		var rot := Basis(Vector3.FORWARD,side*atan2(rise,half))
		var c := top+Vector3(side*half*.5,-rise*.5,.16)
		# Local X is along the ridge so tile rows run down the dormer.
		var tilt := Basis(Vector3.UP,PI*.5)*Basis(Vector3.RIGHT,side*atan2(rise,half))
		box(c-Vector3.BACK*(depth*.5),Vector3(depth+.2,.13,half*1.33+.23),accent,TILE,tilt)
		box(c+Vector3.BACK*.11,Vector3(half*1.33+.38,.21,.23),INK,WOOD,rot)
		box(c+Vector3(0,.045,.24),Vector3(half*1.33+.36,.1,.055),OAK,WOOD,rot)
	box(p+Vector3.BACK*.12,Vector3(2*half+.25,.17,.21),BEAM,WOOD)
	var boss := p+Vector3(0,rise*.43,.17)
	for i in 3:
		var r := half*(.38-i*.081)
		box(boss+Vector3.BACK*(i*.045),Vector3(r,r,.1),[INK,GOLD,accent][i],0,Basis(Vector3.BACK,PI/4))
	box(boss+Vector3.BACK*.16,Vector3(.072,half*.23,.06),LIGHT,GLASS)
	box(boss+Vector3.BACK*.16,Vector3(half*.19,.069,.06),LIGHT,GLASS)
	box(top+Vector3(0,.14,.23),Vector3(.14,.26,.14),GOLD,0,Basis(Vector3.BACK,PI/4))

# Moss on the cap, with short hanging sprays over the front face.
func ivy(p: Vector3, lengths: int) -> void:
	for i in 5:
		var leaf := p+Vector3((i-2)*.096,.028*sin(2.*i),.022*(i%2))
		box(leaf,Vector3(.16,.104,.24),Color("92b83f").lightened(.08*(i%3)))
	for j in lengths:
		var tip := p+Vector3(.084*sin(j*1.65),-.081*j,.072)
		box(tip,Vector3(.104,.125,.065),LEAF.lightened(.1*(j%3)),0,Basis(Vector3.BACK,.64))

func standard(p: Vector3) -> void:
	box(p,Vector3(.85,.068,.076),GOLD)
	for i in 8:
		var length := 1.14+.078*mini(i,7-i)
		var at := p+Vector3((i-3.5)*.078,-.055-length*.5,.015*sin(i*1.8))
		box(at,Vector3(.08,length,.048),Color("992f40").lightened(.035*(i%3)))
		box(at-Vector3.UP*length*.5,Vector3(.081,.068,.053),GOLD)
	box(p+Vector3(0,-.62,.064),Vector3(.25,.25,.04),GOLD,0,Basis(Vector3.BACK,PI*.25))
	box(p+Vector3(0,-.62,.1),Vector3(.062,.68,.04),CREAM)

func village(w: float,d: float,h: float,door: float,accent: Color,straw: bool,flue: bool,shop: bool) -> void:
	var rise := minf(3.92,d*.43+.32)
	var slate := accent.lerp(Color("394560"),.32)
	if straw: slate = accent.lerp(Color("ae733b"),.42)
	roof(Vector3(0,h,-d*.5),w,d,rise,slate,straw)
	# A covered threshold, paired knee braces and a projecting gable.
	box(Vector3(door,2.53,.39),Vector3(2.39,.17,.83),BEAM,WOOD)
	box(Vector3(door,2.64,.41),Vector3(2.52,.11,.91),slate,TILE)
	for direction in [-1,1]:
		box(Vector3(door+.94*direction,2.24,.39),Vector3(.13,.14,.8),OAK,WOOD,Basis(Vector3.RIGHT,-.75))
		ivy(Vector3(direction*(w*.5-.43),h-.19,.55),6 if direction<0 else 4)
	if shop: standard(Vector3(w*.5-.39,h-.37,.46))
	if flue: chimney(Vector3(-w*.31,h+rise+.74,-d*.46))
	dormer(Vector3(door,h+.09,.36),clampf(w*.195,1.1,2.18),rise/(d*.5),slate)
	for side in [-1,1]:
		var x: float = w*.5*side
		box(Vector3(x-side*.12,.39,.085),Vector3(.49,.78,.36),STONE,BRICK)
		box(Vector3(x-side*.55,h-.55,.115),Vector3(1.26,.155,.15),BEAM,WOOD,Basis(Vector3.BACK,side*PI*.25))
		var run := absf(x-door)-.85
		if run>0:
			box(Vector3(door+side*(.85+run*.5),.46,.08),Vector3(run,.14,.18),BEAM,WOOD)
		if run>2.85:
			for offset in [-1.09,1.09]:
				box(Vector3((x+door)*.5+offset,h*.5,.05),Vector3(.115,h-.1,.14),BEAM,WOOD)
		if absf((x+door)*.5-door)>1.85:
			window(Vector3((x+door)*.5,h*.52,.12),accent,true)
		for y in [.51,1.86]:
			box(Vector3(door+side*.43,y,-.098),Vector3(.5,.095,.055),INK)
		box(Vector3(door+side*.79,2.24,.12),Vector3(.28,.18,.19),OAK,WOOD)
	box(Vector3(door,1.05,-.054),Vector3(.31,.31,.07),GOLD,0,Basis(Vector3.BACK,PI/4))
	box(Vector3(door,1.05,-.009),Vector3(.19,.19,.06),BEAM,0,Basis(Vector3.BACK,PI/4))
	box(Vector3(door+.51,1,-.025),Vector3(.11,.11,.14),GOLD)
	lamp(Vector3(door-1.13,1.85,.42))
	if not shop: lamp(Vector3(door+1.13,1.85,.42))

func stall(accent: Color, snow: bool) -> void:
	var cover := accent.lerp(Color("d8f2f8"),.49) if snow else accent.lerp(Color("3b354c"),.36)
	box(Vector3(0,.16,-1.03),Vector3(3.86,.48,2.91),STONE,BRICK)
	box(Vector3(0,1.36,-1.03),Vector3(3.7,2.04,2.8),OAK,WOOD)
	roof(Vector3(0,2.42,-1.03),3.7,2.8,1.16,cover)
	dormer(Vector3(0,2.51,.78),1.09,1.16/1.4,accent)
	chimney(Vector3(1.21,4.01,-.94),.69)
	for side in [-1,1]:
		for z in [.36,-2.42]:
			box(Vector3(side*1.77,1.23,z),Vector3(.22,2.49,.22),BEAM,WOOD)
			box(Vector3(side*1.77,.36,z),Vector3(.33,.57,.33),STONE,BRICK)
		lamp(Vector3(1.53*side,1.54,.74))
	box(Vector3(0,1.37,.39),Vector3(2.68,1.42,.14),INK)
	for pane in 6:
		var x := (pane-2.5)*.42
		box(Vector3(x,1.44,.47),Vector3(.35,.94,.04),LIGHT,GLASS)
		box(Vector3(x,1.5,.5),Vector3(.36,.06,.055),BEAM)
	box(Vector3(0,.82,.66),Vector3(2.94,.17,.64),BEAM,WOOD)
	box(Vector3(0,.92,.66),Vector3(3,.065,.67),OAK,WOOD)
	for i in 9:
		var x := (i-4)*.291
		box(Vector3(x,1.06,.73),Vector3(.17,.21,.17),[Color("4fba95"),Color("bb4250"),Color("9362ad")][i%3])
		box(Vector3(x,1.2,.73),Vector3(.095,.1,.095),GOLD)
	for side in [-1,1]:
		ivy(Vector3(side*1.64,2.15,1.22),4)
	for i in 14:
		var dye := accent.darkened(.16) if (i/2)%2 else Color("e3b77c")
		var x := (i-6.5)*.262
		box(Vector3(x,2.21,.8),Vector3(.263,.09,.93),dye,0,Basis(Vector3.RIGHT,.36))
		box(Vector3(x,1.966,1.215),Vector3(.26,.19,.085),dye)
		box(Vector3(x,1.863,1.215),Vector3(.16,.067,.08),dye)

func panel(id: String) -> void:
	if id in ["roof","thatch_roof"]:
		var straw := id=="thatch_roof"
		roof(Vector3.ZERO,2,2,.53,Color("d59944" if straw else "af493b"),straw,true)
		return
	if id=="door":
		for side in [-1,1]:
			var z: float = .056*side
			for y in [.24,1.77]:
				box(Vector3(0,y,z),Vector3(.76,.13,.05),BEAM,WOOD)
				for x in [-.29,.29]:
					box(Vector3(x,y,z*1.6),Vector3(.054,.054,.03),GOLD)
			box(Vector3(.27,.88,z),Vector3(.12,.24,.06),INK)
			box(Vector3(.27,.88,z*1.8),Vector3(.089,.089,.065),GOLD)
			var tilt := Basis(Vector3.BACK,PI/4)
			box(Vector3(0,1.37,z),Vector3(.34,.34,.055),BEAM,0,tilt)
			box(Vector3(0,1.37,z*1.5),Vector3(.23,.23,.06),LIGHT,GLASS,tilt)
			box(Vector3(0,1.37,z*2),Vector3(.044,.33,.04),BEAM)
		return
	for side in [-1,1]:
		for z in [-.12,.12]:
			if id=="window_wall":
				box(Vector3(.68*side,1.4,z),Vector3(.29,.94,.1),Color("387869"),WOOD)
				for y in [1.06,1.73]:
					box(Vector3(.68*side,y,z*1.5),Vector3(.29,.07,.05),INK)
				box(Vector3(.48*side,1.43,z),Vector3(.085,1.04,.09),BEAM,WOOD)
				box(Vector3(0,1.4+side*.54,z),Vector3(1.23,.115,.19),OAK,WOOD)
			elif id=="wall":
				box(Vector3(.55*side,1.94,z),Vector3(.94,.11,.095),BEAM,WOOD,Basis(Vector3.BACK,side*PI/4))
			elif id=="doorway":
				box(Vector3(side*.48,2.07,z),Vector3(.21,.14,.16),OAK,WOOD)
	if id=="window_wall":
		box(Vector3(0,1.4,0),Vector3(.9,.066,.081),BEAM)
