extends SceneTree
## Generates the game's content resources (items, weapons, recipes, resource node
## types, enemies and their loot tables).
## Run:  godot --headless --path . --script res://tools/build/build_data.gd
## The generated .tres files are normal editor-editable resources; this script just
## makes the content reproducible. Re-running overwrites them.

const ICONS := "res://assets/ui/icons/"
const EN := "res://assets/characters/enemies/"


func _init() -> void:
	var items := {}
	# ---------------------------------------------------------------- materials
	items.wood = _item("wood", "Wood", "Sturdy branches and split logs. The backbone of every camp.", ItemDefinition.Category.MATERIAL, 99, ["material", "fuel"])
	items.stone = _item("stone", "Stone", "A fist-sized chunk of grey river stone.", ItemDefinition.Category.MATERIAL, 99, ["material"])
	items.fiber = _item("fiber", "Plant Fiber", "Dry, tough grass stems. Twist them into cord.", ItemDefinition.Category.MATERIAL, 99, ["material"])
	items.planks = _item("planks", "Wooden Planks", "Evenly split boards for building and tools.", ItemDefinition.Category.MATERIAL, 99, ["material", "refined"])
	items.planks.rarity = ItemDefinition.Rarity.UNCOMMON
	items.rope = _item("rope", "Rope", "Braided plant fiber. Binds tool heads and bundles.", ItemDefinition.Category.MATERIAL, 50, ["material", "refined"])
	items.rope.rarity = ItemDefinition.Rarity.UNCOMMON
	items.iron_ore = _item("iron_ore", "Iron Ore", "Rust-streaked rock from a deep vein. Enough of it makes a real blade.", ItemDefinition.Category.MATERIAL, 50, ["material", "ore"])
	items.iron_ore.rarity = ItemDefinition.Rarity.UNCOMMON
	items.slime_gel = _item("slime_gel", "Slime Gel", "Cool, sticky and faintly minty. Binds herbs into potions.", ItemDefinition.Category.MATERIAL, 50, ["material", "monster"])
	items.boar_hide = _item("boar_hide", "Boar Hide", "Thick bristly hide. Tough enough for armour.", ItemDefinition.Category.MATERIAL, 30, ["material", "monster"])
	items.spirit_essence = _item("spirit_essence", "Spirit Essence", "A cold violet wisp that hums in your hand.", ItemDefinition.Category.MATERIAL, 30, ["material", "monster"])
	items.spirit_essence.rarity = ItemDefinition.Rarity.UNCOMMON
	items.corrupted_heartwood = _item("corrupted_heartwood", "Corrupted Heartwood", "The glowing core of a corrupted spirit. Rare and strangely warm.", ItemDefinition.Category.MATERIAL, 10, ["material", "monster", "rare"])
	items.corrupted_heartwood.rarity = ItemDefinition.Rarity.RARE
	# ---------------------------------------------------------------- consumables
	items.herb = _item("herb", "Wild Herb", "A fragrant healing herb. Restores a little health and stamina.", ItemDefinition.Category.CONSUMABLE, 30, ["herb", "consumable"])
	items.herb.restores_health = 15.0
	items.herb.restores_stamina = 40.0
	items.berries = _item("berries", "Forest Berries", "Tart red berries. Restores health.", ItemDefinition.Category.CONSUMABLE, 30, ["food", "consumable"])
	items.berries.restores_health = 25.0
	items.raw_meat = _item("raw_meat", "Raw Meat", "Gamey and tough. Better than nothing in a pinch.", ItemDefinition.Category.CONSUMABLE, 20, ["food", "consumable", "monster"])
	items.raw_meat.restores_health = 12.0
	items.raw_meat.restores_stamina = 20.0
	items.healing_potion = _item("healing_potion", "Healing Potion", "Herbs bound in slime gel. Restores a lot of health.", ItemDefinition.Category.CONSUMABLE, 10, ["potion", "consumable"])
	items.healing_potion.restores_health = 60.0
	items.healing_potion.rarity = ItemDefinition.Rarity.UNCOMMON
	# ---------------------------------------------------------------- placeables
	items.campfire_kit = _item("campfire_kit", "Campfire Kit", "Stones and kindling. Use it from the hotbar to build a campfire you can rest at.", ItemDefinition.Category.PLACEABLE, 5, ["placeable", "light"])
	items.campfire_kit.placeable_scene = _scene_ref("res://scenes/world/structures/campfire.tscn")
	items.storage_chest = _item("storage_chest", "Storage Chest", "A sturdy chest. Place it and store up to 12 stacks.", ItemDefinition.Category.PLACEABLE, 5, ["placeable", "storage"])
	items.storage_chest.placeable_scene = _scene_ref("res://scenes/world/structures/storage_chest.tscn")
	# ---------------------------------------------------------------- armour
	items.leather_cap = _item("leather_cap", "Hide Cap", "A snug cap of boar hide.", ItemDefinition.Category.EQUIPMENT, 1, ["armor"])
	items.leather_cap.equipment_slot = &"head"
	items.leather_cap.stat_bonuses = {"defense": 2.0}
	items.hide_vest = _item("hide_vest", "Hide Vest", "Bristly boar-hide vest laced with rope.", ItemDefinition.Category.EQUIPMENT, 1, ["armor"])
	items.hide_vest.equipment_slot = &"body"
	items.hide_vest.stat_bonuses = {"defense": 4.0, "max_health": 15.0}
	items.hide_vest.required_level = 2
	items.hide_vest.rarity = ItemDefinition.Rarity.UNCOMMON
	items.spirit_charm = _item("spirit_charm", "Spirit Charm", "Captured essence in a brass loop. Your strikes find weak spots.", ItemDefinition.Category.EQUIPMENT, 1, ["accessory"])
	items.spirit_charm.equipment_slot = &"accessory"
	items.spirit_charm.stat_bonuses = {"crit_chance": 0.08, "attack": 2.0, "max_stamina": 10.0}
	items.spirit_charm.required_level = 3
	items.spirit_charm.rarity = ItemDefinition.Rarity.RARE
	# ---------------------------------------------------------------- weapons and tools
	var sword_combo := _sword_moves()
	items.wooden_sword = _weapon("wooden_sword", "Wooden Sword", "A carved training blade. Light and quick.", WeaponDefinition.Visual.SWORD, 7.0, 1.1, 1,
		WeaponPalettes.make(WeaponPalettes.wood_head(), "2a1810", WeaponPalettes.leather_grip(), "1e120c"), sword_combo)
	items.stone_sword = _weapon("stone_sword", "Stone Sword", "Knapped stone edges set in a hardwood core.", WeaponDefinition.Visual.SWORD, 11.0, 1.0, 2,
		WeaponPalettes.make(WeaponPalettes.stone_head(), "1c1c22", WeaponPalettes.leather_grip(), "1e120c"), sword_combo)
	items.stone_sword.rarity = ItemDefinition.Rarity.UNCOMMON
	items.iron_sword = _weapon("iron_sword", "Iron Sword", "Forged from river-valley ore. Bites deep.", WeaponDefinition.Visual.SWORD, 17.0, 1.05, 4,
		WeaponPalettes.make(WeaponPalettes.iron_head(), "1a1c22", WeaponPalettes.leather_grip(), "1e120c"), sword_combo)
	items.iron_sword.rarity = ItemDefinition.Rarity.RARE
	items.iron_sword.stat_bonuses = {"crit_chance": 0.05}
	var chop := _tool_moves(&"chop")
	items.wooden_axe = _weapon("wooden_axe", "Wooden Axe", "A fire-hardened wooden wedge on a haft. Fells young trees, slowly.", WeaponDefinition.Visual.AXE, 6.0, 0.9, 1,
		WeaponPalettes.make(["6a4a2a", "a8845a", "c6a470", "dcc08a", "eed8a6"], "3a2414", WeaponPalettes.wood_haft(), "1e120c"), chop)
	items.wooden_axe.tool_type = &"axe"
	items.wooden_axe.tool_efficiency = 1.0
	items.stone_axe = _weapon("stone_axe", "Stone Axe", "A sharpened stone head lashed to a wooden haft. Chops fast and hits hard.", WeaponDefinition.Visual.AXE, 10.0, 0.9, 2,
		WeaponPalettes.make(WeaponPalettes.stone_head(), "1c1c22", WeaponPalettes.wood_haft(), "1e120c"), chop)
	items.stone_axe.tool_type = &"axe"
	items.stone_axe.tool_efficiency = 1.6
	items.stone_axe.rarity = ItemDefinition.Rarity.UNCOMMON
	items.stone_pickaxe = _weapon("stone_pickaxe", "Stone Pickaxe", "Breaks rock far faster than bare hands and can split ore veins.", WeaponDefinition.Visual.PICKAXE, 7.0, 0.9, 1,
		WeaponPalettes.make(WeaponPalettes.stone_head(), "1c1c22", WeaponPalettes.wood_haft(), "1e120c"), _tool_moves(&"mine"))
	items.stone_pickaxe.tool_type = &"pickaxe"
	items.stone_pickaxe.tool_efficiency = 1.6
	items.stone_pickaxe.rarity = ItemDefinition.Rarity.UNCOMMON
	for k in items:
		_save(items[k], "res://data/items/%s.tres" % k)
	# reload so recipes/resource nodes reference the item files instead of embedding copies
	for k in items.keys():
		items[k] = ResourceLoader.load("res://data/items/%s.tres" % k, "", ResourceLoader.CACHE_MODE_REPLACE)

	# ---------------------------------------------------------------- recipes
	var rc := [
		["rope", "Rope", [[items.fiber, 3]], items.rope, 1, 0.6, &"", 10],
		["wooden_axe", "Wooden Axe", [[items.wood, 3], [items.fiber, 2]], items.wooden_axe, 1, 1.0, &"", 20],
		["wooden_sword", "Wooden Sword", [[items.wood, 4], [items.fiber, 2]], items.wooden_sword, 1, 1.0, &"", 25],
		["campfire_kit", "Campfire", [[items.wood, 3], [items.stone, 4]], items.campfire_kit, 1, 1.0, &"", 30],
		["healing_potion", "Healing Potion", [[items.herb, 2], [items.slime_gel, 1], [items.berries, 1]], items.healing_potion, 1, 1.0, &"", 35],
		["leather_cap", "Hide Cap", [[items.boar_hide, 1], [items.fiber, 2]], items.leather_cap, 1, 1.0, &"", 38],
		["planks", "Wooden Planks", [[items.wood, 2]], items.planks, 3, 0.8, &"workbench", 40],
		["stone_pickaxe", "Stone Pickaxe", [[items.wood, 2], [items.stone, 3], [items.rope, 1]], items.stone_pickaxe, 1, 1.4, &"workbench", 50],
		["stone_axe", "Stone Axe", [[items.wood, 2], [items.stone, 3], [items.rope, 1]], items.stone_axe, 1, 1.2, &"workbench", 55],
		["stone_sword", "Stone Sword", [[items.wood, 2], [items.stone, 4], [items.rope, 1]], items.stone_sword, 1, 1.4, &"workbench", 60],
		["storage_chest", "Storage Chest", [[items.planks, 4], [items.stone, 2]], items.storage_chest, 1, 1.4, &"workbench", 65],
		["hide_vest", "Hide Vest", [[items.boar_hide, 2], [items.rope, 1]], items.hide_vest, 1, 1.4, &"workbench", 70],
		["iron_sword", "Iron Sword", [[items.iron_ore, 4], [items.planks, 2], [items.boar_hide, 1]], items.iron_sword, 1, 2.0, &"workbench", 80],
		["spirit_charm", "Spirit Charm", [[items.spirit_essence, 3], [items.rope, 1]], items.spirit_charm, 1, 1.6, &"workbench", 90],
	]
	var dir := DirAccess.open("res://data/recipes")
	for f in dir.get_files():
		if f.ends_with(".tres"):
			dir.remove(f)
	for r in rc:
		_save(_recipe(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7]), "res://data/recipes/%s.tres" % r[0])

	# ---------------------------------------------------------------- resource nodes
	var n := {}
	n.branch_pile = _node("branch_pile", "Fallen Branches", "Gather", items.wood, 1, 2, &"", 0.6, 1, 150.0, "branch_pile", "branch_pile_depleted", &"rustle", Color(0.55, 0.38, 0.22))
	n.branch_pile.gather_animation = &"pickup"
	n.log_large = _node("log_large", "Old Log", "Chop", items.wood, 2, 3, &"axe", 1.6, 2, 300.0, "log_large", "log_large_depleted", &"chop", Color(0.62, 0.45, 0.28))
	n.log_large.blocks_movement = true
	n.log_large.collision_radius = 0.75
	n.log_large.collision_height = 0.6
	_strikes(n.log_large, 3.0, &"chop")
	n.young_tree = _node("young_tree", "Young Tree", "Chop", items.wood, 3, 4, &"axe", 1.8, 1, 360.0, "young_tree", "young_tree_depleted", &"chop", Color(0.4, 0.55, 0.3))
	n.young_tree.blocks_movement = true
	n.young_tree.collision_radius = 0.28
	n.young_tree.collision_height = 2.4
	n.young_tree.wind = 0.05
	n.young_tree.occlude = true
	_strikes(n.young_tree, 4.0, &"chop")
	n.stone_node = _node("stone_node", "Stone Deposit", "Mine", items.stone, 2, 3, &"", 1.7, 2, 300.0, "stone_node", "stone_node_depleted", &"stone", Color(0.55, 0.55, 0.58))
	n.stone_node.bonus_tool = &"pickaxe"
	n.stone_node.blocks_movement = true
	n.stone_node.collision_radius = 0.6
	n.stone_node.collision_height = 0.8
	_strikes(n.stone_node, 3.2, &"mine")
	n.iron_deposit = _node("iron_deposit", "Iron Vein", "Mine", items.iron_ore, 1, 2, &"pickaxe", 2.0, 2, 480.0, "iron_deposit", "iron_deposit_depleted", &"stone", Color(0.72, 0.48, 0.3))
	n.iron_deposit.bonus_item = items.stone
	n.iron_deposit.bonus_chance = 0.6
	n.iron_deposit.blocks_movement = true
	n.iron_deposit.collision_radius = 0.6
	n.iron_deposit.collision_height = 0.8
	_strikes(n.iron_deposit, 5.0, &"mine")
	n.fiber_grass = _node("fiber_grass", "Tall Grass", "Cut", items.fiber, 2, 3, &"", 0.55, 1, 120.0, "fiber_grass", "fiber_grass_depleted", &"rustle", Color(0.72, 0.68, 0.35))
	n.fiber_grass.wind = 0.08
	n.fiber_grass.gather_animation = &"pickup"
	n.herb_plant = _node("herb_plant", "Wild Herb", "Pick", items.herb, 1, 1, &"", 0.5, 1, 200.0, "herb_plant", "herb_plant_depleted", &"rustle", Color(0.4, 0.7, 0.4))
	n.herb_plant.gather_animation = &"pickup"
	n.berry_bush = _node("berry_bush", "Berry Bush", "Forage", items.berries, 2, 3, &"", 0.7, 1, 240.0, "bush_berry", "bush_a", &"rustle", Color(0.75, 0.25, 0.3))
	n.berry_bush.blocks_movement = true
	n.berry_bush.collision_radius = 0.45
	n.berry_bush.bonus_item = items.fiber
	n.berry_bush.bonus_chance = 0.35
	n.berry_bush.gather_animation = &"pickup"
	for k in n:
		_save(n[k], "res://data/world/resource_nodes/%s.tres" % k)

	# ---------------------------------------------------------------- enemies
	DirAccess.make_dir_recursive_absolute("res://data/enemies")
	var slime := _enemy("forest_slime", "Forest Slime", EnemyDefinition.Archetype.SLIME, "slime", 28.0, 0.0, 0.0, 1.4, 2.4, 0.8, 12)
	slime.detect_radius = 6.5
	slime.attack_trigger_range = 1.9
	slime.telegraph_time = 0.55
	slime.recover_time = 0.7
	slime.attack_cooldown = 1.3
	slime.attack_def = _enemy_attack(&"slime_lunge", 7.0, 0.22, 0.8, 120.0, 4.0, 1.6, &"slime")
	slime.loot = _loot([[items.slime_gel, 1, 2, 1.0, true, ""], [items.herb, 1, 1, 0.15, false, ""]])
	_enemy_look(slime, Vector2(0.75, 0.38), 0.42, 0.6, 0.32, 0.85)
	_save(slime, "res://data/enemies/forest_slime.tres")
	var boar := _enemy("wild_boar", "Wild Boar", EnemyDefinition.Archetype.BOAR, "boar", 70.0, 0.0, 3.0, 1.6, 3.0, 2.2, 35)
	boar.detect_radius = 8.0
	boar.attack_trigger_range = 6.5
	boar.telegraph_time = 0.85
	boar.recover_time = 1.0
	boar.attack_cooldown = 2.0
	boar.super_armor_when_attacking = true
	boar.attack_def = _enemy_attack(&"boar_charge", 16.0, 0.85, 0.95, 360.0, 9.0, 0.0, &"enemy_attack")
	boar.loot = _loot([[items.raw_meat, 1, 2, 1.0, true, ""], [items.boar_hide, 1, 1, 0.6, false, ""],
		[items.boar_hide, 1, 1, 1.0, true, "first_kill"]])
	_enemy_look(boar, Vector2(1.25, 0.55), 0.55, 0.9, 0.45, 1.25)
	_save(boar, "res://data/enemies/wild_boar.tres")
	var spirit := _enemy("corrupted_spirit", "Corrupted Forest Spirit", EnemyDefinition.Archetype.SPIRIT, "spirit", 95.0, 0.0, 4.0, 1.3, 2.2, 1.4, 70)
	spirit.detect_radius = 9.0
	spirit.attack_trigger_range = 7.0
	spirit.telegraph_time = 1.15
	spirit.recover_time = 0.9
	spirit.attack_cooldown = 2.6
	spirit.wander_radius = 7.0
	spirit.attack_def = _enemy_attack(&"spirit_blast", 20.0, 0.1, 1.7, 360.0, 6.0, 0.0, &"enemy_attack")
	spirit.loot = _loot([[items.spirit_essence, 1, 2, 1.0, true, ""], [items.corrupted_heartwood, 1, 1, 0.2, false, ""],
		[items.corrupted_heartwood, 1, 1, 0.3, false, "night"], [items.corrupted_heartwood, 1, 1, 1.0, true, "first_kill"]])
	_enemy_look(spirit, Vector2(0.9, 0.42), 0.45, 1.5, 0.35, 1.85)
	_save(spirit, "res://data/enemies/corrupted_spirit.tres")
	print("build_data: done")
	quit()


