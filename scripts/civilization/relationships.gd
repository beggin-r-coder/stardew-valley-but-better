class_name Relationships
extends RefCounted
## Player <-> NPC relationship points with tiers (Stranger .. Close friend).
## Gains are rate-limited per game day (one talk bonus per NPC per day, gifts per
## day and per week from gifts.json) so spamming talk or gifts cannot farm points.
## Day index = absolute game hours / 24, from WorldSimulation (one clock).

signal changed(npc_id: StringName, points: int, tier: int)

var points: Dictionary = {}       # npc_id -> int
var talks: Dictionary = {}        # npc_id -> total conversations (first meeting = 0)
var last_talk_day: Dictionary = {} # npc_id -> day index of last talk bonus
var gift_log: Dictionary = {}     # npc_id -> [day indices of accepted gifts]
var cfg: Dictionary = {}


func setup(p_cfg: Dictionary) -> void:
	cfg = p_cfg


func get_points(npc: StringName) -> int:
	return int(points.get(npc, 0))


func thresholds() -> Array:
	return cfg.get("thresholds", [0, 60, 180, 400, 700])


func tier(npc: StringName) -> int:
	var p := get_points(npc)
	var t := 0
	var th := thresholds()
	for i in th.size():
		if p >= int(th[i]):
			t = i
	return t


func tier_name(npc: StringName) -> String:
	var names: Array = cfg.get("tier_names", ["Stranger", "Acquaintance", "Friendly", "Trusted", "Close friend"])
	return str(names[clampi(tier(npc), 0, names.size() - 1)])


func change(npc: StringName, delta: int) -> int:
	var before := get_points(npc)
	var after := clampi(before + delta, int(cfg.get("relationship_min", -200)), int(cfg.get("relationship_max", 1000)))
	points[npc] = after
	if after != before:
		changed.emit(npc, after, tier(npc))
	return after - before


func first_meeting(npc: StringName) -> bool:
	return int(talks.get(npc, 0)) == 0


## A conversation. Returns the points granted (0 if already talked today).
func talk(npc: StringName, day: int) -> int:
	talks[npc] = int(talks.get(npc, 0)) + 1
	if int(last_talk_day.get(npc, -1)) == day:
		return 0
	last_talk_day[npc] = day
	return change(npc, int(cfg.get("talk_points", 6)))


## Why a gift would be refused now ("" = allowed). Checked BEFORE the item is taken.
func gift_block_reason(npc: StringName, day: int) -> String:
	var log: Array = gift_log.get(npc, [])
	var today := log.filter(func(d: Variant) -> bool: return int(d) == day).size()
	if today >= int(cfg.get("per_day", 1)):
		return "already received a gift today"
	var week := log.filter(func(d: Variant) -> bool: return int(d) > day - 7).size()
	if week >= int(cfg.get("per_week", 2)):
		return "has had enough gifts this week"
	return ""


## Records an accepted gift and applies its points. The caller removes the item only
## after gift_block_reason() returned "" and before calling this (consumed on success).
func record_gift(npc: StringName, day: int, taste: String) -> int:
	var log: Array = gift_log.get(npc, [])
	log.append(day)
	# keep only the last week (bounded save size)
	gift_log[npc] = log.filter(func(d: Variant) -> bool: return int(d) > day - 7)
	var pts: Dictionary = cfg.get("points", {})
	return change(npc, int(pts.get(taste, 0)))


func to_dict() -> Dictionary:
	return {"points": points.duplicate(), "talks": talks.duplicate(), "last_talk": last_talk_day.duplicate(),
		"gifts": gift_log.duplicate(true)}


func load_dict(d: Dictionary) -> void:
	points.clear()
	talks.clear()
	last_talk_day.clear()
	gift_log.clear()
	for src in [[d.get("points"), points], [d.get("talks"), talks], [d.get("last_talk"), last_talk_day]]:
		if src[0] is Dictionary:
			for k in src[0]:
				src[1][StringName(k)] = int(src[0][k])
	if d.get("gifts") is Dictionary:
		for k in d["gifts"]:
			if d["gifts"][k] is Array:
				gift_log[StringName(k)] = (d["gifts"][k] as Array).map(func(v: Variant) -> int: return int(v))
	for k in points:
		points[k] = clampi(int(points[k]), int(cfg.get("relationship_min", -200)), int(cfg.get("relationship_max", 1000)))
