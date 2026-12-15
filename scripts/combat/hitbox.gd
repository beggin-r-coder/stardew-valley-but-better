class_name Hitbox
extends Node3D
## Query-based melee hit detection, owned by an attacker.
##
## Each attack calls begin_swing() once and sweep() every physics frame of its active
## phase. sweep() finds opposing Hurtboxes inside a sphere of the attack's range,
## keeps those inside the attack arc, rejects any whose line of sight is blocked by
## world geometry (no hitting through walls or trees), and never returns the same
## target twice in one swing.

@export var team: StringName = &"player"
## Physics layers that block line of sight (world).
@export_flags_3d_physics var blocking_mask := 1

var swing_id := 0
var _hit_this_swing: Dictionary = {}
var _shape := SphereShape3D.new()
static var _next_swing := 1


func begin_swing() -> int:
	swing_id = _next_swing
	_next_swing += 1
	_hit_this_swing.clear()
	return swing_id


func target_mask() -> int:
	return Hurtbox.LAYER_ENEMY if team == &"player" else Hurtbox.LAYER_PLAYER


## Returns the Hurtboxes newly hit this frame.
func sweep(attack: AttackDefinition, forward: Vector3, range_bonus := 0.0) -> Array[Hurtbox]:
	var out: Array[Hurtbox] = []
	if not is_inside_tree():
		return out
	var space := get_world_3d().direct_space_state
	var origin := global_position
	var reach := attack.attack_range + range_bonus
	_shape.radius = reach + 0.5  # + typical hurtbox radius, refined by the arc test below
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform = Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.5, 0))
	q.collision_mask = target_mask()
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var fwd := Vector3(forward.x, 0, forward.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	for r in space.intersect_shape(q, 16):
		var hb := r.collider as Hurtbox
		if hb == null or not hb.enabled or hb.team == team or _hit_this_swing.has(hb.get_instance_id()):
			continue
		if not in_arc(origin, fwd, hb.global_position, reach + hb.radius, attack.arc_degrees):
			continue
		if not has_line_of_sight(space, origin, hb):
			continue
		_hit_this_swing[hb.get_instance_id()] = true
		out.append(hb)
	return out


## Pure geometry (unit-tested): is `target` within `reach` and inside the cone?
static func in_arc(origin: Vector3, forward: Vector3, target: Vector3, reach: float, arc_degrees: float) -> bool:
	var to := target - origin
	to.y = 0.0
	var d := to.length()
	if d > reach:
		return false
	if d < 0.45 or arc_degrees >= 359.0:
		return true  # overlapping: always hits
	var f := Vector3(forward.x, 0, forward.z).normalized()
	return rad_to_deg(f.angle_to(to / d)) <= arc_degrees * 0.5


func has_line_of_sight(space: PhysicsDirectSpaceState3D, origin: Vector3, hb: Hurtbox) -> bool:
	var from := origin + Vector3(0, 0.6, 0)
	var to := hb.global_position + Vector3(0, 0.6, 0)
	var rq := PhysicsRayQueryParameters3D.create(from, to, blocking_mask)
	rq.collide_with_areas = false
	var owner_body := get_parent() as CollisionObject3D
	var excl: Array[RID] = []
	if owner_body:
		excl.append(owner_body.get_rid())
	var target_body := hb.receiver as CollisionObject3D
	if target_body:
		excl.append(target_body.get_rid())
	rq.exclude = excl
	return space.intersect_ray(rq).is_empty()
