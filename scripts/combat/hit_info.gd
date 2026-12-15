class_name HitInfo
extends RefCounted
## One resolved hit, passed from a Hitbox to the receiving Hurtbox owner.

var attacker: Node3D
var attack: AttackDefinition
var amount := 0.0
var crit := false
var knockback := Vector3.ZERO
var position := Vector3.ZERO
var direction := Vector3.FORWARD  ## attacker -> target, flattened
var swing_id := 0
