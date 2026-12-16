extends Node3D
## A pair of carved stone wings framing the same amber seed as a road wisp.
const Art := preload("res://scripts/construction/house_art.gd")
const BASALT := Color("3f435e")
const JADE := Color("28877b")
const RUNE := Color("66ffd6")
const MOSS := Color("729338")
const PALE := Color("a1a495")
const KEY := "waystone"
var jewel: MeshInstance3D
var clock := 0.

func _ready() -> void:
	var art := Art.new()
	if not Art.stock.has(KEY):
		art.box(Vector3(0,.1,0),Vector3(1.32,.44,.96),BASALT,Art.BRICK)
		art.box(Vector3(0,.37,0),Vector3(1.14,.15,.86),PALE)
		art.box(Vector3(0,.51,0),Vector3(.94,.17,.75),BASALT)
		art.box(Vector3(0,.95,0),Vector3(.77,.84,.6),Color("67667a"),Art.BRICK)
		art.box(Vector3(0,.95,.31),Vector3(.41,.86,.06),Art.INK)
		art.box(Vector3(0,.94,.35),Vector3(.075,.64,.05),RUNE,Art.GLASS)
		for j in 3:
			art.box(Vector3(0,.77+j*.19,.39),Vector3(.145,.145,.05),Art.GOLD,0,Basis(Vector3.BACK,PI/4))
		art.box(Vector3(0,1.4,0),Vector3(.98,.17,.8),BASALT)
		art.box(Vector3(0,1.51,0),Vector3(1.17,.13,.92),Art.GOLD)
		art.box(Vector3(0,1.62,0),Vector3(1.24,.12,.94),JADE)
		for side in [-1,1]:
			for i in 5:
				var pos := Vector3(side*(.4+.136*i),1.72+.134*i,0)
				var tilt := Basis(Vector3.BACK,-side*.38)
				art.box(pos,Vector3(.2,.23+i*.066,.29),BASALT,0,tilt)
				art.box(pos+Vector3(0,.04,.15),Vector3(.12,.17+i*.055,.06),JADE,0,tilt)
				art.box(pos+Vector3(0,.1+i*.029,.19),Vector3(.13,.08,.05),RUNE,Art.GLASS,tilt)
			for i in 7:
				var y := .43-.047*i
				art.box(Vector3(side*(.41+.069*sin(i*1.8)),y,.49),Vector3(.17,.12,.12),MOSS.lightened(.12*(i%3)))
	art.mount(self,Vector3.ZERO,KEY)
	var gem := Art.new()
	if not Art.stock.has("windgem"):
		for i in 3:
			var edge := .54-i*.146
			gem.box(Vector3(0,0,i*.065),Vector3(edge,edge,.2),[Art.INK,Art.GOLD,Color("fff2a0")][i],Art.GLASS if i>0 else 0,Basis(Vector3.BACK,PI/4))
		gem.box(Vector3(0,0,.24),Vector3(.061,.42,.06),Color.WHITE,Art.GLASS)
	jewel = gem.mount(self,Vector3.UP*2.14,"windgem")
	clock = global_position.z

func _process(delta: float) -> void:
	clock += delta
	jewel.position.y = 2.14 + roundf(3*sin(clock*2.4))*.036
