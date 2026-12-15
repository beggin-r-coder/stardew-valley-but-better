class_name QuestService
extends RefCounted
## Quest runtime: states, objective progress, turn-in and rewards.
##
## Progress is event-driven (GameEvents -> on_event); nothing polls. Item objectives
## distinguish three meanings:
##   * possessed  ("collect"): counted live from the bag; never stored
##   * acquired   ("acquire"): items obtained after accepting (gathered, crafted,
##                 bought, fished, harvested, mined) - stored progress
##   * delivered  ("deliver"): taken from the bag at turn-in, atomically
## Rewards are granted exactly once (the `rewarded` flag is saved). Item rewards
## that do not fit in the bag become pending rewards, claimable later, so nothing
## is lost and nothing is granted twice.

signal changed(quest_id: StringName)
signal completed(quest_id: StringName)
signal objective_progressed(quest_id: StringName, index: int, value: int, needed: int)

const S := QuestDefinition.State
## Which GameEvents feed which objective types (see Civilization._connect_events).
const OBJECTIVE_EVENTS := {
	"defeat": ["defeat"], "discover": ["discover"], "reach": ["reach", "discover"], "talk": ["talk"],
	"craft": ["craft"], "construct": ["construct"], "harvest": ["harvest"], "fish": ["fish"],
	"mine": ["mine"], "purchase": ["purchase"], "complete_quest": ["complete_quest"],
	"acquire": ["gather", "craft", "harvest", "fish", "mine", "purchase", "loot"],
}

## quest id -> {"state": int, "progress": [int], "accepted_h": float, "rewarded": bool, "count": int}
var records: Dictionary = {}
var tracked: StringName = &""
## [{"quest": id, "items": [[item, n]]}] - item rewards waiting for bag space
var pending: Array = []
## Facts that happened before a quest was accepted (discoveries etc.).
var discovered: Dictionary = {}


func state(id: StringName) -> int:
	return int(records.get(id, {}).get("state", S.UNAVAILABLE))


func rec(id: StringName) -> Dictionary:
	if not records.has(id):
		records[id] = {"state": S.UNAVAILABLE, "progress": [], "accepted_h": 0.0, "rewarded": false, "count": 0}
	return records[id]


func is_active(id: StringName) -> bool:
	return state(id) in [S.ACCEPTED, S.IN_PROGRESS, S.READY]


func active_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in records:
		if is_active(id):
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool:
		return _order(a) < _order(b))
	return out


func _order(id: StringName) -> int:
	var q: QuestDefinition = CivData.quests.get(id)
	return q.sort_order if q else 999


## Moves UNAVAILABLE quests whose requirements are met to AVAILABLE.
## `check` evaluates a requirement dictionary (Civilization.requirements_met).
func refresh(check: Callable) -> void:
	for id in CivData.quests:
		var q: QuestDefinition = CivData.quests[id]
		var st := state(id)
		if st == S.UNAVAILABLE and bool(check.call(q.requires)):
			rec(id).state = S.AVAILABLE
			changed.emit(id)


