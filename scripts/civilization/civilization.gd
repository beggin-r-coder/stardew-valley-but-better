class_name Civilization
extends Node
## Phase 4 glue: owns the settlement services (gold, relationships, reputation,
## merchants, quests, guild, events, rumours), Willowbrook itself (VillageArea +
## NPCManager) and the flows that cross them:
##   * conditions and actions for dialogue / quests / rumours (check, run_action)
##   * conversations, gifts, paid services, quest turn-ins and reward application
##   * gameplay facts from GameEvents -> quest and contract progress
##   * village travel and interior transitions (one location model with the mine)
##   * settlement events (banners, joins, Forest Threat spawns), the safe zone
##   * save/load of all of the above (world.civ, save v4)
## UI never mutates services directly; it calls the methods here.

signal changed                                  # anything the HUD / journal shows
signal area_changed(area: String)               # "" = outside Willowbrook
signal conversation_requested(npc_id: StringName)
signal board_requested(kind: String)            # "notice" | "contracts"
signal message(text: String, warning: bool)

const SETTLEMENT := &"willowbrook"
## Region-side road sign to Willowbrook: beside the ruins-to-gate path, well clear
## of the sealed eastern gate and the ruins (both protected landmarks).
const REGION_SIGN := Vector3(35.6, 0.0, -13.2)
const SIM_INTERVAL := 0.25

var systems: WorldSystems
var player: Player
var wallet := Wallet.new()
var relationships := Relationships.new()
var reputation := Reputation.new()
var local_market: MerchantService
var merchants := MerchantService.new()
var quests := QuestService.new()
var guild := GuildService.new()
var events := EventService.new()
var rumors := RumorLog.new()
var collection := CollectionLog.new()
var village: VillageArea
var npcs: NPCManager
var region_sign: CivInteractable

var area := ""                    # "" | "village" | interior id
var visited := false
var blueprints: Dictionary = {}   # buildable id -> true
var room_night := -1              # night index the tavern room is paid for
var show_markers := true          # optional quest markers (journal setting)
var talking_to: StringName = &""
var _threats: Array[Enemy] = []
var _threat_key := ""
var _day := -1
var _busy := false
var _safe_t := 0.0
var _join_t := 0.0
var _refresh_queued := false
var _scan_queued := false
var _collect_quiet := false


func setup(p_systems: WorldSystems) -> void:
	systems = p_systems
	player = systems.player
	CivData.ensure()
	for e in CivData.errors:
		push_warning("CivData: %s" % e)
	relationships.setup(CivData.gifts)
	guild.setup(CivData.guild)
	merchants.setup(CivData.economy, now())
	wallet.max_gold = int(CivData.economy.get("max_gold", Wallet.DEFAULT_MAX))
	wallet.load_dict({}, int(CivData.economy.get("start_gold", 30)))
	village = VillageArea.new()
	village.name = "Willowbrook"
	systems.world.add_child(village)
	npcs = NPCManager.new()
	npcs.name = "NPCs"
	add_child(npcs)
	npcs.setup(village, player, npc_context)
	npcs.talk_requested.connect(func(id: StringName) -> void: conversation_requested.emit(id))
	for c in village.doors + village.interactables:
		if not c.activated.is_connected(_on_civ_action):
			c.activated.connect(_on_civ_action)
	systems.construction.blueprint_check = blueprint_reason
	systems.construction.indoor_check = village.is_interior
	systems.sim.register(self, SIM_INTERVAL, "civilization")
	events.started.connect(_on_event_started)
	events.ended.connect(_on_event_ended)
	quests.changed.connect(func(_id: StringName) -> void: changed.emit())
	guild.changed.connect(func() -> void: changed.emit())
	guild.rank_up.connect(func(r: int) -> void:
		_say("Guild rank up: %s!" % guild.rank_name(r))
		_hud_title("Guild Rank: %s" % guild.rank_name(r), "New contracts are open to you"))
	wallet.changed.connect(func(_g: int, _d: int, _r: String) -> void: changed.emit())
	reputation.tier_reached.connect(func(_s: StringName, t: int) -> void:
		_hud_title("Willowbrook: %s" % reputation.tier_name(SETTLEMENT), "Your reputation grows")
		if t > 0:
			quests.refresh(requirements_met))
	rumors.learned.connect(func(_id: String) -> void: changed.emit())
	player.inventory.changed.connect(_queue_ready_refresh)
	collection.build_from_game()
	collection.entry_added.connect(_on_collected)
	player.inventory.changed.connect(_queue_item_scan)
	changed.connect(_queue_markers)
	_connect_facts()
	_add_region_sign.call_deferred()
	quests.refresh(requirements_met)
	_day = world_day()
	events.evaluate(now(), weather_name())
	guild.generate_board(now())
	guild.generate_weekly(now())


func now() -> float:
	return systems.sim.now()


func world_day() -> int:
	return systems.world_time.day


func hour() -> float:
	return systems.world_time.hour


func weather_name() -> String:
	match systems.weather.kind:
		WeatherSystem.Kind.LIGHT_RAIN, WeatherSystem.Kind.HEAVY_RAIN:
			return "rain"
		WeatherSystem.Kind.CLOUDY:
			return "cloudy"
		WeatherSystem.Kind.FOG:
			return "fog"
	return "clear"


func settlement() -> SettlementDefinition:
	return CivData.settlements.get(SETTLEMENT)


## Schedule context for NPCs: time, weather, active events and the strongest
## gathering spot.
func npc_context() -> Dictionary:
	var gather := ""
	var act := "socialize"
	for id in events.active:
		var fx: Dictionary = (CivData.events[id] as SettlementEventDefinition).effects
		if fx.has("gather_at"):
			gather = str(fx.gather_at)
			act = str(fx.get("npc_activity", "socialize"))
			break
	return {"hour": hour(), "weather": weather_name(), "events": events.names(), "day": world_day(),
		"gather_at": gather, "gather_activity": act}


