class_name AttackDefinition
extends Resource
## One attack move (a light-combo step, a heavy swing, an enemy lunge). Pure data:
## the attacker's state machine reads the phase timings, the Hitbox reads the shape,
## DamageCalculator reads the numbers. Timings are seconds of game time, so they are
## frame-rate independent and scale with the weapon's attack speed.
##
##   |-- windup --|-- active --|-- recovery --|
##                ^ hit window  ^ cancel window opens at cancel_from (fraction of recovery)

@export var id: StringName = &""
@export var display_name := ""
## Multiplier on the wielder's weapon damage (final damage = DamageCalculator).
@export var damage_multiplier := 1.0
## Flat damage added after the multiplier (enemy attacks use this alone).
@export var base_damage := 0.0
@export var windup := 0.12
@export var active := 0.1
@export var recovery := 0.22
## Reach in metres from the attacker's centre.
@export var attack_range := 1.35
## Full cone angle in degrees (360 = all around).
@export_range(10.0, 360.0) var arc_degrees := 120.0
## Metres/second of push given to the target (scaled by the target's mass).
@export var knockback := 4.0
@export var stamina_cost := 0.0
## Seconds of hit-stop on a confirmed hit (0.04 - 0.08 feels right).
@export_range(0.0, 0.12) var hitstop := 0.05
## Camera shake strength (0..1) on a confirmed hit.
@export_range(0.0, 1.0) var shake := 0.25
## Distance the attacker lunges forward during the active phase.
@export var lunge := 0.35
## Fraction of the recovery after which a buffered attack / dodge may cancel it.
@export_range(0.0, 1.0) var cancel_from := 0.35
## Sprite animation to play (the whole move is timed to fit it).
@export var animation: StringName = &"attack1"
## Animation frame on which the swing visually connects (impact feedback).
@export var impact_frame := 2
@export var sfx: StringName = &"swing"
@export var impact_sfx: StringName = &"impact"
## Visual effect id: "slash", "slash_wide", "thrust", "slam", "none".
@export var vfx: StringName = &"slash"
## Target is staggered (interrupts its current attack) when hit.
@export var staggers := true


func total_time() -> float:
	return windup + active + recovery


## Phase name at time t (seconds since the attack started).
func phase_at(t: float) -> StringName:
	if t < windup:
		return &"windup"
	if t < windup + active:
		return &"active"
	if t < total_time():
		return &"recovery"
	return &"done"


func can_cancel_at(t: float) -> bool:
	return t >= windup + active + recovery * cancel_from


static func make(p_id: StringName, anim: StringName, dmg_mult: float, w: float, a: float, r: float,
		rng: float, arc: float, kb: float, stam: float) -> AttackDefinition:
	var d := AttackDefinition.new()
	d.id = p_id
	d.animation = anim
	d.damage_multiplier = dmg_mult
	d.windup = w
	d.active = a
	d.recovery = r
	d.attack_range = rng
	d.arc_degrees = arc
	d.knockback = kb
	d.stamina_cost = stam
	return d
