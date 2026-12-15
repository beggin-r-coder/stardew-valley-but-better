class_name Reputation
extends RefCounted
## Settlement reputation (separate from personal relationships): Unknown,
## Recognized, Respected, Honored, Local hero. Points only go up through quests,
## contracts, events and service to the village; thresholds come from the
## SettlementDefinition.

signal changed(settlement: StringName, points: int, tier: int)
signal tier_reached(settlement: StringName, tier: int)

const MAX_POINTS := 100000

var points: Dictionary = {}  # settlement id -> int


func get_points(s: StringName) -> int:
	return int(points.get(s, 0))


func tier(s: StringName) -> int:
	var def: SettlementDefinition = CivData.settlements.get(s)
	return def.tier_for(get_points(s)) if def else 0


func tier_name(s: StringName) -> String:
	var def: SettlementDefinition = CivData.settlements.get(s)
	return def.tier_names[tier(s)] if def else "Unknown"


func add(s: StringName, amount: int) -> int:
	if amount == 0:
		return 0
	var before_t := tier(s)
	var before := get_points(s)
	points[s] = clampi(before + amount, 0, MAX_POINTS)
	var d := get_points(s) - before
	if d != 0:
		changed.emit(s, get_points(s), tier(s))
		if tier(s) > before_t:
			tier_reached.emit(s, tier(s))
	return d


## Progress inside the current tier: [points into tier, tier span] (span 0 at max).
func tier_progress(s: StringName) -> Vector2i:
	var def: SettlementDefinition = CivData.settlements.get(s)
	if def == null:
		return Vector2i.ZERO
	var t := tier(s)
	var lo := def.reputation_thresholds[t]
	if t + 1 >= def.reputation_thresholds.size():
		return Vector2i(get_points(s) - lo, 0)
	return Vector2i(get_points(s) - lo, def.reputation_thresholds[t + 1] - lo)


func to_dict() -> Dictionary:
	return points.duplicate()


func load_dict(d: Dictionary) -> void:
	points.clear()
	for k in d:
		points[StringName(k)] = clampi(int(d[k]), 0, MAX_POINTS)
