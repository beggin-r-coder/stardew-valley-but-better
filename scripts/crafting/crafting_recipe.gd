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

@export_group("Production (Phase 3)")
## Other stations that can also make this recipe (e.g. a stove cooks pot recipes).
@export var alt_stations: PackedStringArray = PackedStringArray()
## > 0: a timed ProductionStation job measured in game hours (queued, keeps running
## while the player is away). 0 = instant craft in the CraftingPanel.
@export var processing_hours: float = 0.0
## Fuelled stations burn ItemDefinition.fuel_hours while this recipe runs.
@export var requires_fuel := false
## Recipe group shown as a tab in station UIs (&"smelting", &"cooking", &"refining").
@export var category: StringName = &""
## XP granted each time the job completes.
@export var xp := 0


func can_use_station(station: StringName) -> bool:
	return required_station == &"" or required_station == station or alt_stations.has(String(station))


func is_processing() -> bool:
	return processing_hours > 0.0
