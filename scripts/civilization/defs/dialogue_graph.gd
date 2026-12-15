class_name DialogueGraph
extends RefCounted
## A branching conversation (data/phase4/dialogue/<id>.json).
##
## {"entries": [{"if": {...}, "node": "greet_friend"}, {"node": "greet"}],
##  "nodes": {"greet": {"text": "...", "next": "x" | null,
##                      "choices": [{"text": "...", "next": "y", "if": {...}, "do": [...]}],
##                      "do": [...]}}}
##
## Conditions ("if") and actions ("do") are plain dictionaries evaluated by
## Civilization.check_condition / run_action (see docs/DIALOGUE_SYSTEM.md), so new
## condition kinds need no change here. Text may use {player}, {npc}, {settlement},
## {gold} and {tier} placeholders.

var id: StringName
var entries: Array = []
var nodes: Dictionary = {}


static func from_dict(p_id: StringName, d: Dictionary) -> DialogueGraph:
	var g := DialogueGraph.new()
	g.id = p_id
	g.entries = d.get("entries", []) if d.get("entries") is Array else []
	g.nodes = d.get("nodes", {}) if d.get("nodes") is Dictionary else {}
	return g


func node(node_id: String) -> Dictionary:
	return nodes.get(node_id, {})


## First entry whose condition passes (an entry without "if" always passes).
func entry_node(check: Callable) -> String:
	for e in entries:
		if not e is Dictionary:
			continue
		if not e.has("if") or bool(check.call(e["if"])):
			return str(e.get("node", ""))
	return ""


func validate() -> PackedStringArray:
	var errs: PackedStringArray = []
	if entries.is_empty():
		errs.append("dialogue %s: no entries" % id)
	for e in entries:
		if not nodes.has(str(e.get("node", ""))):
			errs.append("dialogue %s: entry node %s missing" % [id, e.get("node")])
	for nid in nodes:
		var n: Dictionary = nodes[nid]
		if str(n.get("text", "")) == "":
			errs.append("dialogue %s/%s: empty text" % [id, nid])
		var nx: Variant = n.get("next")
		if nx != null and str(nx) != "" and not nodes.has(str(nx)):
			errs.append("dialogue %s/%s: next %s missing" % [id, nid, nx])
		for c in n.get("choices", []):
			var cn: Variant = c.get("next")
			if cn != null and str(cn) != "" and not nodes.has(str(cn)):
				errs.append("dialogue %s/%s: choice target %s missing" % [id, nid, cn])
	return errs