# ================================================================== moves
func _sword_moves() -> Array:
	var a1 := AttackDefinition.make(&"sword_1", &"attack1", 1.0, 0.1, 0.1, 0.24, 1.4, 130.0, 3.0, 6.0)
	var a2 := AttackDefinition.make(&"sword_2", &"attack2", 1.05, 0.08, 0.1, 0.26, 1.4, 130.0, 3.5, 6.0)
	var a3 := AttackDefinition.make(&"sword_3", &"attack3", 1.5, 0.14, 0.12, 0.36, 1.55, 160.0, 6.5, 9.0)
	a3.vfx = &"slash_wide"
	a3.hitstop = 0.07
	a3.shake = 0.35
	a3.sfx = &"swing_heavy"
	a3.lunge = 0.55
	var h := AttackDefinition.make(&"sword_heavy", &"heavy", 2.3, 0.32, 0.14, 0.42, 1.7, 200.0, 8.5, 24.0)
	h.vfx = &"slash_wide"
	h.hitstop = 0.08
	h.shake = 0.5
	h.sfx = &"swing_heavy"
	h.lunge = 0.7
	for a in [a1, a2, a3, h]:
		a.impact_frame = 2
	return [[a1, a2, a3], h]


func _tool_moves(anim: StringName) -> Array:
	var a := AttackDefinition.make(StringName("%s_swing" % anim), anim, 1.0, 0.18, 0.1, 0.34, 1.35, 100.0, 4.5, 8.0)
	a.impact_frame = 3
	var h := AttackDefinition.make(StringName("%s_heavy" % anim), anim, 1.8, 0.3, 0.12, 0.4, 1.45, 120.0, 7.0, 20.0)
	h.impact_frame = 3
	h.hitstop = 0.07
	h.shake = 0.4
	h.sfx = &"swing_heavy"
	return [[a], h]


