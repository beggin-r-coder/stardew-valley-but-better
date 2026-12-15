class_name Hurtbox
extends Area3D
## Receives hits. Lives on a team-specific physics layer so hitboxes only ever see
## the opposing team (no friendly fire by construction, and checked again by team):
##   layer 5 "player_hurtbox" (bit 16), layer 6 "enemy_hurtbox" (bit 32).
## The receiver (usually the parent body) implements receive_hit(hit: HitInfo) -> bool.

const LAYER_PLAYER := 16
const LAYER_ENEMY := 32

@export var team: StringName = &"enemy"
@export var radius := 0.45
@export var height := 1.0

var receiver: Node
var enabled := true:
	set(v):
		enabled = v
		monitorable = v


func _ready() -> void:
	monitoring = false
	monitorable = enabled
	collision_mask = 0
	collision_layer = LAYER_PLAYER if team == &"player" else LAYER_ENEMY
	if receiver == null:
		receiver = get_parent()
	if get_child_count() == 0:
		var cs := CollisionShape3D.new()
		var sh := CapsuleShape3D.new()
		sh.radius = radius
		sh.height = maxf(height, radius * 2.0)
		cs.shape = sh
		cs.position.y = sh.height * 0.5
		add_child(cs)


func centre() -> Vector3:
	return global_position + Vector3(0, height * 0.5, 0)


func deliver(hit: HitInfo) -> bool:
	if not enabled or receiver == null or not receiver.has_method("receive_hit"):
		return false
	return receiver.receive_hit(hit)