# ================================================================== conditions / actions
## Evaluates a condition dictionary (all keys must hold). Used by dialogue entries
## and choices, rumours, and quest requirements. Unknown keys fail closed.
func check(cond: Variant, npc: StringName = &"") -> bool:
	if cond == null:
		return true
	if not cond is Dictionary:
		return false
	for k in cond:
		var v: Variant = cond[k]
		var ok := false
		match str(k):
			"first_meeting":
				ok = relationships.first_meeting(npc) == bool(v)
			"event":
				ok = events.is_active(StringName(str(v)))
			"no_event":
				ok = not events.is_active(StringName(str(v)))
			"weather":
				ok = (v as Array).has(weather_name()) if v is Array else weather_name() == str(v)
			"tier_min":
				ok = relationships.tier(npc) >= int(v)
			"rep_min", "reputation":
				ok = reputation.tier(SETTLEMENT) >= int(v)
			"time":
				ok = _in_hours(hour(), float(v[0]), float(v[1])) if v is Array and v.size() == 2 else false
			"guild":
				ok = guild.registered == bool(v)
			"rank_min":
				ok = guild.registered and guild.rank() >= int(v)
			"gold_min":
				ok = wallet.gold >= int(v)
			"level":
				ok = player.progression.level >= int(v)
			"quests":
				ok = true
				for q in (v as Array if v is Array else [v]):
					if quests.state(StringName(str(q))) != QuestDefinition.State.COMPLETED:
						ok = false
			"quest_completed":
				ok = quests.state(StringName(str(v))) == QuestDefinition.State.COMPLETED
			"quest_active":
				ok = quests.is_active(StringName(str(v)))
			"has_item":
				ok = v is Array and v.size() == 2 and player.inventory.count_item(StringName(str(v[0]))) >= int(v[1])
			"not":
				ok = not check(v, npc)
			_:
				push_warning("Civilization: unknown condition '%s'" % k)
				ok = false
		if not ok:
			return false
	return true


func requirements_met(req: Dictionary) -> bool:
	return check(req)


static func _in_hours(h: float, a: float, b: float) -> bool:
	return (h >= a and h < b) if a <= b else (h >= a or h < b)


## Runs one dialogue action. Returns a message for the UI ("" = nothing to show).
func run_action(a: Dictionary, npc: StringName = &"") -> String:
	var out := PackedStringArray()
	for k in a:
		var v: Variant = a[k]
		match str(k):
			"register_guild":
				var why := guild.register(wallet)
				out.append("Registered with the Adventurers' Guild (Bronze)" if why == "" else why)
				if why == "":
					quests.refresh(requirements_met)
			"gold":
				out.append("+%d gold" % wallet.add(int(v), "dialogue:%s" % npc))
			"reputation":
				reputation.add(SETTLEMENT, int(v))
			"relationship":
				relationships.change(npc, int(v))
			"rumor":
				if rumors.learn(str(v)):
					out.append("New rumour noted in your journal")
			"accept_quest":
				if accept_quest(StringName(str(v))):
					out.append("Quest accepted")
			_:
				push_warning("Civilization: unknown action '%s'" % k)
	changed.emit()
	return ", ".join(out)


## Text placeholders: {player} {npc} {settlement} {gold} {tier}.
func fill(text: String, npc: StringName = &"") -> String:
	var d: NPCDefinition = CivData.npcs.get(npc)
	return text.replace("{player}", "traveller").replace("{npc}", d.display_name if d else "") \
		.replace("{settlement}", settlement().display_name if settlement() else "Willowbrook") \
		.replace("{gold}", str(wallet.gold)).replace("{tier}", relationships.tier_name(npc))


# ================================================================== conversation
## Opens a conversation: returns the first dialogue node id. The talk bonus and
## the "talk" objective fire here (first meeting is decided before counting).
func begin_conversation(npc: StringName) -> String:
	var def: NPCDefinition = CivData.npcs.get(npc)
	if def == null:
		return ""
	talking_to = npc
	npcs.begin_talk(npc)
	var g: DialogueGraph = CivData.dialogues.get(def.dialogue_id)
	var node := g.entry_node(func(c: Variant) -> bool: return check(c, npc)) if g else ""
	var gained := relationships.talk(npc, world_day())
	GameEvents.talked(npc)
	if gained > 0:
		changed.emit()
	return node


func end_conversation() -> void:
	if talking_to != &"":
		npcs.end_talk(talking_to)
	talking_to = &""


func dialogue_node(npc: StringName, node_id: String) -> Dictionary:
	var def: NPCDefinition = CivData.npcs.get(npc)
	var g: DialogueGraph = CivData.dialogues.get(def.dialogue_id) if def else null
	return g.node(node_id) if g else {}


## Choices of a dialogue node whose conditions hold.
func node_choices(npc: StringName, node: Dictionary) -> Array:
	var out: Array = []
	for c in node.get("choices", []):
		if c is Dictionary and check(c.get("if"), npc):
			out.append(c)
	return out


