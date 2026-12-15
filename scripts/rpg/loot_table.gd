class_name LootTable
extends Resource
## Rolls drops. Pure function of (entries, rng, context) so it is unit-testable.
## context keys: "night" (bool), "level" (int), "first_kill" (bool).

@export var entries: Array[LootEntry] = []


func roll(rng: RandomNumberGenerator, context: Dictionary = {}) -> Array:
	var out: Array = []  # [[ItemDefinition, qty], ...]
	for e in entries:
		if e == null or e.item == null:
			continue
		if not condition_met(e.condition, context):
			continue
		if not e.guaranteed and rng.randf() >= e.chance:
			continue
		var q := rng.randi_range(e.min_quantity, maxi(e.min_quantity, e.max_quantity))
		if q > 0:
			out.append([e.item, q])
	return out


static func condition_met(cond: String, context: Dictionary) -> bool:
	if cond == "":
		return true
	if cond == "night":
		return bool(context.get("night", false))
	if cond == "day":
		return not bool(context.get("night", false))
	if cond == "first_kill":
		return bool(context.get("first_kill", false))
	if cond.begins_with("level>="):
		return int(context.get("level", 1)) >= int(cond.trim_prefix("level>="))
	return false
