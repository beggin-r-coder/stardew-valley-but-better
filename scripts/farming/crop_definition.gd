class_name CropDefinition
extends Resource
## Static description of a crop. Create a .tres in res://data/crops/ to add one;
## the farm sprites come from a row of assets/environments/crops/crops.png.
## Growth is measured in game hours of *watered* time (FarmManager).

@export var id: StringName = &""
@export var display_name := ""
@export var seed_item: ItemDefinition
@export var harvest_item: ItemDefinition
## Watered game hours from planting to maturity.
@export var growth_hours := 24.0
## Visual stages before maturity (seed, germination, sprout, growing) - fixed 4 + mature.
@export var stage_thresholds := PackedFloat32Array([0.0, 0.12, 0.35, 0.65])
## Hours a watering keeps the soil moist for this crop (thirsty crops dry faster).
@export var water_hours := 24.0
## Soil the crop needs (&"tilled" for now; hook for future soil types).
@export var soil: StringName = &"tilled"
@export_range(1, 20) var yield_min := 1
@export_range(1, 20) var yield_max := 2
## Chance to also get a seed back when harvesting.
@export_range(0.0, 1.0) var seed_return_chance := 0.25
## > 0: the plant stays after harvest and regrows for this many watered hours.
@export var regrow_hours := 0.0
## Seasons the crop can be planted in (Seasons.IDS). Empty = any. Crops that
## don't list winter grow at Seasons.WINTER_GROWTH speed in winter.
@export var seasons := PackedStringArray()
## Row in the crop sprite atlas.
@export var atlas_row := 0
@export var xp := 4
## Growth multiplier with fertilizer (hook: no fertilizer item ships yet).
@export var fertilizer_bonus := 1.25