## The standard menu after the greeting: trade, quests, gifts, services, goodbye.
## Each entry {"id", "label", "enabled", "reason"}.
func npc_options(npc: StringName) -> Array:
	var def: NPCDefinition = CivData.npcs.get(npc)
	var out: Array = []
	if def == null:
		return out
	for qid in quests.turn_ins_for(npc):
		var q: QuestDefinition = CivData.quests[qid]
		var ready := quests.state(qid) == QuestDefinition.State.READY
		out.append({"id": "turnin:%s" % qid, "label": "Hand in: %s" % q.title, "enabled": ready,
			"reason": "" if ready else "Not finished yet"})
	for qid in quests.offers_for(npc):
		out.append({"id": "offer:%s" % qid, "label": "Ask about work: %s" % (CivData.quests[qid] as QuestDefinition).title,
			"enabled": true, "reason": ""})
	if def.merchant_id != &"" and CivData.merchants.has(def.merchant_id):
		var open := merchant_open(def.merchant_id)
		out.append({"id": "trade", "label": "Trade", "enabled": open, "reason": "" if open else "Shop closed"})
	for sid in def.services:
		var s: ServiceDefinition = CivData.services.get(StringName(sid))
		if s == null or s.kind == &"repair":
			continue
		var why := service_block_reason(s.id)
		var price := service_price(s.id)
		out.append({"id": "service:%s" % s.id, "label": "%s (%s)" % [s.display_name, "free" if price == 0 else "%dg" % price],
			"enabled": why == "", "reason": why})
	if def.services.has("repair"):
		out.append({"id": "repair", "label": "Repair", "enabled": true, "reason": ""})
	if def.occupation == &"guild_master":
		out.append({"id": "contracts", "label": "Contracts", "enabled": guild.registered,
			"reason": "" if guild.registered else "Register first"})
	if not pending_rewards_empty():
		out.append({"id": "pending", "label": "Collect held rewards", "enabled": true, "reason": ""})
	var gw := relationships.gift_block_reason(npc, world_day())
	out.append({"id": "gift", "label": "Give a gift", "enabled": gw == "",
		"reason": "" if gw == "" else "%s %s" % [def.display_name, gw]})
	out.append({"id": "bye", "label": "Goodbye", "enabled": true, "reason": ""})
	return out


func merchant_open(mid: StringName) -> bool:
	var m: MerchantDefinition = CivData.merchants.get(mid)
	if m == null:
		return false
	if m.travelling:
		return events.is_active(&"travelling_merchant")
	return true


func market() -> MerchantService:
	return local_market if local_market else merchants

func shop_ctx(npc: StringName) -> Dictionary:
	var mods := events.price_mods().duplicate(true)
	if systems and systems.game is Game and systems.game.frontier:
		var f: Frontier = systems.game.frontier
		if f.current>=0 and area=="" and not systems.underground:
			var local: String = Geography.BIOMES[f.current].broker
			var factor := 0.88 if local==String(npc) else 1.08
			if f.current==2 and Frontier.route(hour()).arrived and hour()<15: factor *= 0.95
			var wanted := ["iron_ore","herb","wood","trout","bread","planks","crystal"][f.current] as String
			var prices: Dictionary = mods.get("sell_mult_items",{})
			prices[wanted] = float(prices.get(wanted,1.0))*1.22
			mods["sell_mult_items"] = prices
			mods["buy_mult"] = float(mods.get("buy_mult",1.0))*factor
	return {"rep_tier": reputation.tier(SETTLEMENT), "rel_tier": relationships.tier(npc), "mods": mods}


func buy(npc: StringName, mid: StringName, item_id: StringName, qty: int) -> Dictionary:
	if not merchant_open(mid):
		return {"ok": false, "reason": "Shop closed", "gold": 0}
	var r := market().buy(mid, item_id, qty, shop_ctx(npc), player.inventory, wallet)
	if r.ok:
		_maybe_join_market()
		changed.emit()
	return r


func sell(npc: StringName, mid: StringName, slot: int, qty: int) -> Dictionary:
	if not merchant_open(mid):
		return {"ok": false, "reason": "Shop closed", "gold": 0}
	var r := market().sell(mid, player.inventory, slot, qty, shop_ctx(npc), wallet)
	if r.ok:
		_maybe_join_market()
		changed.emit()
	return r


# ================================================================== gifts
## Gives one item from a bag slot. The item is consumed only when accepted.
func give_gift(npc: StringName, slot: int) -> Dictionary:
	var def: NPCDefinition = CivData.npcs.get(npc)
	var st := player.inventory.get_slot(slot)
	if def == null or st == null:
		return {"ok": false, "reason": "Nothing to give"}
	if st.item.has_durability() or st.item.category == ItemDefinition.Category.TOOL:
		return {"ok": false, "reason": "You can't give away that"}
	var why := relationships.gift_block_reason(npc, world_day())
	if why != "":
		return {"ok": false, "reason": "%s %s" % [def.display_name, why]}
	var item := st.item
	if not player.inventory.remove_from_slot(slot, 1):
		return {"ok": false, "reason": "Nothing to give"}
	var taste := def.gift_taste(item)
	var pts := relationships.record_gift(npc, world_day(), taste)
	GameEvents.note("gift")
	changed.emit()
	var line: String = {"loved": "Oh! I love this. Thank you!", "liked": "How thoughtful, thank you.",
		"neutral": "Thanks, I suppose.", "disliked": "...I'd rather you hadn't."}.get(taste, "Thanks.")
	return {"ok": true, "reason": "", "taste": taste, "points": pts, "line": line, "item": item}


# ================================================================== services
func service_price(sid: StringName) -> int:
	var s: ServiceDefinition = CivData.services.get(sid)
	if s == null:
		return 0
	if s.kind == &"room" and room_night == night_index():
		return 0
	return s.price


## Night the player would sleep through now (evenings and early mornings belong to
## the same night).
func night_index() -> int:
	return world_day() - 1 if hour() < WorldSystems.WAKE_HOUR else world_day()


func service_block_reason(sid: StringName) -> String:
	var s: ServiceDefinition = CivData.services.get(sid)
	if s == null:
		return "Unknown service"
	match s.kind:
		&"rumor":
			if rumors.next_unknown(check).is_empty():
				return "No new rumours"
		&"blueprint":
			if blueprints.has(str(s.params.get("buildable", ""))):
				return "Already known"
		&"room":
			var why := systems.can_sleep()
			if why != "" and why != "busy":
				return why
	if not wallet.can_afford(service_price(sid)):
		return "Not enough gold"
	return ""


