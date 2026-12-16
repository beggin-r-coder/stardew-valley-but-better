class_name Wayhouse
extends RefCounted
## Shared regional stalls face south, with the door line on the original anchor.
const HOUSE_ART := preload("res://scripts/construction/house_art.gd")
const HUES := ["317768","b44832","365a8e","ca5731","375766","327697","76448a"]

func build(parent: Node3D,p: Vector3,b: int) -> void:
	var art := HOUSE_ART.new()
	var id := "post_%d"%b
	if not HOUSE_ART.stock.has(id): art.stall(Color(HUES[b]),b==2)
	art.mount(parent,p,id)
	var body := StaticBody3D.new()
	body.position = p+Vector3(0,0,-1.02)
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.8,3.6,2.86)
	cs.shape = shape
	cs.position.y = 1.5
	body.add_child(cs)
