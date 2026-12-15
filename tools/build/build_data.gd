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
	_phase3_items(items)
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
	_phase3_recipes(items)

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
	n.iron_deposit.required_tier = 1
	n.fiber_grass.bonus_item = items.wheat_seeds
	n.fiber_grass.bonus_chance = 0.2
	n.herb_plant.bonus_item = items.herb_seeds
	n.herb_plant.bonus_chance = 0.3
	n.coal_deposit = _node("coal_deposit", "Coal Seam", "Mine", items.coal, 2, 3, &"pickaxe", 1.8, 2, 600.0, "coal_deposit", "stone_node_depleted", &"stone", Color(0.2, 0.2, 0.24))
	n.coal_deposit.required_tier = 1
	n.copper_deposit = _node("copper_deposit", "Copper Vein", "Mine", items.copper_ore, 1, 3, &"pickaxe", 2.0, 2, 720.0, "copper_deposit", "stone_node_depleted", &"stone", Color(0.85, 0.5, 0.28))
	n.copper_deposit.required_tier = 1
	n.crystal_deposit = _node("crystal_deposit", "Crystal Cluster", "Mine", items.crystal, 1, 2, &"pickaxe", 2.4, 1, 1200.0, "crystal_deposit", "stone_node_depleted", &"stone", Color(0.5, 0.85, 1.0))
	n.crystal_deposit.required_tier = 2
	for k in [&"coal_deposit", &"copper_deposit", &"crystal_deposit"]:
		n[k].blocks_movement = true
		n[k].collision_radius = 0.6
		n[k].collision_height = 0.8
		n[k].bonus_item = items.stone
		n[k].bonus_chance = 0.5
		_strikes(n[k], 5.0, &"mine")
	for k in n:
		_save(n[k], "res://data/world/resource_nodes/%s.tres" % k)
	_phase3_world(items)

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


# ================================================================== Phase 3
const COPPER_HEAD := ["3a1a10", "7a3a1e", "b0602e", "d88a48", "f2b878"]
var buffs := {}


func _buff(id: String, name: String, desc: String, group: String, tier: int, dur: float, col: Color,
		stats: Dictionary, regen := 0.0, st_mult := 1.0, hunger_mult := 1.0) -> BuffDefinition:
	var b := BuffDefinition.new()
	b.id = StringName(id)
	b.display_name = name
	b.description = desc
	b.group = StringName(group)
	b.tier = tier
	b.duration = dur
	b.color = col
	b.stat_bonuses = stats
	b.regen_health = regen
	b.stamina_regen_mult = st_mult
	b.hunger_rate_mult = hunger_mult
	DirAccess.make_dir_recursive_absolute("res://data/buffs")
	_save(b, "res://data/buffs/%s.tres" % id)
	return ResourceLoader.load("res://data/buffs/%s.tres" % id, "", ResourceLoader.CACHE_MODE_REPLACE)


func _tool(it: ItemDefinition, tier: int, dur: int) -> void:
	it.tool_tier = tier
	it.max_durability = dur