## Buys a service. Payment and effect are one step: payment happens only after
## every check passed, and nothing is charged twice (room: once per night).
func use_service(sid: StringName) -> Dictionary:
	var s: ServiceDefinition = CivData.services.get(sid)
	var why := service_block_reason(sid)
	if why != "":
		return {"ok": false, "reason": why}
	var price := service_price(sid)
	if price > 0 and not wallet.spend(price, "service:%s" % sid):
		return {"ok": false, "reason": "Not enough gold"}
	var text := ""
	match s.kind:
		&"meal":
			var item := Registry.get_item(StringName(str(s.params.get("item", ""))))
			_consume_effect(item)
			text = "You enjoy the %s." % (item.display_name if item else "meal")
		&"rumor":
			var r := rumors.next_unknown(check)
			rumors.learn(str(r.id))
			text = str(r.text)
		&"blueprint":
			var bid := str(s.params.get("buildable", ""))
			blueprints[bid] = true
			var bd := Registry.get_buildable(StringName(bid))
			text = "You can now build: %s" % (bd.display_name if bd else bid)
		&"room":
			room_night = night_index()
			text = "Your room is ready. Sleep well."
			_sleep_in_room.call_deferred()
	GameEvents.note("service")
	GameEvents.service_used.emit(sid)
	changed.emit()
	return {"ok": true, "reason": "", "text": text, "price": price}


func _sleep_in_room() -> void:
	await systems.sleep(null)


## Meal effects without an inventory item (eaten at the table).
func _consume_effect(item: ItemDefinition) -> void:
	if item == null:
		return
	player.stats.heal(item.restores_health)
	player.stats.restore_stamina(item.restores_stamina)
	if item.restores_hunger > 0.0 and player.survival:
		player.survival.eat(item.restores_hunger)
	if item.buff and player.buffs:
		player.buffs.apply(item.buff)


func repair_cost(slot: int) -> int:
	var st := player.inventory.get_slot(slot)
	if st == null or not st.item.has_durability() or st.durability >= st.item.max_durability:
		return 0
	var s: ServiceDefinition = CivData.services.get(&"repair")
	var share := float(s.params.get("value_share", 0.6)) if s else 0.6
	var missing := 1.0 - st.durability_fraction()
	return maxi(int(ceil(float(maxi(st.item.value, 1)) * share * missing)), int(s.params.get("min_price", 2)) if s else 2)


func repair_block_reason(slot: int) -> String:
	var st := player.inventory.get_slot(slot)
	if st == null:
		return "Nothing there"
	if not st.item.has_durability():
		return "Can't be repaired"
	if st.durability >= st.item.max_durability:
		return "Already in perfect condition"
	if not wallet.can_afford(repair_cost(slot)):
		return "Not enough gold"
	return ""


func repair(slot: int) -> Dictionary:
	var why := repair_block_reason(slot)
	if why != "":
		return {"ok": false, "reason": why}
	var cost := repair_cost(slot)
	if not wallet.spend(cost, "service:repair"):
		return {"ok": false, "reason": "Not enough gold"}
	var st := player.inventory.get_slot(slot)
	st.durability = st.item.max_durability
	player.inventory.slot_changed.emit(slot)
	player.inventory.changed.emit()
	GameEvents.note("service")
	GameEvents.service_used.emit(&"repair")
	changed.emit()
	return {"ok": true, "reason": "", "gold": cost}


func blueprint_reason(def_id: StringName) -> String:
	for s: ServiceDefinition in CivData.services.values():
		if s.kind == &"blueprint" and str(s.params.get("buildable", "")) == String(def_id):
			return "" if blueprints.has(String(def_id)) else "Needs a blueprint (Tobias, Willowbrook)"
	return ""


# ================================================================== quests
func accept_quest(id: StringName) -> bool:
	if not quests.accept(id, now(), player.inventory):
		return false
	GameEvents.quest_state_changed.emit(id, quests.state(id))
	_say("Quest accepted: %s" % (CivData.quests[id] as QuestDefinition).title)
	_auto_complete()
	return true


func abandon_quest(id: StringName) -> bool:
	if not quests.abandon(id):
		return false
	GameEvents.quest_state_changed.emit(id, quests.state(id))
	return true


## Hands in a READY quest. Delivered items are taken and rewards applied once.
func turn_in_quest(id: StringName) -> Dictionary:
	if quests.state(id) == QuestDefinition.State.COMPLETED:
		return {"ok": false, "reason": "Already handed in"}
	if quests.state(id) != QuestDefinition.State.READY:
		return {"ok": false, "reason": "Not finished yet"}
	var rewards := quests.turn_in(id, player.inventory)
	if quests.state(id) != QuestDefinition.State.COMPLETED:
		return {"ok": false, "reason": "Not finished yet"}
	var q: QuestDefinition = CivData.quests[id]
	var lines := apply_rewards(rewards, "quest_%s" % id, q.turn_in if q.turn_in != &"" else q.giver)
	GameEvents.quest_state_changed.emit(id, quests.state(id))
	_hud_title("Quest complete", q.title)
	Sound.play(&"discovery")
	_on_fact("complete_quest", id, 1)
	quests.refresh(requirements_met)
	changed.emit()
	return {"ok": true, "reason": "", "lines": lines}


