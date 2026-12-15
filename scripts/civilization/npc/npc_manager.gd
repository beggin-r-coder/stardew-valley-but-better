class_name NPCManager
extends Node
## Central NPC registry and simulation (one Villager per NPC id, ever).
##
## Two levels of simulation:
##  * ACTIVE  - NPCs in the area the player is in (village street or one interior)
##    walk waypoint paths, animate, bark, react to the player. Decisions ("think")
##    are staggered: at most THINKS_PER_FRAME NPCs re-plan per frame, each at most
##    every THINK_SECONDS, and a path is only requested when the destination
##    changes - never per frame.
##  * LOGICAL - everyone else. WorldSimulation calls simulate(); an NPC simply
##    takes the place its schedule says (anchor, area, hidden flag). Big time skips
##    (sleep) cost one schedule lookup per NPC.
## An NPC whose logical destination lies in the player's area enters it visibly
## through the right door and walks the rest of the way.

signal talk_requested(npc_id: StringName)

const THINK_SECONDS := 0.6
const THINKS_PER_FRAME := 2
const WALK_SPEED := 1.5
const FLEE_SPEED := 2.8
const ARRIVE_DIST := 0.12
const SOCIAL := [&"idle", &"socialize", &"eat"]

var village: VillageArea
var player: Player
var ctx_provider: Callable          # () -> {"hour", "weather", "events", "day", "gather_at", "gather_activity"}
var states: Dictionary = {}          # npc id -> state dictionary (see _fresh_state)
var nodes: Dictionary = {}           # npc id -> Villager
var defs: Dictionary = {}            # npc id -> NPCDefinition (CivData + stress extras)
var current_area := ""
## Most NPCs moving at full rate at once (nearest first); the rest hold position.
var active_budget := 24
var _order: Array = []
var _think_cursor := 0
var _bark_t := 4.0
var _rng := RandomNumberGenerator.new()
var stats := {"thinks": 0, "paths": 0, "active": 0, "stuck_fixes": 0}


func setup(p_village: VillageArea, p_player: Player, p_ctx: Callable) -> void:
	village = p_village
	player = p_player
	ctx_provider = p_ctx
	_rng.seed = 1234
	for id in CivData.npcs:
		_register(CivData.npcs[id])


func _register(def: NPCDefinition) -> void:
	defs[def.id] = def
	var v := Villager.new()
	v.setup(def)
	village.add_child(v)
	v.talk.talk_requested.connect(func(vv: Villager) -> void: talk_requested.emit(vv.def.id))
	nodes[def.id] = v
	states[def.id] = _fresh_state()
	_order.append(def.id)
	_place_logically(def.id)


func _fresh_state() -> Dictionary:
	return {"area": "village", "pos": Vector3.ZERO, "anchor": "", "activity": &"idle", "anim": &"idle", "hidden": false,
		"talk": true, "path": PackedVector3Array(), "pi": 0, "patrol_i": 0, "think": 0.0, "stuck": 0.0, "ghost": 0.0,
		"wait": 0.0, "talking": false, "strike": 0.0, "moving": false}


# ================================================================== planning
func ctx() -> Dictionary:
	return ctx_provider.call() if ctx_provider.is_valid() else {"hour": 12.0, "weather": "clear", "events": [], "day": 1}


## What the schedule wants now: {"anchor", "activity", "anim", "talk", "hidden"}.
func plan(id: StringName, c: Dictionary) -> Dictionary:
	var def: NPCDefinition = defs[id]
	var e := def.entry_at(float(c.get("hour", 12.0)), c)
	if e == null:
		return {"anchor": String(def.home), "activity": &"sleep", "anim": &"rest", "talk": false}
	var anchor := String(e.destination)
	var activity := e.activity
	var anim := e.anim
	# rain sends outdoor activities to their alternative place
	if str(c.get("weather", "clear")) == "rain" and e.alt_destination != &"" and village.anchor_area(anchor) == "village":
		anchor = String(e.alt_destination)
	if activity == &"patrol" and not def.patrol.is_empty():
		anchor = def.patrol[int(states[id].patrol_i) % def.patrol.size()]
	# events pull idle villagers to the gathering spot
	var ga := str(c.get("gather_at", ""))
	if ga != "" and SOCIAL.has(activity) and not def.occupation in [&"guard", &"travelling_merchant"]:
		anchor = ga
		activity = StringName(str(c.get("gather_activity", "socialize")))
		anim = &"interact" if activity == &"celebrate" else &"idle"
	var talk := e.interactable and activity != &"away"
	return {"anchor": anchor, "activity": activity, "anim": anim, "talk": talk,
		"hidden": activity == &"away" or village.is_hidden_anchor(anchor)}