## Quests this NPC can offer now (available or abandoned earlier).
func offers_for(npc: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in CivData.quests:
		var q: QuestDefinition = CivData.quests[id]
		if q.giver == npc and state(id) in [S.AVAILABLE, S.ABANDONED]:
			out.append(id)
	return out


## Active quests whose turn-in is this NPC.
func turn_ins_for(npc: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in active_ids():
		var q: QuestDefinition = CivData.quests[id]
		if q.turn_in == npc:
			out.append(id)
	return out


func accept(id: StringName, now_h: float, inv: Inventory) -> bool:
	var q: QuestDefinition = CivData.quests.get(id)
	if q == null or not state(id) in [S.AVAILABLE, S.ABANDONED]:
		return false
	var r := rec(id)
	r.state = S.ACCEPTED
	r.progress = []
	for i in q.objectives.size():
		r.progress.append(0)
	r.accepted_h = now_h
	r.count = int(r.get("count", 0)) + 1
	# facts already true count immediately (a ruin found before the quest was taken)
	for i in q.objectives.size():
		var o: Dictionary = q.objectives[i]
		var t := str(o.type)
		var tgt := StringName(str(o.get("target", "")))
		if t in ["discover", "reach"] and discovered.has(tgt):
			r.progress[i] = q.objective_count(i)
		elif t == "complete_quest" and state(tgt) == S.COMPLETED:
			r.progress[i] = 1
	r.state = S.IN_PROGRESS
	if tracked == &"":
		tracked = id
	_update_ready(id, inv)
	changed.emit(id)
	return true


func abandon(id: StringName) -> bool:
	if not is_active(id):
		return false
	var r := rec(id)
	r.state = S.ABANDONED
	r.progress = []
	if tracked == id:
		tracked = &""
		var a := active_ids()
		if not a.is_empty():
			tracked = a[0]
	changed.emit(id)
	return true


## One gameplay fact. `kind` is an OBJECTIVE_EVENTS source; target "" in an
## objective matches anything of that kind.
func on_event(kind: String, target: StringName, qty: int, inv: Inventory) -> void:
	if kind == "discover" or kind == "reach":
		discovered[target] = true
	for id in active_ids():
		var q: QuestDefinition = CivData.quests[id]
		var r := rec(id)
		var touched := false
		for i in q.objectives.size():
			var o: Dictionary = q.objectives[i]
			var t := str(o.type)
			if not OBJECTIVE_EVENTS.get(t, []).has(kind):
				continue
			var ot := str(o.get("target", ""))
			if ot != "" and StringName(ot) != target:
				continue
			var need := q.objective_count(i)
			if int(r.progress[i]) >= need:
				continue
			r.progress[i] = mini(int(r.progress[i]) + maxi(qty, 1), need)
			touched = true
			objective_progressed.emit(id, i, int(r.progress[i]), need)
		if touched:
			_update_ready(id, inv)
			changed.emit(id)


## Live progress for display: collect/deliver show items currently possessed.
func progress_of(id: StringName, i: int, inv: Inventory) -> int:
	var q: QuestDefinition = CivData.quests.get(id)
	if q == null:
		return 0
	var o: Dictionary = q.objectives[i]
	var need := q.objective_count(i)
	if str(o.type) in ["collect", "deliver"]:
		return mini(inv.count_item(StringName(str(o.target))) if inv else 0, need)
	var r := rec(id)
	return int(r.progress[i]) if i < r.progress.size() else 0


func objectives_done(id: StringName, inv: Inventory) -> bool:
	var q: QuestDefinition = CivData.quests.get(id)
	if q == null:
		return false
	for i in q.objectives.size():
		if progress_of(id, i, inv) < q.objective_count(i):
			return false
	return true


## Re-evaluates READY (items in the bag can change it both ways).
func _update_ready(id: StringName, inv: Inventory) -> void:
	var r := rec(id)
	if not r.state in [S.IN_PROGRESS, S.READY]:
		return
	var ready := objectives_done(id, inv)
	var ns := S.READY if ready else S.IN_PROGRESS
	if ns != r.state:
		r.state = ns
		changed.emit(id)


func refresh_ready(inv: Inventory) -> void:
	for id in active_ids():
		_update_ready(id, inv)


## Turn-in: takes delivered items (all or nothing), marks COMPLETED and returns the
## reward dictionary to apply - or {} if not ready / already rewarded.
func turn_in(id: StringName, inv: Inventory) -> Dictionary:
	var q: QuestDefinition = CivData.quests.get(id)
	if q == null or state(id) != S.READY or not objectives_done(id, inv):
		return {}
	var r := rec(id)
	if bool(r.get("rewarded", false)):
		return {}
	# atomic delivery: verify everything first, then remove
	var take := {}
	for o in q.objectives:
		if str(o.type) == "deliver":
			var item := StringName(str(o.target))
			take[item] = int(take.get(item, 0)) + maxi(int(o.get("count", 1)), 1)
	for item in take:
		if inv.count_item(item) < int(take[item]):
			return {}
	for item in take:
		inv.remove_item(item, int(take[item]))
		GameEvents.note("delivered")
		GameEvents.item_delivered.emit(item, int(take[item]), q.turn_in)
	r.state = S.COMPLETED
	r.rewarded = true
	if tracked == id:
		tracked = &""
		var a := active_ids()
		if not a.is_empty():
			tracked = a[0]
	changed.emit(id)
	completed.emit(id)
	return q.rewards


## Quests with no turn-in NPC complete as soon as they are ready.
func auto_complete(inv: Inventory) -> Array[StringName]:
	var done: Array[StringName] = []
	for id in active_ids():
		var q: QuestDefinition = CivData.quests[id]
		if q.turn_in == &"" and state(id) == S.READY:
			done.append(id)
	return done


func fail_expired(now_h: float) -> Array[StringName]:
	var failed: Array[StringName] = []
	for id in active_ids():
		var q: QuestDefinition = CivData.quests[id]
		if q.time_limit_h > 0.0 and now_h - float(rec(id).accepted_h) > q.time_limit_h:
			rec(id).state = S.FAILED
			failed.append(id)
			changed.emit(id)
	return failed


func to_dict() -> Dictionary:
	var out := {}
	for id in records:
		var r: Dictionary = records[id]
		out[String(id)] = {"s": r.state, "p": r.progress.duplicate(), "t": r.accepted_h, "r": r.rewarded, "n": r.get("count", 0)}
	return {"records": out, "tracked": String(tracked), "pending": pending.duplicate(true), "known": discovered.keys().map(func(k: Variant) -> String: return String(k))}


func load_dict(d: Dictionary) -> void:
	records.clear()
	pending.clear()
	discovered.clear()
	var src: Dictionary = d.get("records", {}) if d.get("records") is Dictionary else {}
	for k in src:
		var id := StringName(k)
		var q: QuestDefinition = CivData.quests.get(id)
		if q == null or not src[k] is Dictionary:
			continue  # quest removed from content: drop its record
		var r: Dictionary = src[k]
		var prog: Array = []
		var sp: Array = r.get("p", []) if r.get("p") is Array else []
		for i in q.objectives.size():
			prog.append(clampi(int(sp[i]) if i < sp.size() else 0, 0, q.objective_count(i)))
		records[id] = {"state": clampi(int(r.get("s", 0)), 0, S.ABANDONED), "progress": prog,
			"accepted_h": float(r.get("t", 0.0)), "rewarded": bool(r.get("r", false)), "count": int(r.get("n", 0))}
		if records[id].rewarded:
			records[id].state = S.COMPLETED  # never re-grant
	tracked = StringName(str(d.get("tracked", "")))
	if not is_active(tracked):
		tracked = &""
	if d.get("pending") is Array:
		for p in d["pending"]:
			if p is Dictionary and p.get("items") is Array:
				pending.append(p)
	if d.get("known") is Array:
		for k in d["known"]:
			discovered[StringName(str(k))] = true
