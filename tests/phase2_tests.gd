extends RefCounted
## Phase 2 unit tests: damage, hit arcs, attack phases, loot, progression and
## anti-farming, equipment transactions, stats modifiers, storage transfer and save
## migration. Run from tests/run_tests.gd (shares its check()).

var runner: Node


func _init(p_runner: Node) -> void:
	runner = p_runner


func check(cond: bool, msg: String) -> void:
	runner.check(cond, msg)


func item(id: String) -> ItemDefinition:
	return load("res://data/items/%s.tres" % id)


func tests() -> Array:
	var out: Array = []
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_"):
			out.append(n)
	return out


func _stats() -> CharacterStats:
	var s := CharacterStats.new()
	runner.add_child(s)
	s.recompute()
	s.health = s.max_health
	s.stamina = s.max_stamina
	return s


func _atk(mult := 1.0) -> AttackDefinition:
	var a := AttackDefinition.new()
	a.damage_multiplier = mult
	return a


# ------------------------------------------------------------------ damage
func test_damage_formula() -> void:
	var r := DamageCalculator.compute(_atk(1.0), 10.0, 2.0, 0.0, 0.0, 0.5)
	check(r.amount == 12.0 and not r.crit, "10 weapon + 2 attack, no armour = 12")
	r = DamageCalculator.compute(_atk(1.0), 10.0, 0.0, 1.0, 0.0, 0.5)
	check(r.crit and r.amount == 16.0, "crit multiplies by 1.6")
	r = DamageCalculator.compute(_atk(1.0), 10.0, 0.0, 0.0, 20.0, 0.9)
	check(r.amount == 5.0, "defense 20 halves damage (K=20)")
	r = DamageCalculator.compute(_atk(0.0), 0.0, 0.0, 0.0, 500.0, 0.9)
	check(r.amount == 1.0, "minimum damage is 1")
	r = DamageCalculator.compute(_atk(2.0), 10.0, 0.0, 0.0, 0.0, 0.9)
	check(r.amount == 20.0, "heavy multiplier applies to weapon damage")


func test_crit_roll_boundary() -> void:
	check(not DamageCalculator.compute(_atk(), 10, 0, 0.25, 0, 0.25).crit, "roll == chance is not a crit")
	check(DamageCalculator.compute(_atk(), 10, 0, 0.25, 0, 0.2499).crit, "roll below chance crits")


func test_knockback_direction() -> void:
	var v := DamageCalculator.knockback_velocity(Vector3.ZERO, Vector3(2, 5, 0), 4.0, 1.0)
	check(v.x > 0.0 and absf(v.z) < 0.001, "knockback pushes away horizontally")
	var heavy := DamageCalculator.knockback_velocity(Vector3.ZERO, Vector3(2, 0, 0), 4.0, 4.0)
	check(Vector2(heavy.x, heavy.z).length() < Vector2(v.x, v.z).length(), "heavier targets move less")


func test_hit_arc() -> void:
	var o := Vector3.ZERO
	var fwd := Vector3(0, 0, 1)
	check(Hitbox.in_arc(o, fwd, Vector3(0, 0, 1.2), 1.5, 120.0), "straight ahead in reach")
	check(not Hitbox.in_arc(o, fwd, Vector3(0, 0, -1.0), 1.5, 120.0), "behind is outside a 120 arc")
	check(not Hitbox.in_arc(o, fwd, Vector3(0, 0, 3.0), 1.5, 120.0), "too far")
	check(Hitbox.in_arc(o, fwd, Vector3(0, 0, -1.0), 1.5, 360.0), "360 arc hits behind")
	check(not Hitbox.in_arc(o, fwd, Vector3(1.2, 0, 0.1), 1.5, 90.0), "side target outside 90 arc")