func _phase3_items(items: Dictionary) -> void:
	# ---- buffs (food effects)
	buffs.nourished = _buff("nourished", "Nourished", "Stamina recovers 20% faster.", "food", 1, 240.0, Color(0.95, 0.8, 0.45), {}, 0.0, 1.2)
	buffs.hearty = _buff("hearty", "Hearty", "+20 max health, stamina recovers 25% faster.", "food", 2, 360.0, Color(0.95, 0.6, 0.4), {"max_health": 20.0}, 0.0, 1.25)
	buffs.adventurer = _buff("adventurer", "Adventurer's Vigour", "+3 attack, +2 defence, +25 max health; hunger slows.", "food", 3, 600.0, Color(1.0, 0.85, 0.35),
		{"attack": 3.0, "defense": 2.0, "max_health": 25.0}, 0.0, 1.35, 0.75)
	buffs.soothing = _buff("soothing", "Soothed", "Slowly restores health.", "tonic", 1, 90.0, Color(0.6, 0.9, 0.55), {}, 0.6)
	buffs.brisk = _buff("brisk", "Brisk", "Move a little faster.", "tonic", 1, 180.0, Color(0.6, 0.85, 1.0), {"speed": 0.1})
	buffs.hunter = _buff("hunter", "Hunter's Edge", "+3 attack and a sharper eye for weak spots.", "strength", 1, 300.0, Color(0.95, 0.45, 0.4), {"attack": 3.0, "crit_chance": 0.03})
	# ---- existing items: tiers, durability, fuel
	_tool(items.wooden_axe, 0, 60)
	_tool(items.stone_axe, 1, 140)
	_tool(items.stone_pickaxe, 1, 140)
	_tool(items.wooden_sword, 0, 90)
	_tool(items.stone_sword, 1, 160)
	_tool(items.iron_sword, 3, 320)
	items.wood.fuel_hours = 0.5
	items.planks.fuel_hours = 0.4
	items.planks.tags.append("fuel")
	items.raw_meat.restores_hunger = 8.0
	items.berries.restores_hunger = 6.0
	# ---- materials
	var M := ItemDefinition.Category.MATERIAL
	items.coal = _item("coal", "Coal", "Black rock that burns long and hot. Fuel for furnaces and stoves.", M, 50, ["material", "fuel", "ore"])
	items.coal.fuel_hours = 2.0
	items.charcoal = _item("charcoal", "Charcoal", "Wood baked in a furnace. Burns cleaner and longer than logs.", M, 50, ["material", "fuel"])
	items.charcoal.fuel_hours = 2.5
	items.copper_ore = _item("copper_ore", "Copper Ore", "Green-streaked rock with a warm metallic glint.", M, 50, ["material", "ore"])
	items.crystal = _item("crystal", "Cave Crystal", "A clear crystal that rings when tapped. Rare and valuable.", M, 30, ["material", "gem"])
	items.crystal.rarity = ItemDefinition.Rarity.RARE
	items.crystal.value = 40
	items.copper_ingot = _item("copper_ingot", "Copper Ingot", "A bar of soft, bright copper.", M, 50, ["material", "refined", "metal"])
	items.copper_ingot.rarity = ItemDefinition.Rarity.UNCOMMON
	items.iron_ingot = _item("iron_ingot", "Iron Ingot", "A heavy grey bar. The start of every serious tool.", M, 50, ["material", "refined", "metal"])
	items.iron_ingot.rarity = ItemDefinition.Rarity.UNCOMMON
	# ---- tools (non-weapon)
	var TL := ItemDefinition.Category.TOOL
	items.hoe = _item("hoe", "Stone Hoe", "Breaks ground into farmland. Use it on open soil; use it on an empty plot to clear it.", TL, 1, ["tool"])
	items.hoe.tool_type = &"hoe"
	_tool(items.hoe, 1, 160)
	items.watering_can = _item("watering_can", "Watering Can", "Holds 10 waterings. Refill it at the river or the pond.", TL, 1, ["tool"])
	items.watering_can.tool_type = &"watering_can"
	items.watering_can.max_charge = 10
	items.fishing_rod = _item("fishing_rod", "Fishing Rod", "A springy rod with a bone hook. Use it facing water.", TL, 1, ["tool"])
	items.fishing_rod.tool_type = &"fishing_rod"
	_tool(items.fishing_rod, 0, 120)
	items.copper_fishing_rod = _item("copper_fishing_rod", "Copper Fishing Rod", "Copper fittings and a stronger line. Lands rare fish.", TL, 1, ["tool"])
	items.copper_fishing_rod.tool_type = &"fishing_rod"
	items.copper_fishing_rod.tool_efficiency = 1.4
	items.copper_fishing_rod.rarity = ItemDefinition.Rarity.UNCOMMON
	_tool(items.copper_fishing_rod, 2, 240)
	items.hammer = _item("hammer", "Builder's Hammer", "Use it to open the building menu (or press B).", TL, 1, ["tool"])
	items.hammer.tool_type = &"hammer"
	var chop := _tool_moves(&"chop")
	var mine := _tool_moves(&"mine")
	var copper := WeaponPalettes.make(COPPER_HEAD, "1c0e08", WeaponPalettes.wood_haft(), "1e120c")
	var iron := WeaponPalettes.make(WeaponPalettes.iron_head(), "1a1c22", WeaponPalettes.wood_haft(), "1e120c")
	items.copper_axe = _weapon("copper_axe", "Copper Axe", "A copper bit that bites deep. Fells trees quickly.", WeaponDefinition.Visual.AXE, 13.0, 0.95, 2, copper, chop)
	items.copper_axe.tool_type = &"axe"
	items.copper_axe.tool_efficiency = 2.0
	_tool(items.copper_axe, 2, 240)
	items.copper_pickaxe = _weapon("copper_pickaxe", "Copper Pickaxe", "Breaks crystal clusters that stone cannot.", WeaponDefinition.Visual.PICKAXE, 9.0, 0.95, 2, copper, mine)
	items.copper_pickaxe.tool_type = &"pickaxe"
	items.copper_pickaxe.tool_efficiency = 2.0
	_tool(items.copper_pickaxe, 2, 240)
	items.iron_axe = _weapon("iron_axe", "Iron Axe", "Heavy and keen. The best axe in the valley.", WeaponDefinition.Visual.AXE, 16.0, 0.95, 3, iron, chop)
	items.iron_axe.tool_type = &"axe"
	items.iron_axe.tool_efficiency = 2.6
	items.iron_axe.rarity = ItemDefinition.Rarity.RARE
	_tool(items.iron_axe, 3, 360)
	items.iron_pickaxe = _weapon("iron_pickaxe", "Iron Pickaxe", "Splits any vein in the mine.", WeaponDefinition.Visual.PICKAXE, 11.0, 0.95, 3, iron, mine)
	items.iron_pickaxe.tool_type = &"pickaxe"
	items.iron_pickaxe.tool_efficiency = 2.6
	items.iron_pickaxe.rarity = ItemDefinition.Rarity.RARE
	_tool(items.iron_pickaxe, 3, 360)
	items.copper_sword = _weapon("copper_sword", "Copper Sword", "A bright copper blade, keen if a little soft.", WeaponDefinition.Visual.SWORD, 14.0, 1.05, 3,
		WeaponPalettes.make(COPPER_HEAD, "1c0e08", WeaponPalettes.leather_grip(), "1e120c"), _sword_moves())
	items.copper_sword.rarity = ItemDefinition.Rarity.UNCOMMON
	_tool(items.copper_sword, 2, 240)
	# ---- seeds and crops
	var C := ItemDefinition.Category.CONSUMABLE
	var crops := [
		["wheat", "Wheat", "Golden grain. Bake it into bread.", M, 0.0, 0.0],
		["carrot", "Carrot", "Sweet and crunchy. Edible raw.", C, 8.0, 3.0],
		["potato", "Potato", "Starchy and filling once cooked.", M, 0.0, 0.0],
		["tomato", "Tomato", "Juicy and bright. Edible raw.", C, 8.0, 4.0],
		["turnip", "Turnip", "A hardy root. Edible raw, better in soup.", C, 6.0, 2.0],
		["medicinal_herb", "Medicinal Herb", "A cultivated healing herb. Restores health.", C, 2.0, 20.0],
	]
	for c in crops:
		var it := _item(c[0], c[1], c[2], c[3], 50, ["crop", "food"] if c[3] == C else ["crop"])
		it.restores_hunger = c[4]
		it.restores_health = c[5]
		it.value = 4
		items[c[0]] = it
		var sid: String = "herb_seeds" if c[0] == "medicinal_herb" else "%s_seeds" % c[0]
		var sd := _item(sid, "%s Seeds" % ("Herb" if c[0] == "medicinal_herb" else c[1]),
			"Plant on tilled soil and keep watered.", M, 99, ["seed"])
		sd.seed_crop = StringName(c[0])
		items[sid] = sd
	# ---- fish
	var fish := [
		["minnow", "Minnow", "A tiny silver fish. Fine bait, decent supper."],
		["river_perch", "River Perch", "Striped and spiny. Common in moving water by day."],
		["carp", "Golden Carp", "A slow, heavy pond fish with gold scales."],
		["trout", "Speckled Trout", "Pink-flanked and quick. Loves cool river water."],
		["catfish", "Catfish", "Whiskered bottom-feeder that hunts after dark."],
		["silverfin", "Silverfin", "A shimmering rare fish said to rise only at night."],
	]
	for f in fish:
		var it2 := _item(f[0], f[1], f[2], M, 20, ["fish"])
		it2.value = 6
		items[f[0]] = it2
	items.silverfin.rarity = ItemDefinition.Rarity.RARE
	items.silverfin.value = 45
	items.catfish.rarity = ItemDefinition.Rarity.UNCOMMON
	items.trout.rarity = ItemDefinition.Rarity.UNCOMMON
	items.carp.rarity = ItemDefinition.Rarity.UNCOMMON
	# ---- cooked food
	var foods := [
		["roasted_fish", "Roasted Fish", "Charred skin, flaky inside.", 30.0, 10.0, 10.0, "nourished"],
		["cooked_meat", "Cooked Meat", "Seared over the fire. Hearty and simple.", 35.0, 15.0, 20.0, "nourished"],
		["baked_potato", "Baked Potato", "Soft and steaming.", 30.0, 8.0, 10.0, "nourished"],
		["roasted_carrots", "Roasted Carrots", "Caramelised and sweet.", 22.0, 5.0, 30.0, ""],
		["vegetable_soup", "Vegetable Soup", "Warm broth thick with garden roots.", 45.0, 20.0, 20.0, "hearty"],
		["herbal_tea", "Herbal Tea", "Fragrant and calming.", 5.0, 10.0, 25.0, "soothing"],
		["hunters_stew", "Hunter's Stew", "Meat and roots, slow-cooked. Sharpens the senses.", 60.0, 25.0, 30.0, "hunter"],
		["bread", "Bread", "A dense country loaf.", 35.0, 5.0, 15.0, "nourished"],
		["adventurers_meal", "Adventurer's Meal", "Fish, bread and greens: everything a long day needs.", 80.0, 40.0, 50.0, "adventurer"],
		["berry_tart", "Berry Tart", "Sticky, tart and sweet. Puts a spring in your step.", 25.0, 10.0, 20.0, "brisk"],
	]
	for f in foods:
		var it3 := _item(f[0], f[1], f[2], C, 20, ["food", "cooked", "consumable"])
		it3.restores_hunger = f[3]
		it3.restores_health = f[4]
		it3.restores_stamina = f[5]
		if f[6] != "":
			it3.buff = buffs[f[6]]
		it3.rarity = ItemDefinition.Rarity.UNCOMMON if f[0] in ["adventurers_meal", "hunters_stew"] else ItemDefinition.Rarity.COMMON
		items[f[0]] = it3