## Where an NPC stands at an anchor: shared social spots get a small per-NPC ring
## offset so villagers do not stack on one point.
func spot(id: StringName, anchor: String, activity: StringName) -> Vector3:
	var p := village.anchor(anchor)
	if p == Vector3.INF:
		return Vector3.INF
	if activity in [&"socialize", &"eat", &"idle", &"celebrate"] and not village.is_hidden_anchor(anchor):
		# NPCs sharing an anchor fill concentric rings (6, 12, 18 ... places), so a
		# crowd (an event gathering, 40 villagers) spreads out instead of stacking.
		var rank := 0
		for other in _order:
			if other == id:
				break
			if states.has(other) and str(states[other].anchor) == anchor:
				rank += 1
		var ring := 1
		var cap := 6
		while rank >= cap:
			rank -= cap
			ring += 1
			cap = 6 * ring
		var a := float(rank) / float(cap) * TAU + float(ring) * 0.5
		p += Vector3(cos(a), 0, sin(a) * 0.75) * 0.85 * float(ring)
	return p


## Logical placement: the NPC is where its schedule says, instantly.
func _place_logically(id: StringName) -> void:
	var st: Dictionary = states[id]
	var pl := plan(id, ctx())
	var p := spot(id, pl.anchor, pl.activity)
	if p == Vector3.INF:
		return
	st.area = village.anchor_area(pl.anchor)
	st.pos = p
	st.anchor = pl.anchor
	st.activity = pl.activity
	st.anim = pl.anim
	st.hidden = pl.hidden
	st.talk = pl.talk
	st.path = PackedVector3Array()
	st.moving = false
	_sync_node(id)


func _sync_node(id: StringName) -> void:
	var st: Dictionary = states[id]
	var v: Villager = nodes[id]
	v.global_position = st.pos
	var shown: bool = st.area == current_area and not bool(st.hidden)
	v.set_shown(shown)
	v.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED
	v.talk.available = bool(st.talk)
	v.talk.busy_reason = "%s is asleep" % (defs[id] as NPCDefinition).display_name if st.activity == &"sleep" else ""
	if shown and not bool(st.moving):
		v.set_anim(st.anim)


# ================================================================== area changes
## The player moved to another area ("" = forest/mine): rebuild who is active.
func set_player_area(area: String) -> void:
	current_area = area
	for id in states:
		if states[id].area != area:
			_place_logically(id)
		_sync_node(id)


## WorldSimulation hook (and after sleeping / loading).
func simulate(_from_h: float, _to_h: float) -> void:
	for id in states:
		var st: Dictionary = states[id]
		if st.area == current_area and current_area != "" and not bool(st.hidden):
			continue  # active NPCs plan themselves
		var pl := plan(id, ctx())
		if pl.anchor == st.anchor and pl.activity == st.activity:
			continue
		var target_area := village.anchor_area(pl.anchor)
		if target_area == current_area and current_area != "":
			_enter_area_visibly(id, pl)
		else:
			_place_logically(id)


## Brings an off-screen NPC into the player's area through the proper door (or out
## of a house it was hidden in) so the player sees it arrive.
func _enter_area_visibly(id: StringName, pl: Dictionary) -> void:
	var st: Dictionary = states[id]
	var start := Vector3.INF
	if st.area == current_area:
		start = st.pos  # was hidden in a house here: step out of the door
	elif current_area == "village":
		var d := village.door_for(st.area)
		start = village.anchor(str(d.get("outside", ""))) if not d.is_empty() else village.anchor("entrance")
	else:
		var d2 := village.door_for(current_area)
		start = village.anchor(str(d2.get("inside", "")))
	if start == Vector3.INF:
		_place_logically(id)
		return
	st.area = current_area
	st.pos = start
	st.hidden = false
	st.anchor = ""
	_sync_node(id)
	_think(id, true)


