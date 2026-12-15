class_name QuestDefinition
extends RefCounted
## Immutable quest (data/phase4/quests.json). Progress is QuestService runtime state.
##
## Objective types (all event-driven, see QuestService.OBJECTIVE_EVENTS):
##   collect   - have N of an item in the bag at turn-in (possessed; checked live)
##   deliver   - hand N items to the turn-in NPC (consumed at turn-in)
##   acquire   - obtain N items after accepting (gathered, crafted, bought, fished...)
##   defeat    - defeat N enemies of an id ("" = any) by the player's own hand
##   discover  - discover a location; reach - enter a location
##   talk      - talk to an NPC; craft - craft an item; construct - build a piece
##   harvest   - harvest a crop item; fish - catch a fish ("" = any); mine - mine ore
##   purchase  - buy an item from a merchant; survive - stay alive until a game hour
##   complete_quest - another quest completed

enum State { UNAVAILABLE, AVAILABLE, ACCEPTED, IN_PROGRESS, READY, COMPLETED, FAILED, ABANDONED }
const STATE_NAMES := ["Unavailable", "Available", "Accepted", "In progress", "Ready to turn in",
	"Completed", "Failed", "Abandoned"]
const OBJECTIVE_TYPES := ["collect", "deliver", "acquire", "defeat", "discover", "reach", "talk", "craft",
	"construct", "harvest", "fish", "mine", "purchase", "survive", "complete_quest"]

var id: StringName
var title := ""
var category := "side"          # main | side | guild
var giver: StringName = &""
var turn_in: StringName = &""   # "" = completes automatically when READY
var summary := ""
var description := ""
## {"quests": [...], "level": n, "relationship": {"npc": tier}, "reputation": tier, "guild": true}
var requires: Dictionary = {}
## [{"type", "target", "count", "text"}]
var objectives: Array = []
## {"gold", "xp", "items": [[id, n]], "reputation", "relationship": {npc: n}, "guild_points",
##  "unlock_service", "rumor"}
var rewards: Dictionary = {}
## Game hours after acceptance before the quest fails (0 = never).
var time_limit_h := 0.0
var offer_text := ""
var progress_text := ""
var complete_text := ""
var sort_order := 0


static func from_dict(d: Dictionary) -> QuestDefinition:
	var q := QuestDefinition.new()
	q.id = StringName(str(d.get("id", "")))
	q.title = str(d.get("title", q.id))
	q.category = str(d.get("category", "side"))
	q.giver = StringName(str(d.get("giver", "")))
	q.turn_in = StringName(str(d.get("turn_in", d.get("giver", ""))))
	q.summary = str(d.get("summary", ""))
	q.description = str(d.get("description", q.summary))
	q.requires = d.get("requires", {}) if d.get("requires") is Dictionary else {}
	q.objectives = d.get("objectives", []) if d.get("objectives") is Array else []
	q.rewards = d.get("rewards", {}) if d.get("rewards") is Dictionary else {}
	q.time_limit_h = float(d.get("time_limit_h", 0.0))
	q.offer_text = str(d.get("offer", ""))
	q.progress_text = str(d.get("progress", ""))
	q.complete_text = str(d.get("complete", ""))
	q.sort_order = int(d.get("order", 0))
	return q


func objective_count(i: int) -> int:
	return maxi(int((objectives[i] as Dictionary).get("count", 1)), 1)


func validate(npcs: Dictionary, quests: Dictionary) -> PackedStringArray:
	var e: PackedStringArray = []
	if objectives.is_empty():
		e.append("%s: no objectives" % id)
	for o in objectives:
		var t := str(o.get("type", ""))
		if not OBJECTIVE_TYPES.has(t):
			e.append("%s: unknown objective type %s" % [id, t])
		var tgt := str(o.get("target", ""))
		if t in ["collect", "deliver"] and Registry.get_item(StringName(tgt)) == null:
			e.append("%s: objective item %s missing" % [id, tgt])
		elif t in ["acquire", "craft", "harvest", "purchase", "mine", "fish"] and tgt != "" and Registry.get_item(StringName(tgt)) == null:
			e.append("%s: objective item %s missing" % [id, tgt])
		if t == "talk" and not npcs.has(StringName(tgt)):
			e.append("%s: talk target %s missing" % [id, tgt])
		if t == "complete_quest" and not quests.has(StringName(tgt)):
			e.append("%s: quest target %s missing" % [id, tgt])
		if t == "construct" and Registry.get_buildable(StringName(tgt)) == null:
			e.append("%s: buildable %s missing" % [id, tgt])
		if t == "defeat" and tgt != "" and not ResourceLoader.exists("res://data/enemies/%s.tres" % tgt):
			e.append("%s: enemy %s missing" % [id, tgt])
	if giver != &"" and not npcs.has(giver):
		e.append("%s: giver %s missing" % [id, giver])
	if turn_in != &"" and not npcs.has(turn_in):
		e.append("%s: turn-in %s missing" % [id, turn_in])
	for r in rewards.get("items", []):
		if not r is Array or Registry.get_item(StringName(str(r[0]))) == null:
			e.append("%s: reward item %s missing" % [id, r])
	for pq in requires.get("quests", []):
		if not quests.has(StringName(str(pq))):
			e.append("%s: prerequisite %s missing" % [id, pq])
	return e
