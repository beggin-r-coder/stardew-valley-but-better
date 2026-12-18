extends Node3D
## A fixed stone marker and a floating sliver of blue crystal.
const Art := preload("res://scripts/construction/house_art.gd")
var jewel: MeshInstance3D
var clock := 0.

func _ready() -> void:
	preload("res://scripts/world/sanctuary.gd").new().build(self,Vector3.ZERO,"marker")
	var gem := Art.new()
	if not Art.stock.has("windgem"):
		var tilt := Basis(Vector3.BACK,PI*.25)
		gem.box(Vector3.ZERO,Vector3(.23,.23,.17),Color("246495"),0,tilt)
		gem.box(Vector3(0,0,.086),Vector3(.155,.155,.07),Color("65f6ff"),Art.GLASS,tilt)
		gem.box(Vector3(0,0,.125),Vector3(.04,.2,.035),Color.WHITE,Art.GLASS)
	jewel = gem.mount(self,Vector3.UP*2.31,"windgem")
	clock = global_position.z

func _process(delta: float) -> void:
	clock += delta
	jewel.position.y = 2.31 + roundf(3*sin(clock*2.4))*.036
