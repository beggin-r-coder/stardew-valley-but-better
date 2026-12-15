class_name Factions
extends RefCounted
## Faction relations from data/phase4/factions.json. Hostility is symmetric.
## Combat uses this for targeting decisions (guards attack hostile creatures; no
## faction ever targets its own or a friendly one - no friendly fire), and the
## Hurtbox team layers make villagers impossible to hit by the player at all.

static func hostile(a: StringName, b: StringName) -> bool:
	if a == b:
		return false
	for pair in CivData.factions.get("hostile", []):
		if pair is Array and pair.size() == 2:
			if (StringName(pair[0]) == a and StringName(pair[1]) == b) or (StringName(pair[0]) == b and StringName(pair[1]) == a):
				return true
	return false


static func of_enemy(enemy_id: StringName) -> StringName:
	return StringName(str(CivData.factions.get("enemy_factions", {}).get(String(enemy_id), "hostile")))


static func display_name(f: StringName) -> String:
	return str(CivData.factions.get("list", {}).get(String(f), String(f)))