func _enemy_attack(id: StringName, dmg: float, active: float, rng: float, arc: float, kb: float, lunge: float, sfx: StringName) -> AttackDefinition:
	var a := AttackDefinition.make(id, &"attack", 0.0, 0.0, active, 0.2, rng, arc, kb, 0.0)
	a.base_damage = dmg
	a.lunge = lunge
	a.sfx = sfx
	a.impact_sfx = &"impact"
	a.vfx = &"none"
	return a


# ================================================================== factories
func _item(id: String, name: String, desc: String, cat: int, stack: int, tags: Array) -> ItemDefinition:
	var it := ItemDefinition.new()
	_fill_item(it, id, name, desc, cat, stack, tags)
	return it


func _fill_item(it: ItemDefinition, id: String, name: String, desc: String, cat: int, stack: int, tags: Array) -> void:
	it.id = StringName(id)
	it.display_name = name
	it.description = desc
	it.category = cat
	it.max_stack_size = stack
	it.tags = PackedStringArray(tags)
	it.icon = load(ICONS + id + ".png")


func _weapon(id: String, name: String, desc: String, visual: int, dmg: float, spd: float, lvl: int,
		pal: PackedColorArray, moves: Array) -> WeaponDefinition:
	var w := WeaponDefinition.new()
	_fill_item(w, id, name, desc, ItemDefinition.Category.TOOL if id.contains("axe") else ItemDefinition.Category.EQUIPMENT, 1,
		["weapon", "tool"] if id.contains("axe") else ["weapon"])
	w.weapon_visual = visual
	w.damage = dmg
	w.attack_speed = spd
	w.required_level = lvl
	w.palette = pal
	w.equipment_slot = &"main_hand"
	var combo: Array[AttackDefinition] = []
	for a in moves[0]:
		combo.append(a)
	w.light_combo = combo
	w.heavy_attack = moves[1]
	return w


