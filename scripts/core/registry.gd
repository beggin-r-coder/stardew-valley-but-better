extends Node
## Autoload: content registry. Discovers every ItemDefinition and CraftingRecipe
## resource under the data folders, so adding content = adding a .tres file.

const ITEM_DIR := "res://data/items"
const RECIPE_DIR := "res://data/recipes"
const BUILDABLE_DIR := "res://data/buildables"
const CROP_DIR := "res://data/crops"
const FISH_DIR := "res://data/fish"
const ZONE_DIR := "res://data/fishing_zones"
const BUFF_DIR := "res://data/buffs"

var items: Dictionary = {}    # StringName -> ItemDefinition
var recipes: Array[CraftingRecipe] = []
var recipes_by_id: Dictionary = {}
var buildables: Dictionary = {}  # StringName -> BuildableDefinition
var crops: Dictionary = {}       # StringName -> CropDefinition
var fish: Dictionary = {}        # StringName -> FishDefinition (by fish id)
var zones: Dictionary = {}       # StringName -> FishingZoneDefinition
var buffs: Dictionary = {}       # StringName -> BuffDefinition


func _ready() -> void:
	reload()


func reload() -> void:
	items.clear()
	recipes.clear()
	for res in _load_dir(ITEM_DIR):
		if res is ItemDefinition:
			if items.has(res.id):
				push_error("Registry: duplicate item id %s" % res.id)
			items[res.id] = res
	for res in _load_dir(RECIPE_DIR):
		if res is CraftingRecipe:
			recipes.append(res)
	recipes.sort_custom(func(a: CraftingRecipe, b: CraftingRecipe) -> bool: return a.sort_order < b.sort_order)
	recipes_by_id.clear()
	for r in recipes:
		recipes_by_id[r.id] = r
	buildables.clear()
	crops.clear()
	fish.clear()
	zones.clear()
	buffs.clear()
	for res in _load_dir(BUILDABLE_DIR, true):
		if res is BuildableDefinition:
			buildables[res.id] = res
	for res in _load_dir(CROP_DIR, true):
		if res is CropDefinition:
			crops[res.id] = res
	for res in _load_dir(FISH_DIR, true):
		if res is FishDefinition:
			fish[res.id] = res
	for res in _load_dir(ZONE_DIR, true):
		if res is FishingZoneDefinition:
			zones[res.id] = res
	for res in _load_dir(BUFF_DIR, true):
		if res is BuffDefinition:
			buffs[res.id] = res


func get_recipe(id: StringName) -> CraftingRecipe:
	return recipes_by_id.get(id)


func get_buildable(id: StringName) -> BuildableDefinition:
	return buildables.get(id)


func get_crop(id: StringName) -> CropDefinition:
	return crops.get(id)


func get_buff(id: StringName) -> BuffDefinition:
	return buffs.get(id)


## Buildable placed by a placeable item (campfire kit, storage chest).
func buildable_for_item(item_id: StringName) -> BuildableDefinition:
	for b in buildables.values():
		var d: BuildableDefinition = b
		if d.from_item and d.from_item.id == item_id:
			return d
	return null


func buildables_sorted() -> Array:
	var out := buildables.values()
	out.sort_custom(func(a: BuildableDefinition, b: BuildableDefinition) -> bool: return a.sort_order < b.sort_order)
	return out


## Fish definition whose item is `item_id`.
func fish_for_item(item_id: StringName) -> FishDefinition:
	for f in fish.values():
		if (f as FishDefinition).item and (f as FishDefinition).item.id == item_id:
			return f
	return null


func get_item(id: StringName) -> ItemDefinition:
	return items.get(id)


func item_resolver() -> Callable:
	return Callable(self, "get_item")


func recipes_for_station(station: StringName) -> Array[CraftingRecipe]:
	var out: Array[CraftingRecipe] = []
	for r in recipes:
		if r.can_use_station(station) and (r.required_station != &"" or station == &"" or not r.is_processing()):
			out.append(r)
	return out


## Instant (CraftingPanel) recipes for a station.
func instant_recipes_for(station: StringName) -> Array[CraftingRecipe]:
	var out: Array[CraftingRecipe] = []
	for r in recipes:
		if not r.is_processing() and (r.required_station == &"" or r.can_use_station(station)):
			out.append(r)
	return out


## Timed (ProductionStation) recipes for a station.
func processing_recipes_for(station: StringName) -> Array[CraftingRecipe]:
	var out: Array[CraftingRecipe] = []
	for r in recipes:
		if r.is_processing() and r.can_use_station(station):
			out.append(r)
	return out


func _load_dir(path: String, optional := false) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
		if not optional:
			push_error("Registry: missing folder %s" % path)
		return out
	for f in dir.get_files():
		# exported builds list "x.tres.remap"; load by the original name
		var file := f.trim_suffix(".remap")
		if file.ends_with(".tres") or file.ends_with(".res"):
			var r := load(path.path_join(file))
			if r != null:
				out.append(r)
	return out