func _ing(items: Dictionary, e: Array) -> RecipeIngredient:
	var ing := RecipeIngredient.new()
	var key: String = e[0]
	if key.begins_with("#"):
		ing.tag = StringName(key.substr(1))
		ing.tag_label = "Any %s" % key.substr(1)
	else:
		ing.item = items[key]
	ing.quantity = e[1]
	return ing


func _recipe3(items: Dictionary, id: String, name: String, ings: Array, out: String, qty: int, station: String,
		order: int, hours := 0.0, fuel := false, alts: Array = [], xp := 0, category := "") -> void:
	var r := CraftingRecipe.new()
	r.id = StringName(id)
	r.display_name = name
	var arr: Array[RecipeIngredient] = []
	for e in ings:
		arr.append(_ing(items, e))
	r.ingredients = arr
	r.output_item = items[out]
	r.output_quantity = qty
	r.crafting_duration = 1.0
	r.required_station = StringName(station)
	r.sort_order = order
	r.processing_hours = hours
	r.requires_fuel = fuel
	r.alt_stations = PackedStringArray(alts)
	r.xp = xp
	r.category = StringName(category)
	_save(r, "res://data/recipes/%s.tres" % id)


func _phase3_recipes(items: Dictionary) -> void:
	# instant crafting
	_recipe3(items, "fishing_rod", "Fishing Rod", [["wood", 3], ["fiber", 4], ["rope", 1]], "fishing_rod", 1, "", 32)
	_recipe3(items, "hammer", "Builder's Hammer", [["wood", 2], ["stone", 2], ["fiber", 2]], "hammer", 1, "", 33)
	_recipe3(items, "hoe", "Stone Hoe", [["wood", 2], ["stone", 2], ["rope", 1]], "hoe", 1, "workbench", 56)
	_recipe3(items, "watering_can", "Watering Can", [["planks", 4], ["rope", 1]], "watering_can", 1, "workbench", 57)
	_recipe3(items, "copper_axe", "Copper Axe", [["copper_ingot", 3], ["planks", 1], ["rope", 1]], "copper_axe", 1, "anvil", 100)
	_recipe3(items, "copper_pickaxe", "Copper Pickaxe", [["copper_ingot", 3], ["planks", 1], ["rope", 1]], "copper_pickaxe", 1, "anvil", 101)
	_recipe3(items, "copper_sword", "Copper Sword", [["copper_ingot", 4], ["planks", 1], ["rope", 1]], "copper_sword", 1, "anvil", 102)
	_recipe3(items, "copper_fishing_rod", "Copper Fishing Rod", [["copper_ingot", 2], ["planks", 2], ["rope", 2]], "copper_fishing_rod", 1, "anvil", 103)
	_recipe3(items, "iron_axe", "Iron Axe", [["iron_ingot", 3], ["planks", 1], ["rope", 1]], "iron_axe", 1, "anvil", 110)
	_recipe3(items, "iron_pickaxe", "Iron Pickaxe", [["iron_ingot", 3], ["planks", 1], ["rope", 1]], "iron_pickaxe", 1, "anvil", 111)
	var o := 60
	for c in ["wheat", "carrot", "potato", "tomato", "turnip", "medicinal_herb"]:
		var sid: String = "herb_seeds" if c == "medicinal_herb" else "%s_seeds" % c
		_recipe3(items, "seeds_" + c, (items[sid] as ItemDefinition).display_name, [[c, 1]], sid, 2, "workbench", 120 + o)
		o += 1
	# processing (timed, simulated by WorldSimulation)
	_recipe3(items, "smelt_copper", "Copper Ingot", [["copper_ore", 2]], "copper_ingot", 1, "furnace", 200, 0.75, true, [], 4, "smelting")
	_recipe3(items, "smelt_iron", "Iron Ingot", [["iron_ore", 2]], "iron_ingot", 1, "furnace", 201, 1.0, true, [], 6, "smelting")
	_recipe3(items, "charcoal", "Charcoal", [["wood", 4]], "charcoal", 2, "furnace", 202, 0.5, true, [], 2, "smelting")
	_recipe3(items, "saw_planks", "Sawn Planks", [["wood", 2]], "planks", 4, "sawmill", 210, 0.25, false, [], 1, "sawing")
	var stove := ["stove"]
	_recipe3(items, "roasted_fish", "Roasted Fish", [["#fish", 1]], "roasted_fish", 1, "campfire", 300, 0.2, true, stove, 3, "cooking")
	_recipe3(items, "cooked_meat", "Cooked Meat", [["raw_meat", 1]], "cooked_meat", 1, "campfire", 301, 0.2, true, stove, 3, "cooking")
	_recipe3(items, "baked_potato", "Baked Potato", [["potato", 1]], "baked_potato", 1, "campfire", 302, 0.3, true, stove, 3, "cooking")
	_recipe3(items, "roasted_carrots", "Roasted Carrots", [["carrot", 2]], "roasted_carrots", 1, "campfire", 303, 0.25, true, stove, 3, "cooking")
	_recipe3(items, "vegetable_soup", "Vegetable Soup", [["carrot", 1], ["potato", 1], ["turnip", 1]], "vegetable_soup", 1, "cooking_pot", 310, 0.5, true, stove, 5, "cooking")
	_recipe3(items, "herbal_tea", "Herbal Tea", [["medicinal_herb", 1], ["herb", 1]], "herbal_tea", 1, "cooking_pot", 311, 0.2, true, stove, 3, "cooking")
	_recipe3(items, "hunters_stew", "Hunter's Stew", [["raw_meat", 2], ["potato", 1], ["carrot", 1]], "hunters_stew", 1, "cooking_pot", 312, 0.75, true, stove, 6, "cooking")
	_recipe3(items, "bread", "Bread", [["wheat", 3]], "bread", 1, "stove", 320, 0.5, true, [], 4, "cooking")
	_recipe3(items, "adventurers_meal", "Adventurer's Meal", [["#fish", 1], ["bread", 1], ["tomato", 1], ["carrot", 1]], "adventurers_meal", 1, "stove", 321, 0.75, true, [], 8, "cooking")
	_recipe3(items, "berry_tart", "Berry Tart", [["berries", 3], ["wheat", 2]], "berry_tart", 1, "stove", 322, 0.5, true, [], 4, "cooking")