func _scene_ref(path: String) -> PackedScene:
	# reference a scene by path without instantiating its scripts (autoloads are
	# not available to --script tools)
	var ref := PackedScene.new()
	ref.take_over_path(path)
	return ref


func _recipe(id: String, name: String, ings: Array, out: ItemDefinition, qty: int, dur: float, station: StringName, order: int) -> CraftingRecipe:
	var r := CraftingRecipe.new()
	r.id = StringName(id)
	r.display_name = name
	var arr: Array[RecipeIngredient] = []
	for e in ings:
		var ing := RecipeIngredient.new()
		ing.item = e[0]
		ing.quantity = e[1]
		arr.append(ing)
	r.ingredients = arr
	r.output_item = out
	r.output_quantity = qty
	r.crafting_duration = dur
	r.required_station = station
	r.sort_order = order
	return r


func _node(id: String, name: String, verb: String, item: ItemDefinition, ymin: int, ymax: int, tool: StringName,
		dur: float, harvests: int, respawn: float, full: String, dep: String, snd: StringName, col: Color) -> ResourceNodeData:
	var d := ResourceNodeData.new()
	d.id = StringName(id)
	d.display_name = name
	d.prompt_verb = verb
	d.yield_item = item
	d.yield_min = ymin
	d.yield_max = ymax
	d.required_tool = tool
	d.interaction_duration = dur
	d.max_harvests = harvests
	d.respawn_seconds = respawn
	d.full_prop = full
	d.depleted_prop = dep
	d.gather_sound = snd
	d.particle_color = col
	return d


