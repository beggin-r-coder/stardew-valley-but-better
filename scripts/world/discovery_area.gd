class_name DiscoveryArea
extends Area3D
## A named location. Entering it the first time shows a cinematic title card, plays
## the discovery sting and grants one-time XP. The discovered flag is saved (group
## "persistent"), so titles never repeat after a reload.

signal discovered(area: DiscoveryArea)

@export var persistent_id := ""
@export var title := "Somewhere"
@export var subtitle := ""
@export var radius := 6.0
@export var xp := 40

var is_discovered := false


func _ready() -> void:
	add_to_group(&"persistent")
	add_to_group(&"discoveries")
	collision_layer = 0
	collision_mask = 2  # player body
	monitoring = true
	monitorable = false
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 8.0
	cs.shape = cyl
	add_child(cs)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body is Player:
		return
	if is_discovered:
		# re-entering a known place still counts for "reach" objectives
		GameEvents.entered(StringName(persistent_id.trim_prefix("discover_")))
		return
	var p := body as Player
	if p.is_dead():
		return
	is_discovered = true
	p.progression.add_once_xp(xp, "discover_%s" % persistent_id, "discovery")
	Sound.play(&"discovery")
	discovered.emit(self)


func get_save_state() -> Dictionary:
	return {"d": is_discovered}


func apply_save_state(d: Dictionary) -> void:
	is_discovered = bool(d.get("d", false))


func reset_state() -> void:
	is_discovered = false