# ================================================================== per frame
func _physics_process(delta: float) -> void:
	if current_area == "" or village == null:
		return
	var active: Array = []
	for id in _order:
		var st: Dictionary = states[id]
		if st.area == current_area:
			active.append(id)
	stats.active = active.size()
	if active.is_empty():
		return
	# budget: nearest NPCs move at full rate
	var pp := player.global_position if player else Vector3.ZERO
	if active.size() > active_budget:
		active.sort_custom(func(a: StringName, b: StringName) -> bool:
			return (states[a].pos as Vector3).distance_squared_to(pp) < (states[b].pos as Vector3).distance_squared_to(pp))
	var thinks := 0
	for i in active.size():
		var id: StringName = active[i]
		var st: Dictionary = states[id]
		st.think = float(st.think) - delta
		if float(st.think) <= 0.0 and thinks < THINKS_PER_FRAME:
			st.think = THINK_SECONDS + _rng.randf() * 0.2
			thinks += 1
			_think(id)
		if i < active_budget and not bool(st.hidden):
			_move(id, delta)
	_social(delta, active)


func _think(id: StringName, force := false) -> void:
	stats.thinks += 1
	var st: Dictionary = states[id]
	var def: NPCDefinition = defs[id]
	if bool(st.talking):
		return
	if def.occupation == &"guard" and _guard(id):
		return
	if def.occupation != &"guard" and not bool(st.hidden) and _threat_near(st.pos, 6.0):
		var home := String(def.home)
		if st.anchor != home or force:
			_route(id, {"anchor": home, "activity": &"flee", "anim": &"walk", "talk": false, "hidden": village.is_hidden_anchor(home)})
			nodes[id].say("!", 1.5)
		return
	var pl := plan(id, ctx())
	if pl.anchor == st.anchor and pl.activity == st.activity and not force:
		return
	if st.activity == &"patrol" and pl.activity == &"patrol" and not bool(st.moving) and st.anchor != "":
		# arrived at a patrol point: next one
		st.patrol_i = int(st.patrol_i) + 1
		pl = plan(id, ctx())
	_route(id, pl)


func _route(id: StringName, pl: Dictionary) -> void:
	var st: Dictionary = states[id]
	var target_area := village.anchor_area(pl.anchor)
	if target_area == "":
		return
	st.goal = pl
	st.anchor = pl.anchor
	st.activity = pl.activity
	st.talk = pl.talk
	if bool(st.hidden):
		st.hidden = false
		_sync_node(id)
	var via := ""
	if target_area != st.area:
		if st.area != "village":
			via = str(village.door_for(st.area).get("inside", ""))
		else:
			via = str(village.door_for(target_area).get("outside", ""))
	var dest := via if via != "" else String(pl.anchor)
	var path := village.find_path(st.area, st.pos, dest)
	stats.paths += 1
	var final := spot(id, dest, pl.activity) if via == "" else village.anchor(via)
	if final != Vector3.INF:
		path.append(final)
	st.path = path
	st.pi = 0
	st.via = via
	st.stuck = 0.0
	st.moving = not path.is_empty()
	nodes[id].talk.available = bool(pl.talk)
	if not bool(st.moving):
		_arrive(id)


