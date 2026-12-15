class_name Survival
extends Node
## Gentle hunger and fatigue, advanced by WorldSimulation in game hours.
##
## Modes (Settings.survival_mode): 0 Off, 1 Relaxed (default), 2 Adventure, 3 Survival.
## Rates and penalties per mode live in MODES so balancing is data, not code.
##  * hunger 100 = full. Below `low_hunger` stamina regenerates more slowly; at 0 the
##    regen penalty grows and (Survival mode only) health slowly drains - never below 1.
##  * fatigue 0 = rested. Above `tired` max stamina drops; sleeping resets it.
## The player is never killed by hunger in Relaxed or Adventure.

signal changed(hunger: float, fatigue: float)

const MODES := [
	{"name": "Off", "hunger": 0.0, "fatigue": 0.0, "starve_dps": 0.0},
	{"name": "Relaxed", "hunger": 2.2, "fatigue": 2.6, "starve_dps": 0.0},
	{"name": "Adventure", "hunger": 3.4, "fatigue": 3.6, "starve_dps": 0.0},
	{"name": "Survival", "hunger": 4.5, "fatigue": 4.4, "starve_dps": 2.0},
]
const LOW_HUNGER := 25.0
const TIRED := 75.0
const EXHAUSTED := 92.0

var hunger := 100.0
var fatigue := 0.0
var stats: PlayerStats
var buffs: BuffSystem


func setup(p_stats: PlayerStats, p_buffs: BuffSystem) -> void:
	stats = p_stats
	buffs = p_buffs
	_apply()


static func mode() -> Dictionary:
	return MODES[clampi(Settings.survival_mode, 0, MODES.size() - 1)]


func enabled() -> bool:
	return Settings.survival_mode > 0


func simulate(from_h: float, to_h: float) -> void:
	var dh := to_h - from_h
	if dh <= 0.0 or not enabled():
		return
	var m := mode()
	var hmult := buffs.hunger_rate_mult() if buffs else 1.0
	hunger = clampf(hunger - float(m.hunger) * hmult * dh, 0.0, 100.0)
	fatigue = clampf(fatigue + float(m.fatigue) * dh, 0.0, 100.0)
	if hunger <= 0.0 and float(m.starve_dps) > 0.0 and stats and stats.health > 1.0:
		stats.take_damage(minf(float(m.starve_dps) * dh, stats.health - 1.0))
	_apply()


func eat(amount: float) -> void:
	hunger = clampf(hunger + amount, 0.0, 100.0)
	_apply()


## Sleep: fully rested; the night costs a little food.
func rest(hours: float) -> void:
	fatigue = 0.0
	if enabled():
		hunger = clampf(hunger - hours * float(mode().hunger) * 0.35, 5.0, 100.0)
	_apply()


func stamina_regen_mult() -> float:
	if not enabled():
		return 1.0
	if hunger <= 0.0:
		return 0.4
	if hunger < LOW_HUNGER:
		return 0.65
	return 1.0


func _apply() -> void:
	if stats:
		var b := {}
		if enabled() and fatigue >= TIRED:
			b["max_stamina"] = -20.0 if fatigue < EXHAUSTED else -35.0
		if enabled() and fatigue >= EXHAUSTED:
			b["speed"] = -0.08
		stats.set_modifier(&"fatigue", b)
		stats.regen_multiplier = stamina_regen_mult() * (buffs.stamina_regen_mult() if buffs else 1.0)
	changed.emit(hunger, fatigue)


func status_text() -> String:
	if not enabled():
		return ""
	var parts: PackedStringArray = []
	if hunger <= 0.0:
		parts.append("Starving")
	elif hunger < LOW_HUNGER:
		parts.append("Hungry")
	if fatigue >= EXHAUSTED:
		parts.append("Exhausted")
	elif fatigue >= TIRED:
		parts.append("Tired")
	return ", ".join(parts)


func to_dict() -> Dictionary:
	return {"hunger": hunger, "fatigue": fatigue}


func load_dict(d: Dictionary) -> void:
	hunger = clampf(float(d.get("hunger", 100.0)), 0.0, 100.0)
	fatigue = clampf(float(d.get("fatigue", 0.0)), 0.0, 100.0)
	_apply()