func test_attack_phases_and_cancel() -> void:
	var a := AttackDefinition.new()
	a.windup = 0.1
	a.active = 0.1
	a.recovery = 0.2
	a.cancel_from = 0.5
	check(a.phase_at(0.05) == &"windup" and a.phase_at(0.15) == &"active", "windup then active")
	check(a.phase_at(0.25) == &"recovery" and a.phase_at(0.5) == &"done", "recovery then done")
	check(not a.can_cancel_at(0.15), "no cancel during active frames")
	check(not a.can_cancel_at(0.25) and a.can_cancel_at(0.31), "cancel window opens mid-recovery")


func test_input_buffer() -> void:
	var b := InputBuffer.new()
	b.push(&"attack")
	check(b.peek(&"attack") and not b.peek(&"dodge"), "buffered action visible")
	check(b.consume(&"attack") and not b.consume(&"attack"), "consumed exactly once")


func test_weapons_data() -> void:
	var ws: Array = []
	for id in ["wooden_sword", "stone_sword", "iron_sword"]:
		var w := item(id) as WeaponDefinition
		check(w != null, "%s is a WeaponDefinition" % id)
		if w:
			ws.append(w)
			check(w.light_combo.size() == 3 and w.heavy_attack != null, "%s has a 3-hit combo and heavy" % id)
			check(w.equipment_slot == &"main_hand", "%s equips to main hand" % id)
	if ws.size() == 3:
		check(ws[0].damage < ws[1].damage and ws[1].damage < ws[2].damage, "sword tiers increase damage")


# ------------------------------------------------------------------ stats
func test_stats_damage_and_death() -> void:
	var s := _stats()
	var died := [false]
	s.died.connect(func() -> void: died[0] = true)
	check(s.take_damage(30.0) == 30.0 and s.health == 70.0, "damage reduces health")
	s.invulnerable = true
	check(s.take_damage(30.0) == 0.0, "invulnerable (dodge i-frames) takes nothing")
	s.invulnerable = false
	check(s.take_damage(500.0) == 70.0 and s.is_dead() and died[0], "overkill clamps and dies once")
	check(s.take_damage(5.0) == 0.0, "dead takes no further damage")
	s.heal(50.0)
	check(s.health == 0.0, "cannot heal the dead")
	s.revive(0.5)
	check(not s.is_dead() and s.health == 50.0, "revive at 50%")


func test_stamina() -> void:
	var s := _stats()
	check(s.spend_stamina(40.0) and s.stamina == 60.0, "spend")
	check(not s.spend_stamina(80.0) and s.stamina == 60.0, "insufficient spends nothing")
	s.tick(0.5)
	check(s.stamina == 60.0, "regen waits for the delay")
	s.tick(0.5)
	s.tick(1.0)
	check(s.stamina > 60.0, "regen resumes after the delay")


func test_modifiers_apply_once() -> void:
	var s := _stats()
	s.set_modifier(&"equip_head", {"defense": 3.0})
	s.set_modifier(&"equip_head", {"defense": 3.0})
	s.recompute()
	check(s.defense == 3.0, "same source twice counts once")
	s.set_modifier(&"equip_body", {"defense": 2.0, "max_health": 20.0})
	check(s.defense == 5.0 and s.max_health == 120.0, "sources stack")
	check(s.health == 120.0, "raising max health raises current health")
	s.set_modifier(&"equip_body", {})
	check(s.defense == 3.0 and s.max_health == 100.0 and s.health == 100.0, "removing a source reverts it")


# ------------------------------------------------------------------ loot
func _entry(id: String, mn: int, mx: int, chance: float, guaranteed := false, cond := "") -> LootEntry:
	var e := LootEntry.new()
	e.item = item(id)
	e.min_quantity = mn
	e.max_quantity = mx
	e.chance = chance
	e.guaranteed = guaranteed
	e.condition = cond
	return e


