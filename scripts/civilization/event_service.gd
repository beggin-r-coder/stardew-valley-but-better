class_name EventService
extends RefCounted
## Settlement events (Market Day, Travelling Merchant, Harvest Gathering, Supply
## Shortage, Forest Threat). State is derived from world time and the day's weather:
## `evaluate(now_h, weather)` recomputes the active set, so an event skipped over by
## sleep simply never "starts" - no queued effects pile up. Start/end transitions are
## reported once per event instance (instance key = "<id>@<day>").

signal started(event_id: StringName)
signal ended(event_id: StringName)

var active: Array[StringName] = []
## instance key -> true: events the player joined (join rewards granted once)
var joined: Dictionary = {}
## instance key -> true: start announced (no double banners after a reload)
var announced: Dictionary = {}
## Debug/forced events: id -> end hour (absolute)
var forced: Dictionary = {}


static func day_of(now_h: float) -> int:
	return int(floor(now_h / 24.0)) + 1


static func instance_key(id: StringName, now_h: float) -> String:
	return "%s@%d" % [id, day_of(now_h)]


func evaluate(now_h: float, weather: String) -> void:
	var day := day_of(now_h)
	var hour := fmod(now_h, 24.0)
	var now: Array[StringName] = []
	for id in CivData.events:
		var ev: SettlementEventDefinition = CivData.events[id]
		var on := ev.scheduled_on(day, weather) and ev.active_hours(hour)
		if forced.has(id) and now_h < float(forced[id]):
			on = true
		if on:
			now.append(id)
	for k in forced.keys():
		if now_h >= float(forced[k]):
			forced.erase(k)
	for id in active:
		if not now.has(id):
			ended.emit(id)
	var prev := active.duplicate()
	active = now
	active.sort_custom(func(a: StringName, b: StringName) -> bool:
		return (CivData.events[a] as SettlementEventDefinition).priority > (CivData.events[b] as SettlementEventDefinition).priority)
	for id in active:
		if not prev.has(id):
			var key := instance_key(id, now_h)
			if not announced.has(key):
				announced[key] = true
				started.emit(id)


func is_active(id: StringName) -> bool:
	return active.has(id)


func names() -> Array:
	return active.map(func(id: StringName) -> String: return String(id))


## Price modifiers of every active event, merged (multiplicative).
func price_mods() -> Dictionary:
	var out := {"buy_mult": 1.0, "sell_mult": 1.0, "buy_mult_items": {}, "sell_mult_items": {}, "sell_mult_tags": {}}
	for id in active:
		var fx: Dictionary = (CivData.events[id] as SettlementEventDefinition).effects
		out.buy_mult *= float(fx.get("buy_mult", 1.0))
		out.sell_mult *= float(fx.get("sell_mult", 1.0))
		for k in ["buy_mult_items", "sell_mult_items", "sell_mult_tags"]:
			var src: Dictionary = fx.get(k, {})
			for item in src:
				out[k][item] = float(out[k].get(item, 1.0)) * float(src[item])
	return out


## Marks the player as having joined an active event; true only the first time.
func join(id: StringName, now_h: float) -> bool:
	if not is_active(id):
		return false
	var key := instance_key(id, now_h)
	if joined.has(key):
		return false
	joined[key] = true
	return true


func force(id: StringName, now_h: float, hours := 6.0) -> bool:
	if not CivData.events.has(id):
		return false
	forced[id] = now_h + hours
	announced.erase(instance_key(id, now_h))
	return true


func to_dict(now_h: float) -> Dictionary:
	# only keep instance keys from the last two weeks (bounded)
	var cut := day_of(now_h) - 14
	var keep := func(d: Dictionary) -> Dictionary:
		var o := {}
		for k in d:
			if int(str(k).get_slice("@", 1)) >= cut:
				o[k] = true
		return o
	return {"joined": keep.call(joined), "announced": keep.call(announced), "forced": forced.duplicate()}


func load_dict(d: Dictionary) -> void:
	joined = d.get("joined", {}).duplicate() if d.get("joined") is Dictionary else {}
	announced = d.get("announced", {}).duplicate() if d.get("announced") is Dictionary else {}
	forced.clear()
	if d.get("forced") is Dictionary:
		for k in d["forced"]:
			if CivData.events.has(StringName(k)):
				forced[StringName(k)] = float(d["forced"][k])
	active.clear()