func _move(id: StringName, delta: float) -> void:
	var st: Dictionary = states[id]
	var v: Villager = nodes[id]
	v.tick_visual(delta)
	if bool(st.talking):
		if player:
			v.face_now(player.global_position - v.global_position)
		v.set_anim(&"interact")
		return
	if not bool(st.moving):
		return
	var path: PackedVector3Array = st.path
	if int(st.pi) >= path.size():
		_arrive(id)
		return
	var target: Vector3 = path[int(st.pi)]
	var pos: Vector3 = st.pos
	var to := Vector3(target.x - pos.x, 0, target.z - pos.z)
	var dist := to.length()
	# polite: wait for a player standing in the way, then slip past
	if player and float(st.ghost) <= 0.0:
		var pd := player.global_position - pos
		pd.y = 0.0
		if pd.length() < 0.8 and dist > 0.01 and pd.normalized().dot(to / dist) > 0.5:
			st.wait = float(st.wait) + delta
			v.set_anim(&"idle")
			if float(st.wait) > 1.5:
				st.ghost = 1.6
				st.wait = 0.0
				v.set_solid(false)
				stats.stuck_fixes += 1
			return
	if float(st.ghost) > 0.0:
		st.ghost = float(st.ghost) - delta
		if float(st.ghost) <= 0.0:
			v.set_solid(true)
	var speed := FLEE_SPEED if st.activity == &"flee" else WALK_SPEED
	var step := speed * delta
	if dist <= maxf(step, ARRIVE_DIST):
		pos = Vector3(target.x, pos.y, target.z)
		st.pi = int(st.pi) + 1
		st.stuck = 0.0
	else:
		pos += to / dist * step
		st.stuck = float(st.stuck) + delta
		if float(st.stuck) > 8.0:
			# no waypoint reached for 8 s: hop to it (never stays stuck)
			pos = Vector3(target.x, pos.y, target.z)
			st.pi = int(st.pi) + 1
			st.stuck = 0.0
			stats.stuck_fixes += 1
	pos.y = target.y
	st.pos = pos
	v.global_position = pos
	v.face(to)
	v.set_anim(&"walk", 1.6 if st.activity == &"flee" else 1.0)


func _arrive(id: StringName) -> void:
	var st: Dictionary = states[id]
	st.moving = false
	st.path = PackedVector3Array()
	var via := str(st.get("via", ""))
	if via != "":
		# reached a door: pass through to the other side
		st.via = ""
		var to_area := ""
		var p := Vector3.INF
		if st.area != "village":
			var d := village.door_for(st.area)
			to_area = "village"
			p = village.anchor(str(d.outside))
		else:
			var target_area := village.anchor_area(st.anchor)
			var d2 := village.door_for(target_area)
			to_area = target_area
			p = village.anchor(str(d2.inside))
		st.area = to_area
		st.pos = p
		var goal: Dictionary = st.get("goal", {})
		st.anchor = ""
		_sync_node(id)
		if st.area == current_area and not goal.is_empty():
			_route(id, goal)
		else:
			_place_logically(id)
		return
	var goal2: Dictionary = st.get("goal", {})
	st.anim = goal2.get("anim", &"idle")
	st.hidden = bool(goal2.get("hidden", false))
	var v: Villager = nodes[id]
	if bool(st.hidden):
		_sync_node(id)
		return
	v.face_now(Vector3(0, 0, 1))
	v.set_anim(st.anim)


func _threat_near(p: Vector3, r: float) -> bool:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if (e as Node3D).global_position.distance_to(p) < r:
			return true
	return false


## Guards attack hostile creatures near them. Their kills give no XP or loot
## (Enemy only rewards a Player killer).
func _guard(id: StringName) -> bool:
	var st: Dictionary = states[id]
	var best: Enemy = null
	var bd := 9.0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Enemy
		if en == null or en.is_queued_for_deletion():
			continue
		if not Factions.hostile(&"guards", Factions.of_enemy(en.def.id)):
			continue
		var d := en.global_position.distance_to(st.pos)
		if d < bd:
			bd = d
			best = en
	if best == null:
		return false
	var v: Villager = nodes[id]
	if bd > 1.7:
		st.path = PackedVector3Array([best.global_position])
		st.pi = 0
		st.moving = true
		st.activity = &"guard"
		st.anchor = ""
		st.goal = {"anim": &"idle", "hidden": false}
	else:
		st.moving = false
		v.face_now(best.global_position - v.global_position)
		v.set_anim(&"chop")
		st.strike = float(st.strike) - THINK_SECONDS
		if float(st.strike) <= 0.0:
			st.strike = 1.1
			var hit := HitInfo.new()
			hit.attacker = v
			hit.amount = 14.0
			hit.direction = (best.global_position - v.global_position).normalized()
			hit.knockback = hit.direction * 3.0
			hit.position = best.global_position
			if best.hurtbox:
				best.hurtbox.deliver(hit)
			v.say("Hah!", 0.8)
	return true