## Applies a reward dictionary exactly as given. Item rewards that do not fit are
## held as pending (collect from any villager later) - never lost, never doubled.
func apply_rewards(r: Dictionary, key: String, npc: StringName = &"") -> PackedStringArray:
	var lines := PackedStringArray()
	if r.has("gold"):
		lines.append("+%d gold" % wallet.add(int(r.gold), "reward:%s" % key))
	if r.has("xp"):
		player.progression.add_once_xp(int(r.xp), "civ_%s" % key, "quest")
		lines.append("+%d XP" % int(r.xp))
	var held: Array = []
	for e in r.get("items", []):
		var item := Registry.get_item(StringName(str(e[0])))
		var n := int(e[1])
		if item == null or n <= 0:
			continue
		if player.inventory.add_item_atomic(item, n):
			lines.append("+%d %s" % [n, item.display_name])
		else:
			held.append([String(item.id), n])
			lines.append("%s ×%d held (bag full)" % [item.display_name, n])
	if not held.is_empty():
		quests.pending.append({"quest": key, "items": held})
	if r.has("reputation"):
		reputation.add(SETTLEMENT, int(r.reputation))
		lines.append("+%d reputation" % int(r.reputation))
	if r.get("relationship") is Dictionary:
		for k in r.relationship:
			relationships.change(StringName(k), int(r.relationship[k]))
	if r.has("guild_points"):
		guild.add_points(int(r.guild_points))
		lines.append("+%d guild points" % int(r.guild_points))
	if r.has("unlock_blueprint"):
		blueprints[str(r.unlock_blueprint)] = true
		lines.append("Blueprint learned")
	if r.has("rumor") and rumors.learn(str(r.rumor)):
		lines.append("New rumour")
	changed.emit()
	return lines


func pending_rewards_empty() -> bool:
	return quests.pending.is_empty()


## Claims held item rewards that now fit. Returns how many entries were claimed.
func claim_pending() -> int:
	var keep: Array = []
	var n := 0
	for p in quests.pending:
		var items: Array = p.get("items", [])
		var sim := player.inventory.snapshot()
		var fits := true
		for e in items:
			var it := Registry.get_item(StringName(str(e[0])))
			if it == null or not sim.add_item_atomic(it, int(e[1])):
				fits = false
		if fits:
			player.inventory.commit_from(sim)
			n += 1
		else:
			keep.append(p)
	quests.pending = keep
	changed.emit()
	return n


func _auto_complete() -> void:
	for id in quests.auto_complete(player.inventory):
		turn_in_quest(id)


func _queue_ready_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	(func() -> void:
		_refresh_queued = false
		quests.refresh_ready(player.inventory)
		changed.emit()).call_deferred()


var _markers_queued := false


func _queue_markers() -> void:
	if _markers_queued:
		return
	_markers_queued = true
	_update_markers.call_deferred()


## Quest markers over villagers ("!" offers, "?" hand-ins ready). Optional setting.
func _update_markers() -> void:
	_markers_queued = false
	for id in npcs.nodes:
		var v: Villager = npcs.nodes[id]
		var m := ""
		if show_markers and CivData.npcs.has(id):
			for qid in quests.turn_ins_for(id):
				if quests.state(qid) == QuestDefinition.State.READY:
					m = "?"
			if m == "" and not quests.offers_for(id).is_empty():
				m = "!"
		v.set_marker(m)


# ================================================================== guild
func claim_contract(cid: String) -> Dictionary:
	var r := guild.claim(cid, player.inventory)
	if r.is_empty():
		return {"ok": false, "reason": "Not finished yet"}
	var got := wallet.add(int(r.gold), "contract:%s" % cid)
	reputation.add(SETTLEMENT, 4)
	changed.emit()
	return {"ok": true, "reason": "", "gold": got, "points": int(r.points)}


## Pays the finished weekly commission once (gold, items, guild points).
func claim_weekly() -> Dictionary:
	var title := str(guild.weekly.get("title", ""))
	var r := guild.claim_weekly(now())
	if r.is_empty():
		return {"ok": false, "reason": "Not finished yet"}
	var lines := apply_rewards({"gold": r.gold, "items": r.items}, "weekly_%s_%d" % [title, int(now() / 168.0)])
	lines.append("+%d guild points" % int(r.points))
	reputation.add(SETTLEMENT, 8)
	changed.emit()
	return {"ok": true, "reason": "", "lines": lines}


# ================================================================== facts
func _connect_facts() -> void:
	GameEvents.enemy_defeated.connect(func(id: StringName, by_player: bool, pos: Vector3) -> void:
		if by_player:
			collection.record("creatures", String(id), world_day())
			_on_fact("defeat", id, 1)
			if events.is_active(&"forest_threat") and village.area_at(pos) == "village":
				_join_event(&"forest_threat"))
	GameEvents.item_gathered.connect(func(id: StringName, q: int) -> void: _on_fact("gather", id, q))
	GameEvents.item_crafted.connect(func(id: StringName, q: int) -> void: _on_fact("craft", id, q))
	GameEvents.crop_harvested.connect(func(id: StringName, q: int) -> void: _on_fact("harvest", id, q))
	GameEvents.fish_caught.connect(func(id: StringName) -> void: _on_fact("fish", id, 1))
	GameEvents.fish_caught.connect(func(id: StringName) -> void: collection.record("fish", String(id), world_day()))
	GameEvents.location_discovered.connect(func(id: StringName) -> void:
		var k := collection.place_key(String(id))
		if k != "":
			collection.record("places", k, world_day()))
	GameEvents.ore_mined.connect(func(id: StringName, q: int) -> void: _on_fact("mine", id, q))
	GameEvents.structure_built.connect(func(id: StringName) -> void: _on_fact("construct", id, 1))
	GameEvents.location_discovered.connect(func(id: StringName) -> void: _on_fact("discover", id, 1))
	GameEvents.location_entered.connect(func(id: StringName) -> void: _on_fact("reach", id, 1))
	GameEvents.npc_talked.connect(func(id: StringName) -> void: _on_fact("talk", id, 1))
	GameEvents.item_bought.connect(func(id: StringName, q: int, _m: StringName) -> void: _on_fact("purchase", id, q))


func _on_fact(kind: String, target: StringName, qty: int) -> void:
	quests.on_event(kind, target, qty, player.inventory)
	guild.on_event(kind, target, qty)
	_auto_complete()
	changed.emit()


# ================================================================== collection
func _queue_item_scan() -> void:
	if _scan_queued:
		return
	_scan_queued = true
	(func() -> void:
		_scan_queued = false
		_scan_items()).call_deferred()