func _strikes(d: ResourceNodeData, health: float, anim: StringName) -> void:
	d.strike_health = health
	d.gather_animation = anim
	d.xp_kind = anim


func _enemy(id: String, name: String, arch: int, sprite: String, hp: float, atk: float, def: float, mv: float,
		chase: float, mass: float, xp: int) -> EnemyDefinition:
	var e := EnemyDefinition.new()
	e.id = StringName(id)
	e.display_name = name
	e.archetype = arch
	e.sprite_manifest = EN + sprite + "_animations.json"
	e.max_health = hp
	e.attack = atk
	e.defense = def
	e.move_speed = mv
	e.chase_speed = chase
	e.mass = mass
	e.xp = xp
	return e


func _enemy_look(e: EnemyDefinition, shadow: Vector2, hr: float, hh: float, br: float, bar: float) -> void:
	e.shadow_size = shadow
	e.hurtbox_radius = hr
	e.hurtbox_height = hh
	e.body_radius = br
	e.health_bar_height = bar


func _loot(rows: Array) -> LootTable:
	var t := LootTable.new()
	var arr: Array[LootEntry] = []
	for r in rows:
		var e := LootEntry.new()
		e.item = r[0]
		e.min_quantity = r[1]
		e.max_quantity = r[2]
		e.chance = r[3]
		e.guaranteed = r[4]
		e.condition = r[5]
		arr.append(e)
	t.entries = arr
	return t


func _save(res: Resource, path: String) -> void:
	var err := ResourceSaver.save(res, path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		push_error("build_data: failed to save %s (%s)" % [path, err])
