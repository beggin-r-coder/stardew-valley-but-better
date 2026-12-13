extends Node
## Autoload: content registry. Discovers every ItemDefinition and CraftingRecipe
## resource under the data folders, so adding content = adding a .tres file.

const ITEM_DIR := "res://data/items"
const RECIPE_DIR := "res://data/recipes"

var items: Dictionary = {}    # StringName -> ItemDefinition
var recipes: Array[CraftingRecipe] = []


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


func get_item(id: StringName) -> ItemDefinition:
	return items.get(id)


func item_resolver() -> Callable:
	return Callable(self, "get_item")


func recipes_for_station(station: StringName) -> Array[CraftingRecipe]:
	var out: Array[CraftingRecipe] = []
	for r in recipes:
		if r.required_station == &"" or r.required_station == station:
			out.append(r)
	return out


func _load_dir(path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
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
