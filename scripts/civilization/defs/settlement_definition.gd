class_name SettlementDefinition
extends RefCounted
## Immutable description of a settlement (data/phase4/settlements.json).
## Runtime state (reputation, discovery) lives in Reputation / Civilization.

var id: StringName
var display_name := ""
var description := ""
## No hostile spawns inside; guards defend it.
var safe_zone := true
## location id -> {"name": String, "kind": "street"|"interior"|..., "building": id}
var locations: Dictionary = {}
## Reputation points needed for each tier (ascending, first must be 0).
var reputation_thresholds: Array[int] = [0, 100, 300, 600, 1000]
var tier_names: PackedStringArray = ["Unknown", "Recognized", "Respected", "Honored", "Local hero"]
var discovery_xp := 40
var npc_ids: PackedStringArray = []


static func from_dict(d: Dictionary) -> SettlementDefinition:
	var s := SettlementDefinition.new()
	s.id = StringName(str(d.get("id", "")))
	s.display_name = str(d.get("name", s.id))
	s.description = str(d.get("description", ""))
	s.safe_zone = bool(d.get("safe_zone", true))
	s.locations = d.get("locations", {}) if d.get("locations") is Dictionary else {}
	if d.get("reputation_thresholds") is Array:
		s.reputation_thresholds.clear()
		for v in d["reputation_thresholds"]:
			s.reputation_thresholds.append(int(v))
	if d.get("tier_names") is Array:
		s.tier_names = PackedStringArray(d["tier_names"])
	s.discovery_xp = int(d.get("discovery_xp", 40))
	s.npc_ids = PackedStringArray(d.get("npcs", []))
	return s


func tier_for(points: int) -> int:
	var t := 0
	for i in reputation_thresholds.size():
		if points >= reputation_thresholds[i]:
			t = i
	return t


func validate() -> PackedStringArray:
	var e: PackedStringArray = []
	if id == &"":
		e.append("settlement without id")
	if reputation_thresholds.is_empty() or reputation_thresholds[0] != 0:
		e.append("%s: reputation thresholds must start at 0" % id)
	for i in range(1, reputation_thresholds.size()):
		if reputation_thresholds[i] <= reputation_thresholds[i - 1]:
			e.append("%s: reputation thresholds must ascend" % id)
	if tier_names.size() != reputation_thresholds.size():
		e.append("%s: tier_names and thresholds differ in length" % id)
	return e
