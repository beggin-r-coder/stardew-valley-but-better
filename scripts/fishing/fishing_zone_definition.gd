class_name FishingZoneDefinition
extends Resource
## A fishing location type (river, pond, lake, future coast).

@export var id: StringName = &""
@export var display_name := ""
## Zone kind matched against FishDefinition.habitats.
@export var kind: StringName = &"river"
## Fish that can bite here; per-fish weight multipliers by id (missing = 1).
@export var fish: Array[FishDefinition] = []
@export var weight_multipliers: Dictionary = {}
## Seconds of waiting before a bite (random in range), scaled by conditions.
@export var bite_min := 2.5
@export var bite_max := 7.0
## Multiplier on bite speed in rain (fish feed more).
@export var rain_bite_mult := 1.3
## Rare-fish weight multiplier at night.
@export var night_rare_mult := 2.0
@export var min_rod_tier := 0
## Maximum cast distance in metres.
@export var cast_range := 5.0
