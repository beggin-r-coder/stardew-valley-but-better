class_name FishDefinition
extends Resource
## A catchable fish. The inventory item is `item` (tagged "fish"); this resource
## holds the catch rules. Create a .tres in res://data/fish/ to add one.

enum Rarity { COMMON, UNCOMMON, RARE, LEGENDARY }

@export var id: StringName = &""
@export var item: ItemDefinition
@export var rarity: Rarity = Rarity.COMMON
@export var weight_min := 0.1
@export var weight_max := 0.5
## 0 (lazy) .. 1 (fights hard): pull strength and erratic movement while reeling.
@export_range(0.0, 1.0) var difficulty := 0.3
## Zone kinds the fish lives in (&"river", &"pond", &"lake", &"coast").
@export var habitats := PackedStringArray(["river"])
## &"any", &"day" or &"night".
@export var active_time: StringName = &"any"
## &"any" or &"rain" (only bites in rain).
@export var weather: StringName = &"any"
## Minimum rod tier.
@export_range(0, 3) var min_rod_tier := 0
## Base selection weight inside a zone.
@export var weight := 10.0
@export var value := 5
@export_multiline var description := ""
## Tags the cooking system understands ("fish", "fatty", ...).
@export var cooking_tags := PackedStringArray(["fish"])
