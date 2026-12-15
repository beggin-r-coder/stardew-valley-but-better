class_name CharacterStats
extends Node
## Health, stamina and combat attributes shared by the player and enemies.
##
## Final attributes are always recomputed from scratch: base values + the sum of
## every named modifier source (&"level", &"equip_main_hand", &"equip_body", ...).
## Setting the same source twice replaces it, so equipment and level bonuses are
## applied exactly once no matter how often they are re-sent. The HUD only listens
## to signals; nothing polls.

signal health_changed(value: float, max_value: float)
signal stamina_changed(value: float, max_value: float)
signal damaged(amount: float, crit: bool)
signal died
signal stats_recomputed

const STAT_KEYS := [&"max_health", &"max_stamina", &"attack", &"defense", &"speed", &"crit_chance", &"gather_power"]

@export var base_max_health := 100.0
@export var base_max_stamina := 100.0
@export var base_attack := 0.0
@export var base_defense := 0.0
## Movement speed multiplier (1 = unchanged).
@export var base_speed := 1.0
@export_range(0.0, 1.0) var base_crit_chance := 0.05
@export var base_gather_power := 1.0
@export var stamina_regen_per_sec := 22.0
## Seconds after spending stamina before it starts regenerating.
@export var regen_delay := 0.8

var max_health := 100.0
var max_stamina := 100.0
var attack := 0.0
var defense := 0.0
var speed := 1.0
var crit_chance := 0.05
var gather_power := 1.0

var health := 100.0
var stamina := 100.0
var invulnerable := false
var _regen_wait := 0.0
var _modifiers: Dictionary = {}  # source -> {stat: value}
## Survival / buffs scale stamina regeneration (1 = normal).
var regen_multiplier := 1.0
var _dead := false


func _ready() -> void:
	recompute()
	health = max_health
	stamina = max_stamina


# ------------------------------------------------------------------ modifiers
func set_modifier(source: StringName, bonuses: Dictionary) -> void:
	if bonuses.is_empty():
		_modifiers.erase(source)
	else:
		_modifiers[source] = bonuses.duplicate()
	recompute()


func clear_modifier(source: StringName) -> void:
	if _modifiers.erase(source):
		recompute()


func modifier_sources() -> Array:
	return _modifiers.keys()


func bonus_total(stat: StringName) -> float:
	var t := 0.0
	for src in _modifiers:
		t += float((_modifiers[src] as Dictionary).get(stat, (_modifiers[src] as Dictionary).get(String(stat), 0.0)))
	return t


func recompute() -> void:
	var old_mh := max_health
	var old_ms := max_stamina
	max_health = maxf(base_max_health + bonus_total(&"max_health"), 1.0)
	max_stamina = maxf(base_max_stamina + bonus_total(&"max_stamina"), 1.0)
	attack = base_attack + bonus_total(&"attack")
	defense = maxf(base_defense + bonus_total(&"defense"), 0.0)
	speed = clampf(base_speed + bonus_total(&"speed"), 0.3, 2.0)
	crit_chance = clampf(base_crit_chance + bonus_total(&"crit_chance"), 0.0, 1.0)
	gather_power = maxf(base_gather_power + bonus_total(&"gather_power"), 0.1)
	# raising a maximum also raises the current value by the same amount; lowering clamps
	if max_health > old_mh and not _dead:
		health += max_health - old_mh
	health = minf(health, max_health)
	if max_stamina > old_ms:
		stamina += max_stamina - old_ms
	stamina = minf(stamina, max_stamina)
	stats_recomputed.emit()
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)


# ------------------------------------------------------------------ health
func is_dead() -> bool:
	return _dead


## Applies already-computed damage. Returns the damage actually taken.
func take_damage(amount: float, crit := false) -> float:
	if _dead or invulnerable or amount <= 0.0:
		return 0.0
	var dealt := minf(amount, health)
	health -= dealt
	damaged.emit(dealt, crit)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		health = 0.0
		_dead = true
		died.emit()
	return dealt


func heal(amount: float) -> void:
	if _dead:
		return
	health = clampf(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)


## Brings a dead character back (respawn) with the given fraction of health.
func revive(fraction := 1.0) -> void:
	_dead = false
	health = maxf(max_health * clampf(fraction, 0.01, 1.0), 1.0)
	stamina = max_stamina
	_regen_wait = 0.0
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)


# ------------------------------------------------------------------ stamina
func has_stamina(cost: float) -> bool:
	return cost <= 0.0 or stamina >= cost


## Spends stamina; returns false (and spends nothing) when there is not enough.
func spend_stamina(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if stamina < cost:
		return false
	stamina -= cost
	_regen_wait = regen_delay
	stamina_changed.emit(stamina, max_stamina)
	return true


func restore_stamina(amount: float) -> void:
	stamina = clampf(stamina + amount, 0.0, max_stamina)
	stamina_changed.emit(stamina, max_stamina)


func tick(delta: float) -> void:
	if _regen_wait > 0.0:
		_regen_wait -= delta
		return
	if stamina < max_stamina:
		stamina = minf(stamina + stamina_regen_per_sec * regen_multiplier * delta, max_stamina)
		_on_stamina_regen()
		stamina_changed.emit(stamina, max_stamina)


func _on_stamina_regen() -> void:
	pass
