class_name RecipeIngredient
extends Resource
## One ingredient line of a CraftingRecipe.

@export var item: ItemDefinition
@export_range(1, 999) var quantity: int = 1