# ---- crops, fish, fishing zones, buildables
func _phase3_world(items: Dictionary) -> void:
	for d in ["res://data/crops", "res://data/fish", "res://data/fishing_zones", "res://data/buildables"]:
		DirAccess.make_dir_recursive_absolute(d)
		var da := DirAccess.open(d)
		for f in da.get_files():
			if f.ends_with(".tres"):
				da.remove(f)
	# crops: id, hours, yield min/max, regrow, seed return, xp
	var crops := [
		["wheat", 30.0, 2, 3, 0.0, 0.5, 3], ["carrot", 26.0, 1, 2, 0.0, 0.35, 3], ["potato", 36.0, 2, 4, 0.0, 0.3, 4],
		["tomato", 40.0, 2, 3, 20.0, 0.0, 5], ["turnip", 20.0, 1, 2, 0.0, 0.4, 2], ["medicinal_herb", 28.0, 1, 2, 18.0, 0.0, 4],
	]
	for i in crops.size():
		var c: Array = crops[i]
		var cd := CropDefinition.new()
		cd.id = StringName(c[0])
		cd.display_name = (items[c[0]] as ItemDefinition).display_name
		cd.seed_item = items["herb_seeds" if c[0] == "medicinal_herb" else "%s_seeds" % c[0]]
		cd.harvest_item = items[c[0]]
		cd.growth_hours = c[1]
		cd.yield_min = c[2]
		cd.yield_max = c[3]
		cd.regrow_hours = c[4]
		cd.seed_return_chance = c[5]
		cd.xp = c[6]
		cd.atlas_row = i
		_save(cd, "res://data/crops/%s.tres" % c[0])
	# fish: id, rarity, wmin, wmax, difficulty, habitats, time, weather, rod tier, weight, value
	var FR := FishDefinition.Rarity
	var fish := [
		["minnow", FR.COMMON, 0.03, 0.12, 0.12, ["river", "pond", "underground_lake"], "any", "any", 0, 40.0, 4],
		["river_perch", FR.COMMON, 0.2, 0.7, 0.3, ["river"], "day", "any", 0, 30.0, 8],
		["carp", FR.UNCOMMON, 0.8, 3.5, 0.45, ["pond"], "any", "any", 0, 22.0, 14],
		["trout", FR.UNCOMMON, 0.4, 1.8, 0.55, ["river"], "any", "any", 0, 18.0, 16],
		["catfish", FR.UNCOMMON, 1.0, 4.5, 0.6, ["pond", "underground_lake"], "night", "any", 0, 16.0, 18],
		["silverfin", FR.RARE, 0.5, 1.4, 0.8, ["river", "underground_lake"], "night", "any", 2, 5.0, 45],
	]
	var fd := {}
	for f in fish:
		var d := FishDefinition.new()
		d.id = StringName(f[0])
		d.item = items[f[0]]
		d.rarity = f[1]
		d.weight_min = f[2]
		d.weight_max = f[3]
		d.difficulty = f[4]
		d.habitats = PackedStringArray(f[5])
		d.active_time = StringName(f[6])
		d.weather = StringName(f[7])
		d.min_rod_tier = f[8]
		d.weight = f[9]
		d.value = f[10]
		d.description = (items[f[0]] as ItemDefinition).description
		_save(d, "res://data/fish/%s.tres" % f[0])
		fd[f[0]] = ResourceLoader.load("res://data/fish/%s.tres" % f[0], "", ResourceLoader.CACHE_MODE_REPLACE)
	var zones := [
		["river", "Whisperwind River", "river", ["minnow", "river_perch", "trout", "silverfin"], 2.5, 7.0],
		["pond", "Spring Pond", "pond", ["minnow", "carp", "catfish"], 3.0, 8.0],
		["underground_lake", "Underground Lake", "lake", ["minnow", "catfish", "silverfin"], 3.5, 9.0],
	]
	for z in zones:
		var zd := FishingZoneDefinition.new()
		zd.id = StringName(z[0])
		zd.display_name = z[1]
		zd.kind = StringName(z[2])
		var arr: Array[FishDefinition] = []
		for f in z[3]:
			arr.append(fd[f])
		zd.fish = arr
		zd.bite_min = z[4]
		zd.bite_max = z[5]
		if z[0] == "underground_lake":
			zd.night_rare_mult = 1.0
			zd.weight_multipliers = {"silverfin": 1.6}
		_save(zd, "res://data/fishing_zones/%s.tres" % z[0])
	_phase3_buildables(items)


func _mats(items: Dictionary, arr: Array) -> Array[RecipeIngredient]:
	var out: Array[RecipeIngredient] = []
	for e in arr:
		out.append(_ing(items, e))
	return out


