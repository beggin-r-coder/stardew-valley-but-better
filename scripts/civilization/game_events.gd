extends Node
## Autoload "GameEvents": one bus for gameplay facts that quests, contracts,
## relationships and rumors listen to. Each existing source emits one line here;
## listeners never poll inventories or scene trees for progress.
##
## Item ids, enemy ids and so on are StringNames. `qty` is always >= 1.

signal enemy_defeated(enemy_id: StringName, by_player: bool, pos: Vector3)
signal item_gathered(item_id: StringName, qty: int)
signal item_crafted(item_id: StringName, qty: int)
signal crop_harvested(item_id: StringName, qty: int)
signal fish_caught(item_id: StringName)
signal ore_mined(item_id: StringName, qty: int)
signal structure_built(def_id: StringName)
signal location_discovered(location_id: StringName)
signal location_entered(location_id: StringName)
signal npc_talked(npc_id: StringName)
signal item_bought(item_id: StringName, qty: int, merchant_id: StringName)
signal item_sold(item_id: StringName, qty: int, merchant_id: StringName)
signal item_delivered(item_id: StringName, qty: int, npc_id: StringName)
signal quest_state_changed(quest_id: StringName, state: int)
signal service_used(service_id: StringName)
signal slept(hours: float)
signal day_started(day: int)

## Every emission is counted here (debug overlay, tests for "fired exactly once").
var counts: Dictionary = {}


func note(kind: String) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1


func enemy(id: StringName, by_player: bool, pos: Vector3) -> void:
	note("enemy")
	enemy_defeated.emit(id, by_player, pos)


func gathered(id: StringName, qty: int) -> void:
	if qty <= 0:
		return
	note("gathered")
	item_gathered.emit(id, qty)


func crafted(id: StringName, qty: int) -> void:
	if qty <= 0:
		return
	note("crafted")
	item_crafted.emit(id, qty)


func harvested(id: StringName, qty: int) -> void:
	if qty <= 0:
		return
	note("harvested")
	crop_harvested.emit(id, qty)


func fished(id: StringName) -> void:
	note("fished")
	fish_caught.emit(id)


func mined(id: StringName, qty: int) -> void:
	if qty <= 0:
		return
	note("mined")
	ore_mined.emit(id, qty)


func built(def_id: StringName) -> void:
	note("built")
	structure_built.emit(def_id)


func discovered(id: StringName) -> void:
	note("discovered")
	location_discovered.emit(id)


func entered(id: StringName) -> void:
	note("entered")
	location_entered.emit(id)


func talked(npc_id: StringName) -> void:
	note("talked")
	npc_talked.emit(npc_id)
