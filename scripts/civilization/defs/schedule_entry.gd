class_name ScheduleEntry
extends RefCounted
## One block of an NPC's day. Hours are 0-24; an entry whose end is lower than its
## start wraps past midnight (22 -> 6). When several entries match, the highest
## priority wins; on a tie the later entry in the list wins (so overrides go last).

var start := 0.0
var end := 24.0
## idle, work, rest, sleep, eat, socialize, shop, patrol, ...
var activity: StringName = &"idle"
## Anchor id in the NPC's area (village or an interior), e.g. "store_counter".
var destination: StringName = &""
## Used when conditions block the main destination (e.g. rain -> indoors).
var alt_destination: StringName = &""
## Animation played on arrival (idle, chop, gather, sit, rest, use, interact).
var anim: StringName = &"idle"
## false = the NPC is busy (sleeping, ...): talking is refused with a line.
var interactable := true
var priority := 0
## {"weather": ["rain"], "not_weather": [...], "event": "market_day", "no_event": true, "days": [1,3]}
var conditions: Dictionary = {}


static func from_dict(d: Dictionary) -> ScheduleEntry:
	var e := ScheduleEntry.new()
	e.start = float(d.get("start", 0.0))
	e.end = float(d.get("end", 24.0))
	e.activity = StringName(str(d.get("activity", "idle")))
	e.destination = StringName(str(d.get("at", "")))
	e.alt_destination = StringName(str(d.get("alt", "")))
	e.anim = StringName(str(d.get("anim", "idle")))
	e.interactable = bool(d.get("talk", true))
	e.priority = int(d.get("priority", 0))
	e.conditions = d.get("if", {}) if d.get("if") is Dictionary else {}
	return e


func covers(hour: float) -> bool:
	if is_equal_approx(start, end):
		return true
	if start < end:
		return hour >= start and hour < end
	return hour >= start or hour < end


## ctx: {"weather": String, "events": [active event ids], "day": int}
func conditions_met(ctx: Dictionary) -> bool:
	var w := str(ctx.get("weather", "clear"))
	if conditions.has("weather") and not (conditions["weather"] as Array).has(w):
		return false
	if conditions.has("not_weather") and (conditions["not_weather"] as Array).has(w):
		return false
	var events: Array = ctx.get("events", [])
	if conditions.has("event") and not events.has(str(conditions["event"])):
		return false
	if conditions.has("no_event") and not events.is_empty():
		return false
	if conditions.has("days"):
		var dow := (int(ctx.get("day", 1)) - 1) % 7
		if not (conditions["days"] as Array).has(dow):
			return false
	return true
