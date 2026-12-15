class_name ContractGenerationDefinition
extends RefCounted
## One family of procedural guild contracts (data/phase4/contracts.json): hunt,
## gather, fish, delivery, explore, craft. A generator picks a target allowed at the
## player's rank and rolls count and reward inside the listed bounds - nothing is
## invented, every target must exist in the content registries.

var kind: StringName       # hunt | gather | fish | delivery | explore | craft
var title_format := ""     # "Hunt: %s"
var objective_type := ""   # QuestDefinition objective type the contract tracks
var combat := false
var weight := 1.0
## [{"target": id, "label": "Forest Slimes", "min_rank": 0, "count": [a, b],
##   "gold_each": [a, b], "points": n}]
var targets: Array = []
var expiry_hours := 72.0


static func from_dict(d: Dictionary) -> ContractGenerationDefinition:
	var c := ContractGenerationDefinition.new()
	c.kind = StringName(str(d.get("kind", "")))
	c.title_format = str(d.get("title", "%s"))
	c.objective_type = str(d.get("objective", ""))
	c.combat = bool(d.get("combat", false))
	c.weight = float(d.get("weight", 1.0))
	c.targets = d.get("targets", []) if d.get("targets") is Array else []
	c.expiry_hours = float(d.get("expiry_hours", 72.0))
	return c


func targets_for_rank(rank: int) -> Array:
	return targets.filter(func(t: Dictionary) -> bool: return int(t.get("min_rank", 0)) <= rank)


func validate() -> PackedStringArray:
	var e: PackedStringArray = []
	if not QuestDefinition.OBJECTIVE_TYPES.has(objective_type):
		e.append("contract %s: bad objective %s" % [kind, objective_type])
	for t in targets:
		var id := str(t.get("target", ""))
		var c: Array = t.get("count", [1, 1])
		var g: Array = t.get("gold_each", [1, 1])
		if c.size() != 2 or int(c[0]) < 1 or int(c[1]) < int(c[0]):
			e.append("contract %s/%s: bad count range" % [kind, id])
		if g.size() != 2 or int(g[0]) < 0 or int(g[1]) < int(g[0]):
			e.append("contract %s/%s: bad reward range" % [kind, id])
		match objective_type:
			"defeat":
				if not ResourceLoader.exists("res://data/enemies/%s.tres" % id):
					e.append("contract %s: enemy %s missing" % [kind, id])
			"discover", "reach":
				pass
			_:
				if id != "" and Registry.get_item(StringName(id)) == null:
					e.append("contract %s: item %s missing" % [kind, id])
	return e
