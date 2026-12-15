@icon("res://assets/ui/icons/wood.png")
class_name ItemDefinition
extends Resource
## Static, shared description of an item type. Never mutated at runtime:
## per-instance data (quantity, future durability/enchantments) lives in ItemStack.

enum Category { MATERIAL, CONSUMABLE, TOOL, PLACEABLE, EQUIPMENT, QUEST, MISC }
enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var category: Category = Category.MATERIAL
@export var rarity: Rarity = Rarity.COMMON
@export_range(1, 999) var max_stack_size: int = 99
## Equipment slot (&"main_hand", &"head", &"body", &"accessory"). Empty = not equippable.
@export var equipment_slot: StringName = &""
## Player level needed to equip (or to use as a weapon).
@export_range(1, 10) var required_level := 1
@export var tags: PackedStringArray = PackedStringArray()
## Optional scene used when the item exists in the world (drops, placement).
@export var world_visual: PackedScene

@export_group("Tool")
## Tool capability provided while the item is carried (e.g. &"axe", &"pickaxe").
@export var tool_type: StringName = &""
## Multiplier applied to gathering speed for resources that accept this tool.
@export_range(0.1, 5.0) var tool_efficiency: float = 1.0

@export_group("Equipment stats")
## Flat bonuses applied exactly once while equipped: keys from CharacterStats.STAT_KEYS
## (max_health, max_stamina, attack, defense, speed, crit_chance, gather_power).
@export var stat_bonuses: Dictionary = {}

@export_group("Use")
## Health restored when consumed from the hotbar (0 = not consumable for health).
@export var restores_health: float = 0.0
## Stamina restored when consumed from the hotbar.
@export var restores_stamina: float = 0.0
## Placeable scene spawned in front of the player when used from the hotbar.
@export var placeable_scene: PackedScene
## Hunger restored when eaten (Survival). 0 = no food value.
@export var restores_hunger: float = 0.0
## Timed effect applied when consumed (BuffSystem rules decide refresh/replace).
@export var buff: BuffDefinition

@export_group("Phase 3")
## Tool tier: 0 wooden, 1 stone, 2 copper, 3 iron. Some deposits need a minimum tier.
@export_range(0, 3) var tool_tier: int = 0
## > 0: every stack of this item carries its own durability (only for unstackable
## items: max_stack_size must be 1). 0 = never wears out.
@export_range(0, 9999) var max_durability: int = 0
## > 0: the item holds charges (watering can water). Per stack, like durability.
@export_range(0, 999) var max_charge: int = 0
## Game hours one unit burns in a fuelled ProductionStation (0 = not a fuel).
@export var fuel_hours: float = 0.0
## Crop planted when this item is used on tilled soil (seeds).
@export var seed_crop: StringName = &""
## Nominal value (future merchants); also used to rank fish.
@export var value: int = 0


func is_stackable() -> bool:
	return max_stack_size > 1


func is_consumable() -> bool:
	return restores_health > 0.0 or restores_stamina > 0.0 or restores_hunger > 0.0 or buff != null


func has_durability() -> bool:
	return max_durability > 0 and max_stack_size == 1


func is_seed() -> bool:
	return seed_crop != &""


func has_tag(tag: StringName) -> bool:
	return tags.has(String(tag))


func is_placeable() -> bool:
	return placeable_scene != null


func is_equippable() -> bool:
	return equipment_slot != &""


func is_weapon() -> bool:
	return false


func rarity_color() -> Color:
	match rarity:
		Rarity.UNCOMMON:
			return Color("8fd16a")
		Rarity.RARE:
			return Color("6aa8e8")
		Rarity.EPIC:
			return Color("c07ae8")
		Rarity.LEGENDARY:
			return Color("f0b44a")
	return Color("e8dcc8")
