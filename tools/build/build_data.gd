extends SceneTree
## Generates the Phase 1 content resources (items, recipes, resource node types).
## Run:  godot --headless --path . --script res://tools/build/build_data.gd
## The generated .tres files are normal editor-editable resources; this script just
## makes the initial content reproducible. Re-running overwrites them.

const ICONS := "res://assets/ui/icons/"


func _init() -> void:
	var items := {}
	items.wood = _item("wood", "Wood", "Sturdy branches and split logs. The backbone of every camp.", ItemDefinition.Category.MATERIAL, 99, ["material", "fuel"])
	items.stone = _item("stone", "Stone", "A fist-sized chunk of grey river stone.", ItemDefinition.Category.MATERIAL, 99, ["material"])
	items.fiber = _item("fiber", "Plant Fiber", "Dry, tough grass stems. Twist them into cord.", ItemDefinition.Category.MATERIAL, 99, ["material"])
	items.herb = _item("herb", "Wild Herb", "A fragrant healing herb. Restores a little health and stamina.", ItemDefinition.Category.CONSUMABLE, 30, ["herb", "consumable"])
	items.herb.restores_health = 15.0
	items.herb.restores_stamina = 40.0
	items.berries = _item("berries", "Forest Berries", "Tart red berries. Restores health.", ItemDefinition.Category.CONSUMABLE, 30, ["food", "consumable"])
	items.berries.restores_health = 25.0
	items.planks = _item("planks", "Wooden Planks", "Evenly split boards for building and tools.", ItemDefinition.Category.MATERIAL, 99, ["material", "refined"])
	items.planks.rarity = ItemDefinition.Rarity.UNCOMMON
	items.rope = _item("rope", "Rope", "Braided plant fiber. Binds tool heads and bundles.", ItemDefinition.Category.MATERIAL, 50, ["material", "refined"])
	items.rope.rarity = ItemDefinition.Rarity.UNCOMMON
	items.campfire_kit = _item("campfire_kit", "Campfire Kit", "Stones and kindling. Use it from the hotbar to build a campfire.", ItemDefinition.Category.PLACEABLE, 5, ["placeable", "light"])
	# reference the scene by path without instantiating its scripts (autoloads are
	# not available to --script tools)
	var fire_ref := PackedScene.new()
	fire_ref.take_over_path("res://scenes/world/structures/campfire.tscn")
	items.campfire_kit.placeable_scene = fire_ref
	items.wooden_axe = _item("wooden_axe", "Stone Axe", "A sharpened stone lashed to a wooden haft. Lets you chop logs and young trees.", ItemDefinition.Category.TOOL, 1, ["tool"])
	items.wooden_axe.tool_type = &"axe"
	items.wooden_axe.tool_efficiency = 1.0
	items.wooden_axe.equipment_slot = &"main_hand"
	items.wooden_axe.rarity = ItemDefinition.Rarity.UNCOMMON
	items.stone_pickaxe = _item("stone_pickaxe", "Stone Pickaxe", "Breaks rock far faster than bare hands.", ItemDefinition.Category.TOOL, 1, ["tool"])
	items.stone_pickaxe.tool_type = &"pickaxe"
	items.stone_pickaxe.tool_efficiency = 2.2
	items.stone_pickaxe.equipment_slot = &"main_hand"
	items.stone_pickaxe.rarity = ItemDefinition.Rarity.UNCOMMON
	for k in items:
		_save(items[k], "res://data/items/%s.tres" % k)
	# reload so recipes/resource nodes reference the item files instead of embedding copies
	for k in items.keys():
		items[k] = ResourceLoader.load("res://data/items/%s.tres" % k, "", ResourceLoader.CACHE_MODE_REPLACE)

	_save(_recipe("planks", "Wooden Planks", [[items.wood, 2]], items.planks, 3, 0.8, &"workbench", 10), "res://data/recipes/planks.tres")
	_save(_recipe("rope", "Rope", [[items.fiber, 3]], items.rope, 1, 0.6, &"", 20), "res://data/recipes/rope.tres")
	_save(_recipe("campfire_kit", "Campfire", [[items.wood, 3], [items.stone, 4]], items.campfire_kit, 1, 1.0, &"", 30), "res://data/recipes/campfire_kit.tres")
	_save(_recipe("wooden_axe", "Stone Axe", [[items.wood, 3], [items.stone, 2]], items.wooden_axe, 1, 1.2, &"workbench", 40), "res://data/recipes/wooden_axe.tres")
	_save(_recipe("stone_pickaxe", "Stone Pickaxe", [[items.wood, 2], [items.stone, 3], [items.rope, 1]], items.stone_pickaxe, 1, 1.4, &"workbench", 50), "res://data/recipes/stone_pickaxe.tres")

	var n := {}
	n.branch_pile = _node("branch_pile", "Fallen Branches", "Gather", items.wood, 1, 2, &"", 0.9, 1, 150.0, "branch_pile", "branch_pile_depleted", &"rustle", Color(0.55, 0.38, 0.22))
	n.log_large = _node("log_large", "Old Log", "Chop", items.wood, 3, 4, &"axe", 1.6, 2, 300.0, "log_large", "log_large_depleted", &"chop", Color(0.62, 0.45, 0.28))
	n.log_large.blocks_movement = true
	n.log_large.collision_radius = 0.75
	n.log_large.collision_height = 0.6
	n.young_tree = _node("young_tree", "Young Tree", "Chop", items.wood, 2, 3, &"axe", 1.8, 3, 420.0, "young_tree", "young_tree_depleted", &"chop", Color(0.4, 0.55, 0.3))
	n.young_tree.blocks_movement = true
	n.young_tree.collision_radius = 0.28
	n.young_tree.collision_height = 2.4
	n.young_tree.wind = 0.05
	n.young_tree.occlude = true
	n.stone_node = _node("stone_node", "Stone Deposit", "Mine", items.stone, 1, 2, &"", 1.7, 3, 360.0, "stone_node", "stone_node_depleted", &"stone", Color(0.55, 0.55, 0.58))
	n.stone_node.bonus_tool = &"pickaxe"
	n.stone_node.blocks_movement = true
	n.stone_node.collision_radius = 0.6
	n.stone_node.collision_height = 0.8
	n.fiber_grass = _node("fiber_grass", "Tall Grass", "Cut", items.fiber, 2, 3, &"", 0.8, 1, 120.0, "fiber_grass", "fiber_grass_depleted", &"rustle", Color(0.72, 0.68, 0.35))
	n.fiber_grass.wind = 0.08
	n.herb_plant = _node("herb_plant", "Wild Herb", "Pick", items.herb, 1, 1, &"", 0.7, 1, 200.0, "herb_plant", "herb_plant_depleted", &"rustle", Color(0.4, 0.7, 0.4))
	n.berry_bush = _node("berry_bush", "Berry Bush", "Forage", items.berries, 2, 3, &"", 1.0, 1, 240.0, "bush_berry", "bush_a", &"rustle", Color(0.75, 0.25, 0.3))
	n.berry_bush.blocks_movement = true
	n.berry_bush.collision_radius = 0.45
	n.berry_bush.bonus_item = items.fiber
	n.berry_bush.bonus_chance = 0.35
	for k in n:
		_save(n[k], "res://data/world/resource_nodes/%s.tres" % k)
	print("build_data: done")
	quit()


func _item(id: String, name: String, desc: String, cat: int, stack: int, tags: Array) -> ItemDefinition:
	var it := ItemDefinition.new()
	it.id = StringName(id)
	it.display_name = name
	it.description = desc
	it.category = cat
	it.max_stack_size = stack
	it.tags = PackedStringArray(tags)
	it.icon = load(ICONS + id + ".png")
	return it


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


func _save(res: Resource, path: String) -> void:
	var err := ResourceSaver.save(res, path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		push_error("build_data: failed to save %s (%s)" % [path, err])
