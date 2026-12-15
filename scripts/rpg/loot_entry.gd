class_name LootEntry
extends Resource
## One line of a loot table.

@export var item: ItemDefinition
@export_range(0, 99) var min_quantity := 1
@export_range(0, 99) var max_quantity := 1
## Probability this entry drops (ignored when guaranteed).
@export_range(0.0, 1.0) var chance := 1.0
@export var guaranteed := false
## Optional condition: "night", "day", "level>=N", "first_kill". Empty = always.
@export var condition := ""
