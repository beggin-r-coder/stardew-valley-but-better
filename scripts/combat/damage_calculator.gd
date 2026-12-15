class_name DamageCalculator
extends RefCounted
## Pure damage maths (no scene access) so it is unit-testable.
##
##   raw    = weapon_damage * attack.damage_multiplier + attack.base_damage + attacker.attack
##   crit   = raw * CRIT_MULTIPLIER with probability attacker.crit_chance
##   final  = max(1, crit_raw * ARMOR_K / (ARMOR_K + defender.defense))   (rounded)
##
## Defense therefore has diminishing returns and can never fully negate a hit.

const CRIT_MULTIPLIER := 1.6
const ARMOR_K := 20.0


## Returns {"amount": float, "crit": bool, "raw": float}.
static func compute(attack: AttackDefinition, weapon_damage: float, attacker_attack: float, crit_chance: float,
		defender_defense: float, roll: float) -> Dictionary:
	var raw := weapon_damage * attack.damage_multiplier + attack.base_damage + attacker_attack
	raw = maxf(raw, 0.0)
	var crit := roll < clampf(crit_chance, 0.0, 1.0)
	if crit:
		raw *= CRIT_MULTIPLIER
	var final := raw * ARMOR_K / (ARMOR_K + maxf(defender_defense, 0.0))
	return {"amount": maxf(roundf(final), 1.0), "crit": crit, "raw": raw}


## Knockback velocity applied to a target of the given mass (1 = player-sized).
static func knockback_velocity(from: Vector3, to: Vector3, strength: float, mass := 1.0) -> Vector3:
	var d := to - from
	d.y = 0.0
	if d.length_squared() < 0.0001:
		d = Vector3.FORWARD
	return d.normalized() * strength / maxf(mass, 0.1)