func test_loot_table() -> void:
	var t := LootTable.new()
	t.entries = [_entry("slime_gel", 1, 3, 0.0, true), _entry("herb", 1, 1, 0.0),
		_entry("spirit_essence", 1, 1, 1.0, false, "night"), _entry("iron_ore", 2, 2, 1.0, false, "level>=3")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 30:
		var drops := t.roll(rng, {"night": false, "level": 1})
		check(drops.size() == 1, "only the guaranteed entry drops by day at level 1")
		var q: int = drops[0][1]
		check(q >= 1 and q <= 3, "quantity within min..max")
	var night := t.roll(rng, {"night": true, "level": 3})
	var ids := night.map(func(d: Array) -> StringName: return (d[0] as ItemDefinition).id)
	check(ids.has(&"spirit_essence") and ids.has(&"iron_ore"), "conditional entries drop when met")
	check(not ids.has(&"herb"), "chance 0 never drops")


func test_loot_chance_distribution() -> void:
	var t := LootTable.new()
	t.entries = [_entry("herb", 1, 1, 0.3)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hits := 0
	for i in 2000:
		hits += t.roll(rng).size()
	check(hits > 500 and hits < 700, "30%% chance lands near 600/2000 (got %d)" % hits)


func test_enemy_loot_data() -> void:
	for id in ["forest_slime", "wild_boar", "corrupted_spirit"]:
		var d := load("res://data/enemies/%s.tres" % id) as EnemyDefinition
		check(d != null and d.loot != null and not d.loot.entries.is_empty(), "%s has a loot table" % id)
		check(d != null and d.attack_def != null, "%s has an attack" % id)
	var slime := load("res://data/enemies/forest_slime.tres") as EnemyDefinition
	var spirit := load("res://data/enemies/corrupted_spirit.tres") as EnemyDefinition
	check(spirit.max_health > slime.max_health and spirit.xp > slime.xp, "spirit is tougher and pays more")


# ------------------------------------------------------------------ progression
func _prog() -> Array:
	var s := _stats()
	var p := Progression.new()
	p.table = ProgressionTable.new()
	p.setup(s)
	return [p, s]


func test_levels() -> void:
	var r := _prog()
	var p: Progression = r[0]
	var s: CharacterStats = r[1]
	var ups := []
	p.leveled_up.connect(func(l: int) -> void: ups.append(l))
	p.add_xp(59)
	check(p.level == 1 and p.xp == 59, "below threshold stays level 1")
	p.add_xp(1)
	check(p.level == 2 and p.xp == 0, "exact threshold levels up")
	check(s.max_health == 110.0 and s.attack == 1.0, "level 2 grants +10 HP and +1 attack")
	p.add_xp(110 + 170 + 5)
	check(p.level == 4 and p.xp == 5 and ups == [2, 3, 4], "multi-level gain carries over")
	p.add_xp(100000)
	check(p.level == 10 and p.is_max_level() and p.xp == 0, "caps at level 10")
	check(p.add_xp(50) == 0, "no XP past max level")
	p.free()


func test_xp_once() -> void:
	var r := _prog()
	var p: Progression = r[0]
	check(p.add_once_xp(40, "discover_x") == 40, "first discovery pays")
	check(p.add_once_xp(40, "discover_x") == 0, "second visit pays nothing")
	check(p.has_claimed("discover_x"), "claim remembered")
	var d := p.to_dict()
	var p2: Progression = _prog()[0]
	p2.load_dict(d)
	check(p2.add_once_xp(40, "discover_x") == 0 and p2.level == p.level and p2.xp == p.xp, "claims survive save/load")
	p.free()
	p2.free()


func test_anti_farming() -> void:
	var p: Progression = _prog()[0]
	var total := 0
	for i in 6:
		total += p.add_repeatable_xp(10, "kill_forest_slime")
	check(total == 60, "first 6 kills pay in full")
	var seventh := p.add_repeatable_xp(10, "kill_forest_slime")
	check(seventh < 10, "7th kill in a row pays less")
	for i in 10:
		p.add_repeatable_xp(10, "kill_forest_slime")
	check(p.add_repeatable_xp(10, "kill_forest_slime") == 0, "farming one spot dries up")
	check(p.add_repeatable_xp(4, "chop") == 4, "other sources unaffected")
	p._process(Progression.FARM_RECOVER_SECONDS * 20.0)
	check(p.add_repeatable_xp(10, "kill_forest_slime") == 10, "recovers over time")
	p.free()


# ------------------------------------------------------------------ equipment
func _equip() -> Array:
	var s := _stats()
	var inv := Inventory.new(4, 2)
	var e := Equipment.new()
	var lvl := [1]
	e.setup(s, inv, func() -> int: return lvl[0])
	return [e, s, inv, lvl]


func _idx(inv: Inventory, id: StringName) -> int:
	for i in inv.capacity:
		var st := inv.get_slot(i)
		if st and st.item.id == id:
			return i
	return -1


func test_equip_and_swap() -> void:
	var r := _equip()
	var e: Equipment = r[0]
	var s: CharacterStats = r[1]
	var inv: Inventory = r[2]
	inv.add_item(item("leather_cap"), 1)
	var bonus: float = float(item("leather_cap").stat_bonuses.get("defense", 0.0))
	check(bonus > 0.0, "leather cap gives defense")
	check(e.equip_from_inventory(0) == "", "equip ok")
	check(inv.count_item(&"leather_cap") == 0 and e.get_item(&"head") != null, "moved out of the bag")
	check(is_equal_approx(s.defense, bonus), "bonus applied")
	e.reapply_all()
	e.reapply_all()
	check(is_equal_approx(s.defense, bonus), "re-applying never doubles")
	inv.add_item(item("wooden_sword"), 1)
	check(e.equip_from_inventory(_idx(inv, &"wooden_sword")) == "", "equip weapon")
	check(e.weapon() != null and e.weapon().id == &"wooden_sword", "weapon in main hand")
	inv.add_item(item("stone_sword"), 1)
	check(e.equip_from_inventory(_idx(inv, &"stone_sword")).begins_with("Requires level"), "stone sword needs level 2")
	(r[3] as Array)[0] = 2
	check(e.equip_from_inventory(_idx(inv, &"stone_sword")) == "", "swap weapons")
	check(e.weapon().id == &"stone_sword" and inv.count_item(&"wooden_sword") == 1, "old weapon returned to bag")
	check(e.unequip(&"head") == "" and inv.count_item(&"leather_cap") == 1 and s.defense == 0.0, "unequip reverts")
	e.free()


func test_equip_rejections() -> void:
	var r := _equip()
	var e: Equipment = r[0]
	var inv: Inventory = r[2]
	inv.add_item(item("wood"), 1)
	check(e.equip_from_inventory(0) != "" and inv.count_item(&"wood") == 1, "materials cannot be equipped")
	var iron := item("iron_sword")
	if iron.required_level > 1:
		inv.add_item(iron, 1)
		check(e.equip_from_inventory(_idx(inv, &"iron_sword")).begins_with("Requires level"), "level requirement enforced")
		check(inv.count_item(&"iron_sword") == 1, "rejected item stays in bag")
	# full bag: unequip must fail without losing the item
	inv.clear()
	inv.add_item(item("leather_cap"), 1)
	e.equip_from_inventory(0)
	for i in inv.capacity:
		inv.add_item(item("stone"), 99)
	check(e.unequip(&"head") == "Inventory full" and e.get_item(&"head") != null, "unequip into a full bag is refused")
	e.free()


func test_equipment_persistence() -> void:
	var r := _equip()
	var e: Equipment = r[0]
	var inv: Inventory = r[2]
	(r[3] as Array)[0] = 5
	inv.add_item(item("hide_vest"), 1)
	e.equip_from_inventory(0)
	var d := e.to_dict()
	var r2 := _equip()
	var e2: Equipment = r2[0]
	var s2: CharacterStats = r2[1]
	e2.load_dict(d, func(id: StringName) -> ItemDefinition: return Registry.get_item(id))
	check(e2.get_item(&"body") != null and e2.get_item(&"body").id == &"hide_vest", "equipment restored")
	var vb: Dictionary = item("hide_vest").stat_bonuses
	check(is_equal_approx(s2.defense, float(vb.get("defense", 0.0))), "restored bonuses applied once")
	e2.load_dict({"body": "leather_cap", "off_hand": "stone", "head": "no_such_item"}, func(id: StringName) -> ItemDefinition: return Registry.get_item(id))
	check(e2.items.is_empty(), "invalid slots / ids / mismatched slots are dropped")
	e.free()
	e2.free()


# ------------------------------------------------------------------ storage
func test_storage_transfer() -> void:
	var bag := Inventory.new(2, 0)
	var chest := Inventory.new(1, 0)
	bag.add_item(item("wood"), 30)
	chest.add_item(item("wood"), 90)  # 99 max stack: 9 fit
	var moved := StoragePanel.transfer(bag, chest, 0)
	check(moved == 9 and bag.count_item(&"wood") == 21 and chest.count_item(&"wood") == 99, "partial transfer, nothing duplicated")
	check(StoragePanel.transfer(bag, chest, 0) == 0 and bag.count_item(&"wood") == 21, "full target moves nothing")
	check(StoragePanel.transfer(chest, bag, 0) > 0 and bag.count_item(&"wood") + chest.count_item(&"wood") == 120, "total conserved")


# ------------------------------------------------------------------ saves
func test_save_v1_migration() -> void:
	var v1 := {"save_version": 1, "player": {"position": [1.0, 0.0, 2.0], "facing": 2, "stats": {}},
		"inventory": {"capacity": 24, "slots": [{"i": 0, "id": "wooden_axe", "q": 1}]}}
	var m := SaveService.migrate(v1.duplicate(true))
	check(int(m.save_version) == SaveService.SAVE_VERSION, "upgraded to current version")
	check(m.player.progression is Dictionary and int(m.player.progression.level) == 1, "v1 gains level 1 progression")
	check(m.player.equipment is Dictionary and (m.player.equipment as Dictionary).is_empty(), "v1 gains empty equipment")
	check(m.inventory == v1.inventory, "v1 inventory untouched (old axe kept)")


func test_save_sanitizes() -> void:
	var d := {"save_version": 2, "player": {"position": [0, 0, 0], "progression": {"level": 99, "xp": -5, "once": "x"},
		"equipment": "bad", "checkpoint": [1, "nan", 2]}, "inventory": {}}
	var m := SaveService.migrate(d)
	check(int(m.player.progression.level) == 10 and int(m.player.progression.xp) == 0, "level/xp clamped")
	check(m.player.progression.once is Array, "bad claim list reset")
	check(m.player.equipment is Dictionary, "bad equipment reset")
	check(not m.player.has("checkpoint"), "bad checkpoint dropped")


func test_save_v2_roundtrip() -> void:
	var slot := "unit_test_v2"
	SaveService.delete_save(slot)
	var data := {"player": {"position": [3.0, 0.5, -4.0], "progression": {"level": 3, "xp": 20, "once": ["discover_a"]},
		"equipment": {"main_hand": "stone_sword"}, "checkpoint": [1.0, 0.0, 2.0]},
		"inventory": {"capacity": 24, "slots": []}, "regions": {"r": {"nodes": {"discover_a": {"d": true}}, "placed": []}}}
	check(SaveService.save(data, slot) == SaveService.Status.OK, "v2 save written")
	var res: Array = SaveService.load_save(slot)
	check(res[0] == SaveService.Status.OK, "v2 load ok")
	var l: Dictionary = res[1]
	check(int(l.save_version) == SaveService.SAVE_VERSION and int(l.player.progression.level) == 3, "progression persisted")
	check(str(l.player.equipment.main_hand) == "stone_sword", "equipment persisted")
	check((l.player.progression.once as Array).has("discover_a") and bool(l.regions.r.nodes.discover_a.d), "discovery persisted")
	SaveService.delete_save(slot)
