class_name RumorLog
extends RefCounted
## Rumours the player has heard (journal "Rumours" tab). A rumour may reveal a
## location on the map. Order follows rumors.json; conditional rumours appear only
## when their condition holds (checked by the caller's condition function).

signal learned(rumor_id: String)

var known: Array = []        # rumour ids in the order heard
var revealed: Dictionary = {} # location id -> true (map hints)


func has(id: String) -> bool:
	return known.has(id)


func next_unknown(check: Callable) -> Dictionary:
	for r in CivData.rumors:
		var id := str(r.get("id", ""))
		if id == "" or known.has(id):
			continue
		if r.has("if") and not bool(check.call(r["if"])):
			continue
		return r
	return {}


func learn(id: String) -> bool:
	if known.has(id):
		return false
	for r in CivData.rumors:
		if str(r.get("id", "")) == id:
			known.append(id)
			if str(r.get("reveals", "")) != "":
				revealed[str(r.reveals)] = true
			learned.emit(id)
			return true
	return false


func text_of(id: String) -> String:
	for r in CivData.rumors:
		if str(r.get("id", "")) == id:
			return str(r.get("text", ""))
	return ""


func to_dict() -> Dictionary:
	return {"known": known.duplicate(), "revealed": revealed.keys()}


func load_dict(d: Dictionary) -> void:
	known.clear()
	revealed.clear()
	if d.get("known") is Array:
		for id in d["known"]:
			if not known.has(str(id)):
				known.append(str(id))
	if d.get("revealed") is Array:
		for k in d["revealed"]:
			revealed[str(k)] = true
