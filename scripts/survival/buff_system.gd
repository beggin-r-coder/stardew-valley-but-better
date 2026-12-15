class_name BuffSystem
extends Node
## Active timed effects on the player (food, drinks). Rules (see BuffDefinition):
##  * same id again          -> remaining time refreshes to the full duration
##  * same group, stronger   -> replaces the weaker effect
##  * same group, weaker     -> rejected while the stronger one is active
##  * more than MAX_ACTIVE groups -> the effect closest to expiring is dropped
## Stat bonuses go through CharacterStats modifiers ("buff_<group>"), so they are
## applied exactly once and removed exactly once.

signal buffs_changed

const MAX_ACTIVE := 3

var stats: CharacterStats
var active: Array = []  # {def: BuffDefinition, left: float}


func setup(p_stats: CharacterStats) -> void:
	stats = p_stats


## Returns "" when applied/refreshed, otherwise why it was rejected.
func apply(def: BuffDefinition) -> String:
	if def == null:
		return "No effect"
	for e in active:
		var d: BuffDefinition = e.def
		if d.id == def.id:
			e.left = def.duration
			buffs_changed.emit()
			return ""
		if d.group == def.group:
			if def.tier < d.tier:
				return "A stronger %s effect is already active" % d.display_name
			_remove_entry(e)
			break
	if active.size() >= MAX_ACTIVE:
		var oldest: Dictionary = active[0]
		for e in active:
			if float(e.left) < float(oldest.left):
				oldest = e
		_remove_entry(oldest)
	active.append({"def": def, "left": def.duration})
	if stats:
		stats.set_modifier(StringName("buff_%s" % def.group), def.stat_bonuses)
	buffs_changed.emit()
	return ""


func _remove_entry(e: Dictionary) -> void:
	active.erase(e)
	if stats:
		stats.clear_modifier(StringName("buff_%s" % (e.def as BuffDefinition).group))


func has(id: StringName) -> bool:
	for e in active:
		if (e.def as BuffDefinition).id == id:
			return true
	return false


func stamina_regen_mult() -> float:
	var m := 1.0
	for e in active:
		m *= (e.def as BuffDefinition).stamina_regen_mult
	return m


func hunger_rate_mult() -> float:
	var m := 1.0
	for e in active:
		m *= (e.def as BuffDefinition).hunger_rate_mult
	return m


## Advances real time. Expired effects are removed (and their bonuses with them).
func tick(delta: float) -> void:
	if active.is_empty():
		return
	var expired: Array = []
	for e in active:
		e.left = float(e.left) - delta
		var d: BuffDefinition = e.def
		if d.regen_health > 0.0 and stats and not stats.is_dead():
			stats.heal(d.regen_health * delta)
		if float(e.left) <= 0.0:
			expired.append(e)
	for e in expired:
		_remove_entry(e)
	if not expired.is_empty():
		buffs_changed.emit()


func _process(delta: float) -> void:
	tick(delta)


func clear() -> void:
	for e in active.duplicate():
		_remove_entry(e)
	buffs_changed.emit()


func to_dict() -> Array:
	var out: Array = []
	for e in active:
		out.append({"id": String((e.def as BuffDefinition).id), "left": float(e.left)})
	return out


func load_list(a: Array) -> void:
	clear()
	for e in a:
		if e is Dictionary:
			var d := Registry.get_buff(StringName(str(e.get("id", ""))))
			if d:
				apply(d)
				active[active.size() - 1].left = clampf(float(e.get("left", d.duration)), 0.0, d.duration)
	buffs_changed.emit()