func _bld(items: Dictionary, id: String, name: String, desc: String, cat: int, place: int, mats: Array,
		fp: Vector3, parts: Array, extra := {}) -> void:
	var d := BuildableDefinition.new()
	d.id = StringName(id)
	d.display_name = name
	d.description = desc
	d.category = cat
	d.placement = place
	d.materials = _mats(items, mats)
	d.footprint = fp
	d.parts = parts
	var icon_path := "res://assets/ui/icons/b_%s.png" % id
	d.icon = load(icon_path) if ResourceLoader.exists(icon_path) else null
	for k in extra:
		if k == "from_item":
			d.from_item = items[extra[k]]
			d.icon = d.from_item.icon
		elif k == "icon":
			d.icon = load("res://assets/ui/icons/%s.png" % extra[k])
		else:
			d.set(k, extra[k])
	d.sort_order = _bld_order
	_bld_order += 1
	_save(d, "res://data/buildables/%s.tres" % id)


var _bld_order := 0


func _phase3_buildables(items: Dictionary) -> void:
	var S := BuildableDefinition.Category.STRUCTURE
	var F := BuildableDefinition.Category.FURNITURE
	var ST := BuildableDefinition.Category.STATION
	var SG := BuildableDefinition.Category.STORAGE
	var DC := BuildableDefinition.Category.DECOR
	var P := BuildableDefinition.Placement
	var B := BuildableDefinition.Behaviour
	# ---------------------------------------------------------------- structure
	_bld(items, "foundation", "Wooden Foundation", "A raised timber base. Walls and floors snap to it on a 2 m grid.", S, P.FOUNDATION,
		[["wood", 4], ["stone", 2]], Vector3(2, 0.2, 2),
		[{"box": [2.0, 1.5, 2.0], "at": [0, -1.62, 0], "mat": "timber_beam"}, {"box": [2.0, 0.12, 2.0], "at": [0, -0.12, 0], "mat": "floorboards"}],
		{"provides_floor": true, "max_health": 220, "xp": 3})
	_bld(items, "stone_foundation", "Stone Foundation", "Heavy stone base. Very durable.", S, P.FOUNDATION,
		[["stone", 8]], Vector3(2, 0.2, 2),
		[{"box": [2.0, 1.5, 2.0], "at": [0, -1.62, 0], "mat": "stone_bricks"}, {"box": [2.0, 0.12, 2.0], "at": [0, -0.12, 0], "mat": "stone_bricks"}],
		{"provides_floor": true, "max_health": 400, "required_level": 2, "xp": 3})
	_bld(items, "wooden_floor", "Wooden Floor", "An upper floor laid across wall tops.", S, P.CELL_UPPER,
		[["planks", 4]], Vector3(2, 0.2, 2),
		[{"box": [2.0, 0.16, 2.0], "at": [0, -0.16, 0], "mat": "floorboards"}],
		{"provides_floor": true, "max_health": 160})
	var post := "timber_beam"
	_bld(items, "wall", "Timber Wall", "Plaster panel in a timber frame.", S, P.EDGE,
		[["planks", 3], ["wood", 2]], Vector3(2, 2.4, 0.2),
		[{"box": [2.0, 2.4, 0.16], "at": [0, 0, 0], "mat": "plaster"},
		{"box": [0.14, 2.4, 0.22], "at": [-0.93, 0, 0], "mat": post}, {"box": [0.14, 2.4, 0.22], "at": [0.93, 0, 0], "mat": post},
		{"box": [2.0, 0.14, 0.22], "at": [0, 2.26, 0], "mat": post}, {"box": [2.0, 0.14, 0.22], "at": [0, 0, 0], "mat": post}],
		{"max_health": 180})
	_bld(items, "stone_wall", "Stone Wall", "Solid dressed stone.", S, P.EDGE,
		[["stone", 8]], Vector3(2, 2.4, 0.24),
		[{"box": [2.0, 2.4, 0.24], "at": [0, 0, 0], "mat": "stone_bricks"}],
		{"max_health": 380, "required_level": 2})
	_bld(items, "window_wall", "Window Wall", "A wall with an open window.", S, P.EDGE,
		[["planks", 3], ["wood", 2]], Vector3(2, 2.4, 0.2),
		[{"box": [2.0, 0.9, 0.16], "at": [0, 0, 0], "mat": "plaster"}, {"box": [2.0, 0.5, 0.16], "at": [0, 1.9, 0], "mat": "plaster"},
		{"box": [0.55, 1.0, 0.16], "at": [-0.725, 0.9, 0], "mat": "plaster"}, {"box": [0.55, 1.0, 0.16], "at": [0.725, 0.9, 0], "mat": "plaster"},
		{"box": [0.14, 2.4, 0.22], "at": [-0.93, 0, 0], "mat": post}, {"box": [0.14, 2.4, 0.22], "at": [0.93, 0, 0], "mat": post},
		{"box": [1.0, 0.08, 0.3], "at": [0, 0.86, 0], "mat": post}, {"box": [2.0, 0.14, 0.22], "at": [0, 2.26, 0], "mat": post},
		{"box": [0.06, 1.0, 0.06], "at": [0, 0.9, 0], "mat": post, "collide": false}],
		{"max_health": 160})
	_bld(items, "doorway", "Doorway Wall", "A wall with a door opening. Fit a door into it.", S, P.EDGE,
		[["planks", 2], ["wood", 2]], Vector3(2, 2.4, 0.2),
		[{"box": [0.55, 2.4, 0.16], "at": [-0.725, 0, 0], "mat": "plaster"}, {"box": [0.55, 2.4, 0.16], "at": [0.725, 0, 0], "mat": "plaster"},
		{"box": [0.9, 0.3, 0.16], "at": [0, 2.1, 0], "mat": "plaster"},
		{"box": [0.14, 2.4, 0.22], "at": [-0.93, 0, 0], "mat": post}, {"box": [0.14, 2.4, 0.22], "at": [0.93, 0, 0], "mat": post},
		{"box": [0.12, 2.1, 0.22], "at": [-0.46, 0, 0], "mat": post}, {"box": [0.12, 2.1, 0.22], "at": [0.46, 0, 0], "mat": post},
		{"box": [2.0, 0.14, 0.22], "at": [0, 2.26, 0], "mat": post}],
		{"is_doorway": true, "max_health": 160})
	_bld(items, "door", "Wooden Door", "Fits a doorway. Opens and closes.", S, P.DOOR,
		[["planks", 3], ["rope", 1]], Vector3(0.9, 2.1, 0.1),
		[{"box": [0.8, 2.08, 0.07], "at": [0, 0.01, 0], "mat": "planks", "door": true}],
		{"behaviour": B.DOOR, "max_health": 120})
	_bld(items, "roof", "Shingle Roof", "Rests on wall tops. Keeps the rain off.", S, P.CELL_UPPER,
		[["planks", 3], ["stone", 1]], Vector3(2, 0.6, 2),
		[{"box": [2.3, 0.2, 2.3], "at": [0, 0, 0], "mat": "roof_shingles"}, {"box": [1.7, 0.2, 1.7], "at": [0, 0.2, 0], "mat": "roof_shingles"},
		{"box": [1.0, 0.2, 1.0], "at": [0, 0.4, 0], "mat": "roof_shingles"}],
		{"max_health": 160})
	_bld(items, "thatch_roof", "Thatch Roof", "Bundled straw. Cheap and quick.", S, P.CELL_UPPER,
		[["fiber", 8], ["wood", 1]], Vector3(2, 0.6, 2),
		[{"box": [2.3, 0.22, 2.3], "at": [0, 0, 0], "mat": "thatch"}, {"box": [1.6, 0.22, 1.6], "at": [0, 0.22, 0], "mat": "thatch"},
		{"box": [0.9, 0.2, 0.9], "at": [0, 0.44, 0], "mat": "thatch"}],
		{"max_health": 100})
	_bld(items, "fence", "Fence", "A rail fence. Rotates in 45° steps.", S, P.GROUND,
		[["wood", 2]], Vector3(2, 1.0, 0.2),
		[{"box": [0.14, 1.0, 0.14], "at": [-0.93, 0, 0], "mat": post}, {"box": [0.14, 1.0, 0.14], "at": [0.93, 0, 0], "mat": post},
		{"box": [2.0, 0.08, 0.06], "at": [0, 0.35, 0], "mat": "planks"}, {"box": [2.0, 0.08, 0.06], "at": [0, 0.75, 0], "mat": "planks"}],
		{"rotation_step": 45.0, "max_health": 80})
	_bld(items, "fence_gate", "Fence Gate", "A swinging gate for fences.", S, P.GROUND,
		[["wood", 3], ["rope", 1]], Vector3(2, 1.0, 0.2),
		[{"box": [0.14, 1.0, 0.14], "at": [-0.93, 0, 0], "mat": post}, {"box": [0.14, 1.0, 0.14], "at": [0.93, 0, 0], "mat": post},
		{"box": [1.7, 0.8, 0.06], "at": [0, 0.12, 0], "mat": "planks", "door": true}],
		{"behaviour": B.DOOR, "rotation_step": 45.0, "max_health": 80})
	var steps: Array = [{"ramp": [1.4, 2.4, 3.6], "at": [0, 0, 0]}]
	for i in 8:
		steps.append({"box": [1.4, 0.3, 0.45], "at": [0, 0.3 * i, 1.575 - 0.45 * i], "mat": "floorboards", "collide": false})
	steps.append({"box": [0.1, 2.4, 0.1], "at": [-0.72, 0, -1.75], "mat": post, "collide": false})
	steps.append({"box": [0.1, 2.4, 0.1], "at": [0.72, 0, -1.75], "mat": post, "collide": false})
	_bld(items, "stairs", "Stairs", "Climbs one storey. Rises away from you.", S, P.STAIRS,
		[["planks", 6], ["wood", 2]], Vector3(1.4, 2.4, 3.6), steps, {"max_health": 140})
	_bld(items, "platform", "Wooden Platform", "A raised deck. Furniture can stand on it.", S, P.GROUND,
		[["wood", 4], ["planks", 2]], Vector3(2, 0.5, 2),
		[{"box": [2.0, 0.12, 2.0], "at": [0, 0.38, 0], "mat": "floorboards"},
		{"box": [0.14, 0.38, 0.14], "at": [-0.9, 0, -0.9], "mat": post}, {"box": [0.14, 0.38, 0.14], "at": [0.9, 0, -0.9], "mat": post},
		{"box": [0.14, 0.38, 0.14], "at": [-0.9, 0, 0.9], "mat": post}, {"box": [0.14, 0.38, 0.14], "at": [0.9, 0, 0.9], "mat": post}],
		{"provides_floor": true, "floor_height": 0.5, "max_health": 150})
	# ---------------------------------------------------------------- furniture
	_bld(items, "bed", "Bed", "Sleep until morning. Sets your checkpoint and saves.", F, P.ANY,
		[["planks", 6], ["fiber", 8]], Vector3(1.1, 0.7, 2.1),
		[{"box": [1.1, 0.32, 2.1], "at": [0, 0, 0], "mat": "planks"}, {"box": [1.0, 0.18, 2.0], "at": [0, 0.32, 0], "mat": "linen"},
		{"box": [1.04, 0.06, 1.2], "at": [0, 0.5, 0.4], "mat": "rug"}, {"box": [0.7, 0.12, 0.35], "at": [0, 0.5, -0.72], "mat": "linen"},
		{"box": [1.1, 0.85, 0.1], "at": [0, 0, -1.0], "mat": "planks"}],
		{"behaviour": B.BED, "max_health": 120})
	_bld(items, "straw_bed", "Straw Bed", "A rough bedroll. Better than the ground.", F, P.ANY,
		[["fiber", 10], ["wood", 2]], Vector3(1.0, 0.3, 2.0),
		[{"box": [1.0, 0.22, 2.0], "at": [0, 0, 0], "mat": "thatch"}, {"box": [0.6, 0.1, 0.35], "at": [0, 0.22, -0.7], "mat": "linen"}],
		{"behaviour": B.BED, "max_health": 60})
	_bld(items, "table", "Table", "A sturdy plank table.", F, P.ANY,
		[["planks", 4]], Vector3(1.4, 0.8, 0.9),
		[{"box": [1.4, 0.08, 0.9], "at": [0, 0.72, 0], "mat": "planks"},
		{"box": [0.08, 0.72, 0.08], "at": [-0.62, 0, -0.38], "mat": post}, {"box": [0.08, 0.72, 0.08], "at": [0.62, 0, -0.38], "mat": post},
		{"box": [0.08, 0.72, 0.08], "at": [-0.62, 0, 0.38], "mat": post}, {"box": [0.08, 0.72, 0.08], "at": [0.62, 0, 0.38], "mat": post}],
		{"rotation_step": 45.0})
	_bld(items, "chair", "Chair", "Sit down for a moment.", F, P.ANY,
		[["planks", 2]], Vector3(0.5, 1.0, 0.5),
		[{"box": [0.5, 0.06, 0.5], "at": [0, 0.42, 0], "mat": "planks", "collide": false},
		{"box": [0.5, 0.55, 0.06], "at": [0, 0.48, -0.22], "mat": "planks", "collide": false},
		{"box": [0.06, 0.42, 0.06], "at": [-0.2, 0, 0.2], "mat": post, "collide": false}, {"box": [0.06, 0.42, 0.06], "at": [0.2, 0, 0.2], "mat": post, "collide": false},
		{"box": [0.06, 0.42, 0.06], "at": [-0.2, 0, -0.2], "mat": post, "collide": false}, {"box": [0.06, 0.42, 0.06], "at": [0.2, 0, -0.2], "mat": post, "collide": false}],
		{"behaviour": B.SEAT, "rotation_step": 45.0, "max_health": 60})
	_bld(items, "bench", "Bench", "A long seat for porches and campfires.", F, P.ANY,
		[["planks", 3]], Vector3(1.6, 0.5, 0.45),
		[{"box": [1.6, 0.07, 0.45], "at": [0, 0.42, 0], "mat": "planks", "collide": false},
		{"box": [0.08, 0.42, 0.4], "at": [-0.68, 0, 0], "mat": post, "collide": false}, {"box": [0.08, 0.42, 0.4], "at": [0.68, 0, 0], "mat": post, "collide": false}],
		{"behaviour": B.SEAT, "rotation_step": 45.0, "max_health": 60})
	_bld(items, "bookshelf", "Bookshelf", "Shelves of well-thumbed books.", F, P.ANY,
		[["planks", 5]], Vector3(1.0, 1.8, 0.4),
		[{"box": [1.0, 1.8, 0.4], "at": [0, 0, 0], "mat": "planks"}, {"box": [0.8, 0.28, 0.04], "at": [0, 0.35, 0.2], "mat": "rug", "collide": false},
		{"box": [0.8, 0.28, 0.04], "at": [0, 0.95, 0.2], "mat": "linen", "collide": false}, {"box": [0.8, 0.28, 0.04], "at": [0, 1.4, 0.2], "mat": "thatch", "collide": false}])
	_bld(items, "lantern", "Standing Lantern", "Lights up at dusk.", F, P.ANY,
		[["wood", 2], ["fiber", 2], ["stone", 1]], Vector3(0.3, 1.5, 0.3),
		[{"box": [0.08, 1.2, 0.08], "at": [0, 0, 0], "mat": post}, {"box": [0.26, 0.04, 0.26], "at": [0, 0, 0], "mat": post},
		{"box": [0.24, 0.28, 0.24], "at": [0, 1.2, 0], "mat": "iron_plate"}, {"light": [1.0, 0.72, 0.42, 1.6, 6.0], "at": [0, 1.35, 0.2]}],
		{"behaviour": B.LIGHT, "max_health": 60})
	_bld(items, "rug", "Woven Rug", "Warms up a room. You can walk over it.", F, P.ANY,
		[["fiber", 6]], Vector3(2.0, 0.02, 1.4),
		[{"quad": [2.0, 1.4], "at": [0, 0.02, 0], "mat": "rug"}],
		{"occupies": false, "max_health": 40})
	_bld(items, "potted_plant", "Potted Plant", "A leafy plant in a clay pot.", F, P.ANY,
		[["stone", 2], ["herb", 2]], Vector3(0.5, 0.8, 0.5),
		[{"box": [0.36, 0.3, 0.36], "at": [0, 0, 0], "mat": "red_bricks"}, {"box": [0.5, 0.45, 0.5], "at": [0, 0.3, 0], "mat": "leaves", "collide": false}],
		{"icon": "b_plant", "max_health": 30})
	# ---------------------------------------------------------------- decor
	_bld(items, "torch_post", "Torch Post", "An outdoor torch that burns through the night.", DC, P.GROUND,
		[["wood", 2], ["fiber", 1]], Vector3(0.3, 1.7, 0.3),
		[{"box": [0.12, 1.5, 0.12], "at": [0, 0, 0], "mat": post}, {"box": [0.2, 0.22, 0.2], "at": [0, 1.5, 0], "mat": "thatch"},
		{"light": [1.0, 0.6, 0.3, 1.8, 7.0], "at": [0, 1.75, 0]}],
		{"behaviour": B.LIGHT, "max_health": 50})
	_bld(items, "scarecrow", "Scarecrow", "Watches over the fields.", DC, P.GROUND,
		[["wood", 3], ["fiber", 6]], Vector3(1.0, 1.9, 0.3),
		[{"box": [0.1, 1.6, 0.1], "at": [0, 0, 0], "mat": post}, {"box": [1.0, 0.08, 0.08], "at": [0, 1.2, 0], "mat": post},
		{"box": [0.5, 0.55, 0.25], "at": [0, 0.85, 0], "mat": "linen", "collide": false}, {"box": [0.32, 0.32, 0.3], "at": [0, 1.4, 0], "mat": "thatch", "collide": false}],
		{"icon": "b_straw_bed", "max_health": 50})
	# ---------------------------------------------------------------- storage
	_bld(items, "small_chest", "Storage Chest", "12 slots. Contents are kept when it is moved.", SG, P.ANY,
		[], Vector3(0.9, 0.7, 0.6), [{"prop": "storage_chest", "at": [0, 0, 0]}, {"box": [0.85, 0.65, 0.55], "at": [0, 0, 0], "mat": "planks", "collide": true, "hidden": true}],
		{"from_item": "storage_chest", "behaviour": B.CONTAINER, "container_slots": 12, "refund_fraction": 1.0})
	_bld(items, "large_chest", "Large Chest", "24 slots of iron-bound storage.", SG, P.ANY,
		[["planks", 8], ["rope", 1], ["stone", 2]], Vector3(1.2, 0.8, 0.7),
		[{"box": [1.2, 0.6, 0.7], "at": [0, 0, 0], "mat": "planks"}, {"box": [1.2, 0.16, 0.7], "at": [0, 0.6, 0], "mat": "floorboards"},
		{"box": [0.06, 0.78, 0.74], "at": [-0.45, 0, 0], "mat": "iron_plate"}, {"box": [0.06, 0.78, 0.74], "at": [0.45, 0, 0], "mat": "iron_plate"}],
		{"behaviour": B.CONTAINER, "container_slots": 24, "max_health": 160})
	_bld(items, "resource_crate", "Material Crate", "20 slots, materials only. Deposit-all friendly.", SG, P.ANY,
		[["planks", 5]], Vector3(0.9, 0.9, 0.9),
		[{"box": [0.9, 0.9, 0.9], "at": [0, 0, 0], "mat": "floorboards"}, {"box": [0.92, 0.1, 0.92], "at": [0, 0.8, 0], "mat": post}],
		{"behaviour": B.CONTAINER, "container_slots": 20, "container_filter": &"materials", "icon": "b_crate"})
	_bld(items, "pantry", "Pantry", "16 slots for food and crops.", SG, P.ANY,
		[["planks", 6], ["fiber", 2]], Vector3(1.0, 1.6, 0.5),
		[{"box": [1.0, 1.6, 0.5], "at": [0, 0, 0], "mat": "planks"}, {"box": [0.9, 0.05, 0.05], "at": [0, 0.8, 0.26], "mat": post, "collide": false}],
		{"behaviour": B.CONTAINER, "container_slots": 16, "container_filter": &"food"})
	# ---------------------------------------------------------------- stations
	_bld(items, "workbench", "Workbench", "Crafts tools, planks and furniture parts.", ST, P.ANY,
		[["wood", 6], ["stone", 2]], Vector3(1.6, 1.0, 0.8),
		[{"box": [1.6, 0.12, 0.8], "at": [0, 0.78, 0], "mat": "planks"}, {"box": [0.12, 0.78, 0.7], "at": [-0.7, 0, 0], "mat": post},
		{"box": [0.12, 0.78, 0.7], "at": [0.7, 0, 0], "mat": post}, {"box": [1.4, 0.06, 0.6], "at": [0, 0.25, 0], "mat": "planks"},
		{"box": [0.25, 0.14, 0.18], "at": [0.5, 0.9, 0.2], "mat": "iron_plate", "collide": false}],
		{"behaviour": B.STATION, "station_id": &"workbench", "max_health": 160})
	_bld(items, "anvil", "Anvil", "Shapes copper and iron into tools.", ST, P.ANY,
		[["stone", 8], ["copper_ingot", 3]], Vector3(1.0, 0.8, 0.5),
		[{"box": [0.45, 0.4, 0.45], "at": [0, 0, 0], "mat": "timber_beam"}, {"box": [0.35, 0.2, 0.3], "at": [0, 0.4, 0], "mat": "iron_plate"},
		{"box": [0.9, 0.2, 0.36], "at": [0, 0.6, 0], "mat": "iron_plate"}],
		{"behaviour": B.STATION, "station_id": &"anvil", "max_health": 300})
	_bld(items, "furnace", "Furnace", "Smelts ore into ingots and wood into charcoal. Needs fuel.", ST, P.ANY,
		[["stone", 14], ["wood", 2]], Vector3(1.2, 2.0, 1.0),
		[{"box": [1.2, 1.1, 1.0], "at": [0, 0, 0], "mat": "stone_bricks"}, {"box": [0.45, 0.9, 0.45], "at": [0, 1.1, -0.15], "mat": "stone_bricks"},
		{"box": [0.5, 0.35, 0.04], "at": [0, 0.25, 0.5], "mat": "iron_plate", "collide": false},
		{"light": [1.0, 0.5, 0.2, 1.0, 3.0], "at": [0, 0.45, 0.7]}],
		{"behaviour": B.PRODUCTION, "station_id": &"furnace", "max_health": 300})
	_bld(items, "sawmill", "Sawmill", "Saws logs into planks over time. No fuel needed.", ST, P.ANY,
		[["wood", 8], ["stone", 4], ["rope", 2]], Vector3(1.8, 1.0, 0.8),
		[{"box": [1.8, 0.7, 0.8], "at": [0, 0, 0], "mat": "planks"}, {"box": [0.04, 0.6, 0.6], "at": [0, 0.7, 0], "mat": "iron_plate", "collide": false},
		{"box": [1.6, 0.25, 0.25], "at": [0, 0.7, 0.2], "mat": "timber_beam", "collide": false}],
		{"behaviour": B.PRODUCTION, "station_id": &"sawmill", "max_health": 180})
	_bld(items, "cooking_pot", "Cooking Pot", "Simmers soups, stews and teas. Needs fuel.", ST, P.ANY,
		[["stone", 4], ["copper_ingot", 2]], Vector3(0.9, 0.9, 0.9),
		[{"box": [0.9, 0.2, 0.9], "at": [0, 0, 0], "mat": "stone_bricks"}, {"box": [0.6, 0.5, 0.6], "at": [0, 0.2, 0], "mat": "iron_plate"},
		{"light": [1.0, 0.5, 0.2, 0.6, 2.0], "at": [0, 0.15, 0.6]}],
		{"behaviour": B.PRODUCTION, "station_id": &"cooking_pot", "max_health": 140})
	_bld(items, "stove", "Kitchen Stove", "Bakes bread and cooks every recipe. Needs fuel.", ST, P.ANY,
		[["stone", 10], ["iron_ingot", 2], ["planks", 2]], Vector3(1.2, 1.1, 0.8),
		[{"box": [1.2, 0.9, 0.8], "at": [0, 0, 0], "mat": "red_bricks"}, {"box": [1.2, 0.08, 0.8], "at": [0, 0.9, 0], "mat": "iron_plate"},
		{"box": [0.3, 0.9, 0.3], "at": [0.35, 0.98, -0.2], "mat": "red_bricks"}, {"box": [0.45, 0.3, 0.04], "at": [-0.2, 0.2, 0.4], "mat": "iron_plate", "collide": false},
		{"light": [1.0, 0.5, 0.2, 0.8, 2.5], "at": [-0.2, 0.35, 0.6]}],
		{"behaviour": B.PRODUCTION, "station_id": &"stove", "required_level": 3, "max_health": 260})
	_bld(items, "cooking_fire", "Cooking Fire", "A campfire with a spit. Rest by it, or roast fish and meat. Needs fuel.", ST, P.GROUND,
		[["wood", 4], ["stone", 5]], Vector3(1.0, 0.6, 1.0),
		[{"scene": "res://scenes/world/structures/campfire.tscn", "at": [0, 0, 0]}],
		{"behaviour": B.PRODUCTION, "station_id": &"campfire", "icon": "campfire_kit", "max_health": 120})
	_bld(items, "campfire", "Campfire", "A simple fire to rest by.", ST, P.GROUND,
		[], Vector3(1.0, 0.6, 1.0), [{"scene": "res://scenes/world/structures/campfire.tscn", "at": [0, 0, 0]}],
		{"from_item": "campfire_kit", "refund_fraction": 1.0, "max_health": 100})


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