## Anything held counts: items into "items", fish into "fish".
func _scan_items() -> void:
	var inv := player.inventory
	for i in inv.capacity:
		var st: ItemStack = inv.get_slot(i)
		if st == null or st.is_empty():
			continue
		var id := String(st.item.id)
		if not collection.record("items", id, world_day()):
			collection.record("fish", id, world_day())


func _on_collected(cat: String, _id: String, label: String) -> void:
	if _collect_quiet:
		return
	_say("Collection: %s  (%s %d/%d)" % [label, CollectionLog.TITLES[cat], collection.count(cat), collection.total(cat)])
	_grant_collection.call_deferred()


## Grants every milestone reached and not yet granted.
func _grant_collection() -> void:
	for d in collection.due():
		var cat: String = d[0]
		var step: int = d[1]
		var r := collection.grant(cat, step)
		if r.is_empty():
			continue
		var lines := apply_rewards(r, "collection_%s_%d" % [cat, step])
		_hud_title("%s collection %d%%" % [CollectionLog.TITLES[cat], int(CollectionLog.STEPS[step] * 100.0)], ", ".join(lines))
		Sound.play(&"level_up")


## Fills the log from an older save: once-only XP keys record kills and
## discoveries, frontier relic cells their landmark type, and the bag its items.
func backfill_collection(frontier: Frontier) -> void:
	_collect_quiet = true
	var day := world_day()
	for k in player.progression.claimed_keys():
		var key := str(k)
		if key.begins_with("first_kill_"):
			collection.record("creatures", key.trim_prefix("first_kill_"), day)
		elif key.begins_with("discover_"):
			collection.record("places", key.trim_prefix("discover_").trim_prefix("discover_"), day)
		elif key.begins_with("vault_"):
			collection.record("places", "vault", day)
		elif key.begins_with("relic_") and frontier and frontier.geo:
			var kind := frontier.landmark_kind(key.trim_prefix("relic_"))
			if kind != "":
				collection.record("places", "landmark_" + kind, day)
		else:
			var pk := collection.place_key(key)
			if pk != "":
				collection.record("places", pk, day)
	_scan_items()
	_collect_quiet = false
	_grant_collection()


# ================================================================== time
## WorldSimulation hook: restock, contracts, events, NPC logical schedules, days.
func simulate(from_h: float, to_h: float) -> void:
	merchants.simulate(from_h, to_h)
	guild.simulate(from_h, to_h)
	events.evaluate(to_h, weather_name())
	village.set_active_events(events.names())
	village.set_night(hour() >= 19.0 or hour() < 6.0)
	npcs.simulate(from_h, to_h)
	for id in quests.fail_expired(to_h):
		_say("Quest failed: %s" % (CivData.quests[id] as QuestDefinition).title, true)
	var d := world_day()
	if d != _day:
		_day = d
		GameEvents.day_started.emit(d)
	_update_threat()
	changed.emit()


func _on_event_started(id: StringName) -> void:
	var ev: SettlementEventDefinition = CivData.events[id]
	if area != "" or player.global_position.distance_to(REGION_SIGN) < 30.0:
		_hud().show_banner(ev.banner)
	else:
		_say(ev.banner)


func _on_event_ended(id: StringName) -> void:
	if id == &"forest_threat":
		_clear_threat()


func _join_event(id: StringName) -> void:
	if not events.join(id, now()):
		return
	var ev: SettlementEventDefinition = CivData.events[id]
	if ev.join_reputation > 0:
		reputation.add(SETTLEMENT, ev.join_reputation)
	if ev.join_relationship > 0:
		for nid in CivData.npcs:
			if npcs.npc_area(nid) == area and area != "":
				relationships.change(nid, ev.join_relationship)
	_say("You joined %s (+%d reputation)" % [ev.display_name, ev.join_reputation])
	changed.emit()


func _maybe_join_market() -> void:
	if events.is_active(&"market_day"):
		_join_event(&"market_day")


## Forest Threat: creatures appear on the road outside the arch while the player is
## in the village (outside the safe zone). Rook holds the gate.
func _update_threat() -> void:
	if not events.is_active(&"forest_threat"):
		return
	var key := EventService.instance_key(&"forest_threat", now())
	if _threat_key == key or area != "village":
		return
	_threat_key = key
	var fx: Dictionary = (CivData.events[&"forest_threat"] as SettlementEventDefinition).effects
	var t: Dictionary = fx.get("threat", {})
	var def := load("res://data/enemies/%s.tres" % str(t.get("enemy", "forest_slime"))) as EnemyDefinition
	if def == null:
		return
	var road: Dictionary = village.data.get("road", {})
	var sp: Array = road.get("threat_spawn", [-5, 40])
	for i in int(t.get("count", 3)):
		var at := village.at("village", float(sp[0]) - i * 1.3, float(sp[1]) + (i % 2) * 1.2 - 0.6, 0.3)
		var e: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[def.archetype].new()
		e.setup(def, at, 6.0, 1.0)
		e.name = "threat_%d" % i
		systems.world.add_child(e)
		e.global_position = at
		_threats.append(e)


func _clear_threat() -> void:
	for e in _threats:
		if is_instance_valid(e) and not e.is_dead():
			e.queue_free()
	_threats.clear()


## Safe zone: hostile creatures never cross into the village proper.
func _physics_process(delta: float) -> void:
	_safe_t -= delta
	if _safe_t > 0.0 or village == null:
		return
	_safe_t = 0.2
	if area == "":
		return
	var limit := village.origin.x + float(village.data.get("safe_x", 1.0))
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if e and village.area_at(e.global_position) == "village" and e.global_position.x > limit:
			e.global_position.x = limit
			e.velocity.x = minf(e.velocity.x, 0.0)
	_join_t -= 0.2
	if _join_t <= 0.0:
		_join_t = 1.0
		if events.is_active(&"harvest_gathering") and area == "village" \
				and player.global_position.distance_to(village.anchor("stage")) < 7.0:
			_join_event(&"harvest_gathering")


