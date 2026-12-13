class_name CraftingService
extends RefCounted
## Stateless crafting rules. All mutations are transactional: the work is done on
## an inventory snapshot and committed only if every step succeeded, so a failed
## craft can never destroy ingredients or duplicate items.

enum Result { OK, MISSING_INGREDIENTS, NO_SPACE, WRONG_STATION, LOCKED, INVALID }


static func missing_ingredients(recipe: CraftingRecipe, inventory: Inventory) -> Array[RecipeIngredient]:
	var missing: Array[RecipeIngredient] = []
	for ing in recipe.ingredients:
		if ing.item == null or inventory.count_item(ing.item.id) < ing.quantity:
			missing.append(ing)
	return missing


static func check(recipe: CraftingRecipe, inventory: Inventory, station: StringName = &"",
		unlocked: PackedStringArray = PackedStringArray()) -> Result:
	if recipe == null or recipe.output_item == null or recipe.ingredients.is_empty():
		return Result.INVALID
	if recipe.required_station != &"" and recipe.required_station != station:
		return Result.WRONG_STATION
	for req in recipe.unlock_requirements:
		if not unlocked.has(req):
			return Result.LOCKED
	if not missing_ingredients(recipe, inventory).is_empty():
		return Result.MISSING_INGREDIENTS
	var sim := inventory.snapshot()
	for ing in recipe.ingredients:
		sim.remove_item(ing.item.id, ing.quantity)
	if not sim.can_add(recipe.output_item, recipe.output_quantity):
		return Result.NO_SPACE
	return Result.OK


## Performs the craft atomically. Returns Result.OK on success.
static func craft(recipe: CraftingRecipe, inventory: Inventory, station: StringName = &"",
		unlocked: PackedStringArray = PackedStringArray()) -> Result:
	var r := check(recipe, inventory, station, unlocked)
	if r != Result.OK:
		return r
	var sim := inventory.snapshot()
	for ing in recipe.ingredients:
		if not sim.remove_item(ing.item.id, ing.quantity):
			return Result.MISSING_INGREDIENTS
	if not sim.add_item_atomic(recipe.output_item, recipe.output_quantity):
		return Result.NO_SPACE
	inventory.commit_from(sim)
	return Result.OK


static func result_message(r: Result) -> String:
	match r:
		Result.OK:
			return "Crafted"
		Result.MISSING_INGREDIENTS:
			return "Missing ingredients"
		Result.NO_SPACE:
			return "Inventory full"
		Result.WRONG_STATION:
			return "Requires a workbench"
		Result.LOCKED:
			return "Recipe locked"
	return "Cannot craft"
