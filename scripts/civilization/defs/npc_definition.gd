class_name NPCDefinition
extends RefCounted
## Immutable villager description (data/phase4/npcs.json). Everything that changes
## during play (position, activity, relationship, gifts) lives in NPCState /
## Relationships, keyed by `id`, so definitions can be edited without breaking saves.

var id: StringName
var display_name := ""
var title := ""
var occupation: StringName = &"villager"
var settlement: StringName = &"willowbrook"
## Body atlas (villager, worker, elder, guard) + 25-colour palette (5 ramps).
var body := "villager"
var palette: Array = []
var faction: StringName = &"villagers"
var home: StringName = &""          # anchor id the NPC sleeps at
var schedule: Array[ScheduleEntry] = []
var dialogue_id: StringName = &""
var merchant_id: StringName = &""
var services: PackedStringArray = []
## Gift preferences by item id and by item tag (tag match is weaker than id match).
var loved: PackedStringArray = []
var liked: PackedStringArray = []
var disliked: PackedStringArray = []
var liked_tags: PackedStringArray = []
var disliked_tags: PackedStringArray = []
var traits: PackedStringArray = []
## Short lines spoken as world barks (speech icons) while socializing.
var barks: PackedStringArray = []
var sprite_scale := 1.0
## Guards: anchors visited in order while the activity is "patrol".
var patrol: PackedStringArray = []


static func from_dict(d: Dictionary) -> NPCDefinition:
	var n := NPCDefinition.new()
	n.id = StringName(str(d.get("id", "")))
	n.display_name = str(d.get("name", n.id))
	n.title = str(d.get("title", ""))
	n.occupation = StringName(str(d.get("occupation", "villager")))
	n.settlement = StringName(str(d.get("settlement", "willowbrook")))
	n.body = str(d.get("body", "villager"))
	n.palette = d.get("palette", []) if d.get("palette") is Array else []
	n.faction = StringName(str(d.get("faction", "villagers")))
	n.home = StringName(str(d.get("home", "")))
	for e in d.get("schedule", []):
		if e is Dictionary:
			n.schedule.append(ScheduleEntry.from_dict(e))
	n.dialogue_id = StringName(str(d.get("dialogue", n.id)))
	n.merchant_id = StringName(str(d.get("merchant", "")))
	n.services = PackedStringArray(d.get("services", []))
	var g: Dictionary = d.get("gifts", {}) if d.get("gifts") is Dictionary else {}
	n.loved = PackedStringArray(g.get("loved", []))
	n.liked = PackedStringArray(g.get("liked", []))
	n.disliked = PackedStringArray(g.get("disliked", []))
	n.liked_tags = PackedStringArray(g.get("liked_tags", []))
	n.disliked_tags = PackedStringArray(g.get("disliked_tags", []))
	n.traits = PackedStringArray(d.get("traits", []))
	n.barks = PackedStringArray(d.get("barks", []))
	n.sprite_scale = float(d.get("scale", 1.0))
	n.patrol = PackedStringArray(d.get("patrol", []))
	return n


func full_name() -> String:
	return "%s %s" % [title, display_name] if title != "" else display_name


## "loved", "liked", "neutral" or "disliked" for an item.
func gift_taste(item: ItemDefinition) -> String:
	if item == null:
		return "neutral"
	var sid := String(item.id)
	if loved.has(sid):
		return "loved"
	if disliked.has(sid):
		return "disliked"
	if liked.has(sid):
		return "liked"
	for t in item.tags:
		if disliked_tags.has(t):
			return "disliked"
	for t in item.tags:
		if liked_tags.has(t):
			return "liked"
	return "neutral"


## The entry that applies at `hour` (highest priority, last wins on a tie).
func entry_at(hour: float, ctx: Dictionary) -> ScheduleEntry:
	var best: ScheduleEntry = null
	for e in schedule:
		if e.covers(hour) and e.conditions_met(ctx):
			if best == null or e.priority >= best.priority:
				best = e
	return best


func validate(anchors: Dictionary) -> PackedStringArray:
	var e: PackedStringArray = []
	if id == &"":
		e.append("npc without id")
	if schedule.is_empty():
		e.append("%s: empty schedule" % id)
	if palette.size() != 5:
		e.append("%s: palette needs 5 ramps" % id)
	for r in palette:
		if not r is Array or (r as Array).size() != 5:
			e.append("%s: each palette ramp needs 5 colours" % id)
	if not anchors.is_empty():
		if not anchors.has(String(home)):
			e.append("%s: unknown home anchor %s" % [id, home])
		for s in schedule:
			if s.destination != &"" and not anchors.has(String(s.destination)):
				e.append("%s: unknown schedule anchor %s" % [id, s.destination])
			if s.alt_destination != &"" and not anchors.has(String(s.alt_destination)):
				e.append("%s: unknown alt anchor %s" % [id, s.alt_destination])
		for pa in patrol:
			if not anchors.has(pa):
				e.append("%s: unknown patrol anchor %s" % [id, pa])
	# every hour of the day must resolve to something (no gaps)
	for h in 24:
		if entry_at(h + 0.5, {"weather": "clear", "day": 1}) == null:
			e.append("%s: no schedule entry at %d:30" % [id, h])
			break
	return e