func is_safe_zone(p: Vector3) -> bool:
	var a := village.area_at(p)
	return a != "" and (a != "village" or p.x > village.origin.x + float(village.data.get("safe_x", 1.0)))


# ================================================================== locations
func _on_civ_action(node: CivInteractable) -> void:
	match node.action:
		"enter":
			enter_building(node.arg)
		"exit":
			exit_building()
		"leave_village":
			leave_village()
		"enter_village":
			enter_village()
		"noticeboard":
			board_requested.emit("notice")
		"contract_board":
			if not guild.registered:
				_say("Register with Kael to take contracts", true)
			board_requested.emit("contracts")


func _add_region_sign() -> void:
	if systems.region == null:
		return
	var at := REGION_SIGN
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1)
	var hit := systems.world.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at = hit.position
	region_sign = CivInteractable.new()
	region_sign.name = "WillowbrookRoad"
	region_sign.action = "enter_village"
	region_sign.prompt_verb = "Travel to"
	region_sign.display_name = "Willowbrook"
	region_sign.radius = 1.4
	systems.region.add_child(region_sign)
	region_sign.global_position = at
	region_sign.activated.connect(_on_civ_action)
	var post := PixelProp.new()
	post.prop_id = "signpost"
	region_sign.add_child(post)
	var lbl := Label3D.new()
	lbl.text = "Willowbrook →"
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 40
	lbl.pixel_size = 0.006
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.93, 0.75)
	lbl.position = Vector3(0, 2.0, 0)
	region_sign.add_child(lbl)


func region_return_point() -> Vector3:
	return (region_sign.global_position if region_sign else REGION_SIGN) + Vector3(-1.2, 0.3, 1.1)


func enter_village(instant := false) -> void:
	await _transition(village.arrival_point(), "village", instant)
	if not visited:
		visited = true
		var s := settlement()
		player.progression.add_once_xp(s.discovery_xp if s else 40, "discover_willowbrook", "discovery")
		GameEvents.discovered(SETTLEMENT)
		Sound.play(&"discovery")
		_hud_title("Willowbrook", "A village by the river")
	elif not instant:
		_hud_title("Willowbrook", "")
	GameEvents.entered(SETTLEMENT)


func leave_village(instant := false) -> void:
	await _transition(region_return_point(), "", instant)


func enter_building(interior: String) -> void:
	var d := village.door_for(interior)
	if d.is_empty():
		return
	await _transition(village.anchor(str(d.inside)) + Vector3(0, 0.1, -0.4), interior, false)
	var loc: Dictionary = settlement().locations.get(interior, {}) if settlement() else {}
	GameEvents.entered(StringName(interior))
	if not loc.is_empty():
		_say(str(loc.get("name", interior)))


func exit_building() -> void:
	var d := village.door_for(area)
	var p := village.anchor(str(d.get("outside", "entrance"))) if not d.is_empty() else village.arrival_point()
	await _transition(p + Vector3(0, 0.1, 0.5), "village", false)


func _transition(to: Vector3, new_area: String, instant: bool) -> void:
	if _busy or to == Vector3.INF:
		return
	_busy = true
	var hud := _hud()
	player.set_controls_enabled(false)
	if hud and not instant:
		await hud.fade(true, 0.4).finished
	set_area(new_area)       # camera bounds first, so the snap lands inside them
	systems._teleport(to)
	if hud and not instant:
		hud.fade(false, 0.5)
	player.set_controls_enabled(true)
	_busy = false


## Location bookkeeping without moving the player (also the load path).
func set_area(a: String) -> void:
	area = a
	if a == "":
		systems.camera.bounds = systems.surface_bounds
		systems.weather.set_underground(false)
	else:
		systems.camera.bounds = village.camera_bounds(a)
		systems.weather.set_underground(a != "village")  # no rain indoors
	npcs.set_player_area(a)
	if a == "":
		_clear_threat()
		_threat_key = ""
	else:
		_update_threat()
	area_changed.emit(a)
	changed.emit()


func location_name() -> String:
	if area == "":
		return ""
	var loc: Dictionary = settlement().locations.get(area, {}) if settlement() else {}
	return str(loc.get("name", "Willowbrook"))


# ================================================================== helpers
func _hud() -> HUD:
	return systems.game.get(&"hud") as HUD if systems.game else null


func _hud_title(t: String, sub: String) -> void:
	var h := _hud()
	if h:
		h.show_title(t, sub)


func _say(text: String, warning := false) -> void:
	player.notify_text(text, warning)
	message.emit(text, warning)


# ================================================================== debug
const DEBUG_EVENTS := [&"market_day", &"travelling_merchant", &"harvest_gathering", &"supply_shortage", &"forest_threat"]
var _debug_event := -1


