class_name PlayerStats
extends Node
## Health + stamina. Sprinting consumes stamina; consumables restore it.
## Health has no damage source yet in Phase 1 (combat arrives later) but is fully
## functional (restored by food, saved/loaded) so the HUD shows real data.

signal health_changed(value: float, max_value: float)
signal stamina_changed(value: float, max_value: float)

@export var max_health := 100.0
@export var max_stamina := 100.0
@export var sprint_cost_per_sec := 16.0
@export var stamina_regen_per_sec := 20.0
@export var regen_delay := 0.7
@export var min_stamina_to_sprint := 12.0

var health := 100.0
var stamina := 100.0
var _regen_wait := 0.0
var exhausted := false


func _ready() -> void:
	health = max_health
	stamina = max_stamina


func can_sprint() -> bool:
	return not exhausted and stamina > 0.5


func drain_sprint(delta: float) -> void:
	stamina = maxf(stamina - sprint_cost_per_sec * delta, 0.0)
	_regen_wait = regen_delay
	if stamina <= 0.0:
		exhausted = true
	stamina_changed.emit(stamina, max_stamina)


func tick(delta: float) -> void:
	if _regen_wait > 0.0:
		_regen_wait -= delta
		return
	if stamina < max_stamina:
		stamina = minf(stamina + stamina_regen_per_sec * delta, max_stamina)
		if exhausted and stamina >= min_stamina_to_sprint:
			exhausted = false
		stamina_changed.emit(stamina, max_stamina)


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)


func restore_stamina(amount: float) -> void:
	stamina = clampf(stamina + amount, 0.0, max_stamina)
	exhausted = false
	stamina_changed.emit(stamina, max_stamina)


func to_dict() -> Dictionary:
	return {"health": health, "stamina": stamina}


func load_dict(d: Dictionary) -> void:
	health = clampf(float(d.get("health", max_health)), 1.0, max_health)
	stamina = clampf(float(d.get("stamina", max_stamina)), 0.0, max_stamina)
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)
