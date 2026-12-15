class_name PlayerStats
extends CharacterStats
## Player-specific stamina rules on top of CharacterStats: sprinting drains stamina
## continuously and running dry "exhausts" the player until stamina recovers past a
## threshold (prevents stutter-sprinting at 0). Health now has real damage sources
## (enemies); healing comes from food, potions and resting at a campfire.

@export var sprint_cost_per_sec := 16.0
@export var min_stamina_to_sprint := 12.0

var exhausted := false


func can_sprint() -> bool:
	return not exhausted and stamina > 0.5


func drain_sprint(delta: float) -> void:
	stamina = maxf(stamina - sprint_cost_per_sec * delta, 0.0)
	_regen_wait = regen_delay
	if stamina <= 0.0:
		exhausted = true
	stamina_changed.emit(stamina, max_stamina)


func spend_stamina(cost: float) -> bool:
	var ok := super.spend_stamina(cost)
	if ok and stamina <= 0.5:
		exhausted = true
	return ok


func _on_stamina_regen() -> void:
	if exhausted and stamina >= min_stamina_to_sprint:
		exhausted = false


func restore_stamina(amount: float) -> void:
	super.restore_stamina(amount)
	exhausted = false


func to_dict() -> Dictionary:
	return {"health": health, "stamina": stamina}


func load_dict(d: Dictionary) -> void:
	_dead = false
	exhausted = false
	health = clampf(float(d.get("health", max_health)), 1.0, max_health)
	stamina = clampf(float(d.get("stamina", max_stamina)), 0.0, max_stamina)
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)