## Debug tools (F3 panel). Returns a status line.
func debug(what: String) -> String:
	match what:
		"gold":
			return "Gold %d (+%d)" % [wallet.gold, wallet.add(100, "debug")]
		"relationship":
			for id in CivData.npcs:
				relationships.change(id, 50)
			changed.emit()
			return "All relationships +50"
		"reputation":
			reputation.add(SETTLEMENT, 100)
			return "Reputation %d (%s)" % [reputation.get_points(SETTLEMENT), reputation.tier_name(SETTLEMENT)]
		"register":
			wallet.add(int(guild.cfg.get("registration_fee", 20)), "debug")
			var why := guild.register(wallet)
			return why if why != "" else "Registered"
		"rank":
			guild.add_points(maxi(guild.points_to_next(), 1))
			return "Guild rank %s (%d)" % [guild.rank_name(), guild.points]
		"quest_ready":
			var id := quests.tracked if quests.tracked != &"" else (quests.active_ids()[0] if not quests.active_ids().is_empty() else &"")
			if id == &"":
				return "No active quest"
			var q: QuestDefinition = CivData.quests[id]
			for i in q.objectives.size():
				quests.rec(id).progress[i] = q.objective_count(i)
				var o: Dictionary = q.objectives[i]
				if str(o.type) in ["collect", "deliver"]:
					player.inventory.add_item(Registry.get_item(StringName(str(o.target))), q.objective_count(i))
			quests.refresh_ready(player.inventory)
			_auto_complete()
			changed.emit()
			return "%s: %s" % [q.title, QuestDefinition.STATE_NAMES[quests.state(id)]]
		"quest_reset":
			quests.load_dict({})
			quests.refresh(requirements_met)
			changed.emit()
			return "Quests reset"
		"restock":
			merchants.refresh_all()
			return "All merchants restocked"
		"contracts":
			guild.generate_board(now())
			return "New board: %d contracts" % guild.board().size()
		"event":
			_debug_event = (_debug_event + 1) % DEBUG_EVENTS.size()
			var ev: StringName = DEBUG_EVENTS[_debug_event]
			events.force(ev, now(), 4.0)
			systems.sim.flush()
			simulate(now(), now())
			return "Forced %s for 4 h" % ev
		"time":
			systems.sim.advance_hours(6.0)
			return "Day %d %s" % [world_day(), systems.world_time.clock_text()]
		"schedules":
			var lines := PackedStringArray()
			for id in npcs.states:
				var st: Dictionary = npcs.states[id]
				lines.append("%s: %s @%s%s" % [id, st.activity, st.anchor, " (hidden)" if st.hidden else ""])
			print("\n".join(lines))
			return "Schedules printed to the log (%d villagers)" % lines.size()
		"nav":
			var out := PackedStringArray()
			for a in village.nav:
				var g: AStar3D = village.nav[a]
				out.append("%s %d pts" % [a, g.get_point_count()])
			var p := village.find_path("village", village.anchor("entrance"), "tavern_door")
			return "%s · entrance→tavern %d waypoints · stuck fixes %d" % [", ".join(out), p.size(), int(npcs.stats.stuck_fixes)]
		"economy":
			var parts := PackedStringArray()
			for k in wallet.ledger:
				parts.append("%s %+d" % [k, int(wallet.ledger[k])])
			return "Gold %d · %s" % [wallet.gold, ", ".join(parts)]
		"validate":
			var errs := CivData.errors.size()
			var copy := Civilization.new()
			var before := JSON.stringify(to_dict())
			copy.free()
			var ok := JSON.parse_string(before) is Dictionary
			return "Content errors: %d · civ save block %s (%d bytes)" % [errs, "OK" if ok else "BROKEN", before.length()]
		"tp_village":
			enter_village(true)
			return "Willowbrook"
		"tp_tavern":
			if area == "":
				enter_village(true)  # instant: completes without yielding
			enter_building("tavern")
			return "Tavern"
		"tp_guild":
			if area == "":
				enter_village(true)  # instant: completes without yielding
			enter_building("guild")
			return "Guild"
		"tp_region":
			if area != "":
				leave_village(true)
			return "Road sign"
		"npc20", "npc40":
			var want := 20 if what == "npc20" else 40
			npcs.spawn_extras(maxi(want - npcs.nodes.size(), 0))
			return "%d villagers" % npcs.nodes.size()
		"npc12":
			npcs.clear_extras()
			return "12 villagers"
		"markers":
			show_markers = not show_markers
			changed.emit()
			return "Quest markers %s" % ("on" if show_markers else "off")
	return ""


# ================================================================== save
func to_dict() -> Dictionary:
	return {
		"gold": wallet.to_dict(),
		"relationships": relationships.to_dict(),
		"reputation": reputation.to_dict(),
		"merchants": merchants.to_dict(),
		"quests": quests.to_dict(),
		"guild": guild.to_dict(),
		"events": events.to_dict(now()),
		"rumors": rumors.to_dict(),
		"collection": collection.to_dict(),
		"npcs": npcs.to_dict(),
		"blueprints": blueprints.keys(),
		"room_night": room_night,
		"visited": visited,
		"area": area,
		"markers": show_markers,
	}


## Loads (or resets, with {}) every Phase 4 system. Values are sanitised by each
## service; the player's area is derived from their position, never trusted.
func load_dict(d: Dictionary) -> void:
	_clear_threat()
	_threat_key = ""
	end_conversation()
	wallet.load_dict(_sub(d, "gold"), int(CivData.economy.get("start_gold", 30)))
	relationships.load_dict(_sub(d, "relationships"))
	reputation.load_dict(_sub(d, "reputation"))
	merchants.load_dict(_sub(d, "merchants"), now())
	quests.load_dict(_sub(d, "quests"))
	guild.load_dict(_sub(d, "guild"))
	if guild.contracts.is_empty() or guild.next_refresh_h > now() + 48.0:
		guild.next_refresh_h = 0.0
		guild.generate_board(now())
	guild.generate_weekly(now())
	events.load_dict(_sub(d, "events"))
	rumors.load_dict(_sub(d, "rumors"))
	collection.load_dict(_sub(d, "collection"))
	blueprints.clear()
	if d.get("blueprints") is Array:
		for b in d.blueprints:
			if Registry.get_buildable(StringName(str(b))):
				blueprints[str(b)] = true
	room_night = int(d.get("room_night", -1))
	visited = bool(d.get("visited", false))
	show_markers = bool(d.get("markers", true))
	_day = world_day()
	events.evaluate(now(), weather_name())
	village.set_active_events(events.names())
	quests.refresh(requirements_met)
	quests.refresh_ready(player.inventory)
	npcs.load_dict(_sub(d, "npcs"))
	var a := village.area_at(player.global_position)
	set_area(a)
	changed.emit()


static func _sub(d: Dictionary, k: String) -> Dictionary:
	return d.get(k, {}) if d.get(k) is Dictionary else {}
