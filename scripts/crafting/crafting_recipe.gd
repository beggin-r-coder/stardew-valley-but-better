class_name CraftingRecipe
extends Resource
## Data-driven recipe. Add new recipes by creating .tres files in res://data/recipes/.

@export var id: StringName = &""
@export var display_name: String = ""
@export var ingredients: Array[RecipeIngredient] = []
@export var output_item: ItemDefinition
@export_range(1, 999) var output_quantity: int = 1
## Seconds spent crafting (0 = instant).
@export_range(0.0, 30.0) var crafting_duration: float = 0.6
## Station required (&"" = can be crafted anywhere, e.g. &"workbench").
@export var required_station: StringName = &""
## Future progression hook: flags/ids that must be unlocked first.
@export var unlock_requirements: PackedStringArray = PackedStringArray()
@export var sort_order: int = 0
