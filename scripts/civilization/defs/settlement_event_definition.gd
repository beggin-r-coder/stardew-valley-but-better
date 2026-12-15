class_name SettlementEventDefinition
extends RefCounted
## A recurring or conditional settlement event (data/phase4/events.json):
## Market Day, Travelling Merchant Visit, Harvest Gathering, Supply Shortage,
## Forest Threat. EventService evaluates triggers in world time, so events also
## happen (and end) while the player sleeps.

var id: StringName
var display_name := ""
var banner := ""
var description := ""
## {"every_days": n, "offset": n, "start": h, "end": h, "chance": 0-1, "weather": [...],
##  "min_day": n}
var trigger: Dictionary = {}
## {"price_mult": {"category"|"item": x}, "gather_at": anchor, "merchant": id,
##  "threat": {"enemy": id, "count": n}, "npc_activity": "celebrate"}
var effects: Dictionary = {}
## Talking to any villager during the event counts as joining it.
var join_reputation := 0
var join_relationship := 0
var priority := 0


static func from_dict(d: Dictionary) -> SettlementEventDefinition:
	var s := SettlementEventDefinition.new()
	s.id = StringName(str(d.get("id", "")))
	s.display_name = str(d.get("name", s.id))
	s.banner = str(d.get("banner", s.display_name))
	s.description = str(d.get("description", ""))
	s.trigger = d.get("trigger", {}) if d.get("trigger") is Dictionary else {}
	s.effects = d.get("effects", {}) if d.get("effects") is Dictionary else {}
	s.join_reputation = int(d.get("join_reputation", 0))
	s.join_relationship = int(d.get("join_relationship", 0))
	s.priority = int(d.get("priority", 0))
	return s


## Deterministic: is this event scheduled on `day` (chance rolled from a day seed)?
func scheduled_on(day: int, weather: String) -> bool:
	var every := int(trigger.get("every_days", 0))
	if day < int(trigger.get("min_day", 1)):
		return false
	if every > 0 and (day - int(trigger.get("offset", 0))) % every != 0:
		return false
	if trigger.has("weather") and not (trigger["weather"] as Array).has(weather):
		return false
	var chance := float(trigger.get("chance", 1.0))
	if chance < 1.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:%d" % [id, day])
		return rng.randf() < chance
	return every > 0 or chance >= 1.0


func active_hours(hour: float) -> bool:
	return hour >= float(trigger.get("start", 8.0)) and hour < float(trigger.get("end", 18.0))