func _social(delta: float, active: Array) -> void:
	_bark_t -= delta
	if _bark_t > 0.0 or player == null:
		return
	_bark_t = _rng.randf_range(5.0, 9.0)
	var cands: Array = []
	for id in active:
		var st: Dictionary = states[id]
		if not bool(st.hidden) and not bool(st.moving) and not bool(st.talking) \
				and st.activity in [&"socialize", &"celebrate", &"idle", &"work", &"eat"] \
				and (st.pos as Vector3).distance_to(player.global_position) < 14.0:
			cands.append(id)
	if cands.is_empty():
		return
	var id: StringName = cands[_rng.randi_range(0, cands.size() - 1)]
	var def: NPCDefinition = defs[id]
	var st2: Dictionary = states[id]
	var line := "..."
	if st2.activity == &"celebrate":
		line = ["♪", "Hooray!", "♪ ♪"][_rng.randi_range(0, 2)]
	elif not def.barks.is_empty() and _rng.randf() < 0.7:
		line = def.barks[_rng.randi_range(0, def.barks.size() - 1)]
	nodes[id].say(line, 3.2)
	# a neighbour answers with a speech icon
	for other in cands:
		if other != id and (states[other].pos as Vector3).distance_to(st2.pos) < 2.6:
			nodes[other].say(["Ha!", "Mm-hm.", "...!", "Really?"][_rng.randi_range(0, 3)], 2.4)
			break


# ================================================================== talking
func begin_talk(id: StringName) -> void:
	if states.has(id):
		states[id].talking = true
		states[id].moving = false


func end_talk(id: StringName) -> void:
	if states.has(id):
		states[id].talking = false
		states[id].think = 0.0
		states[id].anchor = ""  # re-plan and resume


func npc_position(id: StringName) -> Vector3:
	return states[id].pos if states.has(id) else Vector3.INF


func npc_area(id: StringName) -> String:
	return states[id].area if states.has(id) else ""


## Where to find an NPC right now, for the journal ("Mira — General Store, working").
func whereabouts(id: StringName) -> String:
	if not states.has(id):
		return ""
	var st: Dictionary = states[id]
	var loc: Dictionary = (CivData.settlements[&"willowbrook"] as SettlementDefinition).locations.get(st.area, {})
	var act := String(st.activity)
	if bool(st.hidden) and st.activity == &"sleep":
		return "At home, asleep"
	if st.activity == &"away":
		return "Away from the village"
	return "%s · %s" % [loc.get("name", st.area), act.capitalize()]


# ================================================================== stress / debug
## Spawns `n` extra villagers with wandering schedules (performance measurement).
func spawn_extras(n: int) -> int:
	var base_ids: Array = CivData.npcs.keys()
	var anchors: Array = village.areas["village"].anchors.keys().filter(func(a: String) -> bool: return not village.is_hidden_anchor(a))
	var made := 0
	var base := 0
	for id in defs:
		if String(id).begins_with("extra_"):
			base += 1
	for i in n:
		var src: NPCDefinition = CivData.npcs[base_ids[i % base_ids.size()]]
		var d := NPCDefinition.new()
		d.id = StringName("extra_%d" % (base + i))
		d.display_name = "Visitor %d" % (i + 1)
		d.body = src.body
		d.palette = src.palette
		d.home = &"entrance"
		d.barks = src.barks
		for h in range(0, 24, 2):
			d.schedule.append(ScheduleEntry.from_dict({"start": h, "end": h + 2, "activity": "socialize",
				"at": anchors[_rng.randi_range(0, anchors.size() - 1)]}))
		_register(d)
		made += 1
	set_player_area(current_area)
	return made


func clear_extras() -> void:
	for id in defs.keys():
		if String(id).begins_with("extra_"):
			(nodes[id] as Node).queue_free()
			nodes.erase(id)
			states.erase(id)
			defs.erase(id)
			_order.erase(id)


func resync_all() -> void:
	for id in states:
		_place_logically(id)


func to_dict() -> Dictionary:
	var out := {}
	for id in states:
		if String(id).begins_with("extra_"):
			continue
		var st: Dictionary = states[id]
		var p: Vector3 = st.pos
		out[String(id)] = {"area": st.area, "pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
			"anchor": st.anchor, "activity": String(st.activity), "hidden": st.hidden, "patrol": st.patrol_i}
	return out


func load_dict(d: Dictionary) -> void:
	for id in states:
		var src: Variant = d.get(String(id))
		var st: Dictionary = states[id]
		st.talking = false
		if src is Dictionary:
			st.patrol_i = maxi(int(src.get("patrol", 0)), 0)
		_place_logically(id)
