class_name RecipeIngredient
extends Resource
## One ingredient line of a CraftingRecipe. With `tag` set, any item carrying that
## tag counts (e.g. "fish" for "any fish"); `item` is then only the display icon.

@export var item: ItemDefinition
@export_range(1, 999) var quantity: int = 1
@export var tag: StringName = &""
@export var tag_label := ""


func label() -> String:
	if tag != &"":
		return tag_label if tag_label != "" else "Any %s" % tag
	return item.display_name if item else "?"


func count_in(inv: Inventory) -> int:
	if tag != &"":
		return inv.count_tag(tag)
	return inv.count_item(item.id) if item else 0


func remove_from(inv: Inventory) -> bool:
	if tag != &"":
		return inv.remove_tag(tag, quantity)
	return item != null and inv.remove_item(item.id, quantity)
