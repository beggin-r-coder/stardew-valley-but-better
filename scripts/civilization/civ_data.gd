class_name CivData
extends RefCounted
## Loads and validates all Phase 4 content from data/phase4/*.json into typed,
## immutable definitions. Loaded once (static cache); `reload()` for tests/tools.
##
## Why JSON instead of .tres: villagers, quests and dialogue are many small nested
## records that designers edit as text; a .tres per dialogue node would be
## unmanageable. Every file is validated at load (`errors`), and the unit tests fail
## on any validation error, so a typo cannot ship silently.

const DIR := "res://data/phase4/"

static var loaded := false
static var errors: PackedStringArray = []
static var settlements: Dictionary = {}   # id -> SettlementDefinition
static var npcs: Dictionary = {}          # id -> NPCDefinition
static var merchants: Dictionary = {}     # id -> MerchantDefinition
static var services: Dictionary = {}      # id -> ServiceDefinition
static var quests: Dictionary = {}        # id -> QuestDefinition
static var contracts: Array[ContractGenerationDefinition] = []
static var events: Dictionary = {}        # id -> SettlementEventDefinition
static var dialogues: Dictionary = {}     # id -> DialogueGraph
static var rumors: Array = []             # [{"id","text","source","if"}]
static var factions: Dictionary = {}      # {"list": [...], "hostile": [[a,b],...]}
static var guild: Dictionary = {}         # ranks, points, registration fee
static var economy: Dictionary = {}       # price bounds, relationship/reputation discounts
static var gifts: Dictionary = {}         # points per taste, daily/weekly limits
static var village: Dictionary = {}       # layout (buildings, anchors, lanes, decor)


static func ensure() -> void:
	if not loaded:
		reload()


static func reload() -> void:
	loaded = true
	errors.clear()
	settlements.clear()
	npcs.clear()
	merchants.clear()
	services.clear()
	quests.clear()
	contracts.clear()
	events.clear()
	dialogues.clear()
	_apply_item_values(_read("item_values.json"))
	for d in _read_list("settlements.json"):
		var s := SettlementDefinition.from_dict(d)
		settlements[s.id] = s
	for d in _read_list("npcs.json"):
		var n := NPCDefinition.from_dict(d)
		if npcs.has(n.id):
			errors.append("duplicate npc %s" % n.id)
		npcs[n.id] = n
	for d in _read_list("merchants.json"):
		var m := MerchantDefinition.from_dict(d)
		merchants[m.id] = m
	for d in _read_list("services.json"):
		var sv := ServiceDefinition.from_dict(d)
		services[sv.id] = sv
	for d in _read_list("quests.json"):
		var q := QuestDefinition.from_dict(d)
		if quests.has(q.id):
			errors.append("duplicate quest %s" % q.id)
		quests[q.id] = q
	for d in _read_list("contracts.json"):
		contracts.append(ContractGenerationDefinition.from_dict(d))
	for d in _read_list("events.json"):
		var ev := SettlementEventDefinition.from_dict(d)
		events[ev.id] = ev
	rumors = _read_list("rumors.json")
	factions = _read("factions.json")
	guild = _read("guild.json")
	economy = _read("economy.json")
	gifts = _read("gifts.json")
	village = _read("village_willowbrook.json")
	var dir := DirAccess.open(DIR + "dialogue")
	if dir:
		for f in dir.get_files():
			if f.ends_with(".json"):
				var id := StringName(f.get_basename())
				dialogues[id] = DialogueGraph.from_dict(id, _read("dialogue/" + f))
	_validate()


static func _read(file: String) -> Dictionary:
	var f := FileAccess.open(DIR + file, FileAccess.READ)
	if f == null:
		errors.append("missing %s" % file)
		return {}
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK:
		errors.append("%s: JSON error line %d: %s" % [file, j.get_error_line(), j.get_error_message()])
		return {}
	if j.data is Dictionary:
		return j.data
	if j.data is Array:
		return {"list": j.data}
	errors.append("%s: top level must be an object or array" % file)
	return {}


static func _read_list(file: String) -> Array:
	var d := _read(file)
	var l: Variant = d.get("list", d.get("items", []))
	return (l as Array).filter(func(e: Variant) -> bool: return e is Dictionary) if l is Array else []


## Base values for every sellable item: authored .tres values win, the table fills
## the rest (Phase 4 audit finding 1).
static func _apply_item_values(table: Dictionary) -> void:
	for id in table:
		var it := Registry.get_item(StringName(id))
		if it and it.value <= 0:
			it.value = maxi(int(table[id]), 0)


static func anchors() -> Dictionary:
	var out := {}
	for area in village.get("areas", {}):
		var a: Dictionary = village["areas"][area]
		for k in a.get("anchors", {}):
			out[k] = area
	return out


static func _validate() -> void:
	var anc := anchors()
	for s: SettlementDefinition in settlements.values():
		errors.append_array(s.validate())
	for n: NPCDefinition in npcs.values():
		errors.append_array(n.validate(anc))
		if n.dialogue_id != &"" and not dialogues.has(n.dialogue_id):
			errors.append("%s: dialogue %s missing" % [n.id, n.dialogue_id])
		if n.merchant_id != &"" and not merchants.has(n.merchant_id):
			errors.append("%s: merchant %s missing" % [n.id, n.merchant_id])
		for sid in n.services:
			if not services.has(StringName(sid)):
				errors.append("%s: service %s missing" % [n.id, sid])
		for g in n.loved + n.liked + n.disliked:
			if Registry.get_item(StringName(g)) == null:
				errors.append("%s: gift item %s missing" % [n.id, g])
	for m: MerchantDefinition in merchants.values():
		errors.append_array(m.validate())
		if not npcs.has(m.npc_id):
			errors.append("merchant %s: npc %s missing" % [m.id, m.npc_id])
	for sv: ServiceDefinition in services.values():
		errors.append_array(sv.validate())
	for q: QuestDefinition in quests.values():
		errors.append_array(q.validate(npcs, quests))
	for c in contracts:
		errors.append_array(c.validate())
	for g: DialogueGraph in dialogues.values():
		errors.append_array(g.validate())
	for ev: SettlementEventDefinition in events.values():
		var mid := str(ev.effects.get("merchant", ""))
		if mid != "" and not merchants.has(StringName(mid)):
			errors.append("event %s: merchant %s missing" % [ev.id, mid])
		var ga := str(ev.effects.get("gather_at", ""))
		if ga != "" and not anc.has(ga):
			errors.append("event %s: anchor %s missing" % [ev.id, ga])
	for it: ItemDefinition in Registry.items.values():
		if it.value <= 0 and it.category != ItemDefinition.Category.QUEST:
			errors.append("item %s has no base value" % it.id)
	for e in errors:
		push_warning("CivData: " + e)
