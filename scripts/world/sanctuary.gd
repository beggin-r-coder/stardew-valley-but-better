extends "res://scripts/construction/house_art.gd"
## Shared, solid relics on the same texel grid as the cottages.
const ASH := Color("696478")
const CUT := Color("aba59b")
const SUN := Color("d8c9aa")
const BLUE := Color("4cdeff")
const SHADE := Color("273145")

func build(parent: Node3D, at: Vector3, kind: String) -> MeshInstance3D:
	var key := "sanctuary_"+kind
	if not stock.has(key):
		match kind:
			"arch": arch()
			"watcher": watcher()
			"pillar": pillar(Vector3.ZERO,2.27)
			"broken": pillar(Vector3.ZERO,.91)
			_: marker()
	return mount(parent,at,key)

func star(p: Vector3, size: float) -> void:
	var tilt := Basis(Vector3.BACK,PI*.25)
	box(p,Vector3(size,size,.07),SHADE,0,tilt)
	box(p+Vector3.BACK*.05,Vector3(size*.84,size*.84,.046),BLUE,GLASS,tilt)
	box(p+Vector3.BACK*.083,Vector3(size*.64,size*.64,.035),Color("214269"),0,tilt)
	box(p+Vector3.BACK*.11,Vector3(.06,size*.74,.04),Color("d7ffff"),GLASS)
	box(p+Vector3.BACK*.11,Vector3(size*.51,.06,.042),BLUE,GLASS)

func plinth(p: Vector3) -> void:
	box(p+Vector3.UP*.03,Vector3(1.33,.39,1.03),ASH,BRICK)
	box(p+Vector3.UP*.26,Vector3(1.18,.12,.91),SUN)
	box(p+Vector3.UP*.39,Vector3(.98,.19,.73),CUT,BRICK)

func marker() -> void:
	plinth(Vector3.ZERO)
	box(Vector3(0,1.05,0),Vector3(.86,1.2,.56),CUT)
	for side in [-1,1]:
		box(Vector3(side*.46,1.01,0),Vector3(.14,1.18,.43),ASH,BRICK)
		box(Vector3(side*.21,1.74,0),Vector3(.63,.23,.59),SUN,0,Basis(Vector3.BACK,-side*.59))
	box(Vector3(0,1.62,0),Vector3(.5,.32,.54),CUT)
	star(Vector3(0,1.12,.29),.54)
	ivy(Vector3(-.36,1.78,.32),6)
	ivy(Vector3(.42,.49,.49),4)

func pillar(p: Vector3, h: float) -> void:
	box(p+Vector3.UP*.09,Vector3(.96,.53,.91),ASH,BRICK)
	box(p+Vector3.UP*.43,Vector3(.82,.15,.82),SUN)
	box(p+Vector3.UP*(.45+h*.5),Vector3(.64,h,.64),CUT,BRICK)
	for side in [-1,1]:
		box(p+Vector3(side*.265,.45+h*.5,.32),Vector3(.115,h,.095),SUN)
	box(p+Vector3.UP*(.43+h),Vector3(.79,.18,.78),ASH)
	box(p+Vector3.UP*(.59+h),Vector3(.97,.19,.86),SUN)
	ivy(p+Vector3(-.19,h+.71,.41),7)
	if h>1.: star(p+Vector3(0,h*.67+.4,.34),.29)

func arch() -> void:
	for side in [-1,1]:
		var foot := Vector3(side*1.55,0,0)
		pillar(foot,1.96)
		standard(foot+Vector3(side*.61,2.45,.45))
		box(foot+Vector3(side*.34,2.49,.34),Vector3(.78,.13,.24),BEAM,WOOD)
	# Radial voussoirs with a high central keystone.
	for i in 15:
		var angle := float(i-7)*PI/15.
		var p := Vector3(1.55*sin(angle),2.56+1.55*cos(angle),0)
		var rot := Basis(Vector3.BACK,-angle)
		box(p,Vector3(.355,.57,.67),CUT.darkened(.05*(i%3)),0,rot)
		box(p+rot.y*.29,Vector3(.4,.12,.77),SUN,0,rot)
		box(p-rot.y*.26,Vector3(.29,.11,.72),ASH,0,rot)
		if i in [2,4,11,13]: ivy(p+Vector3(0,.32,.42),5+i%4)
	box(Vector3(0,4.18,0),Vector3(.62,.84,.83),SUN)
	star(Vector3(0,4.18,.42),.46)

func watcher() -> void:
	# Hooded stone guardian with a downward-pointing sword.
	plinth(Vector3.ZERO)
	for i in 6:
		box(Vector3(0,.57+i*.16,0),Vector3(.91-.07*i,.18,.64-.044*i),CUT.darkened(.12*(i%2)))
	box(Vector3(0,1.61,0),Vector3(.83,.35,.57),ASH)
	box(Vector3(0,1.99,0),Vector3(.57,.54,.53),CUT)
	box(Vector3(0,2.29,0),Vector3(.41,.12,.39),SUN)
	box(Vector3(0,1.97,.269),Vector3(.37,.34,.04),SHADE)
	for side in [-1,1]:
		box(Vector3(side*.089,2.01,.3),Vector3(.088,.042,.035),BLUE,GLASS)
		box(Vector3(side*.32,1.51,.32),Vector3(.27,.63,.27),CUT,0,Basis(Vector3.BACK,-side*.78))
		box(Vector3(side*.44,1.74,.02),Vector3(.35,.28,.6),SUN)
	box(Vector3(0,.99,.44),Vector3(.134,.94,.097),SUN)
	box(Vector3(0,1.27,.45),Vector3(.65,.086,.15),GOLD)
	star(Vector3(0,1.28,.54),.18)
	ivy(Vector3(-.46,1.9,.34),5)
