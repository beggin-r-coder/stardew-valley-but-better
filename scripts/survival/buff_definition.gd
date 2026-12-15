class_name BuffDefinition
extends Resource
## A timed food/drink effect. Create a .tres in res://data/buffs/ to add one.
## Stacking rules (BuffSystem):
## * same id again          -> duration refreshes (never stacks twice)
## * same group, other id   -> the stronger tier replaces the weaker; a weaker one
##                             is rejected while the stronger is active
## * at most MAX_ACTIVE groups at once (the oldest is dropped)

@export var id: StringName = &""
@export var display_name := ""
@export_multiline var description := ""
@export var icon: Texture2D
@export var color := Color(0.9, 0.8, 0.4)
## Mutually exclusive family ("well_fed", "vigor", ...).
@export var group: StringName = &""
@export_range(1, 5) var tier := 1
## Real-time seconds the effect lasts.
@export var duration := 120.0
## Flat stat bonuses (CharacterStats keys), applied once under source "buff_<group>".
@export var stat_bonuses: Dictionary = {}
## Health restored per second while active.
@export var regen_health := 0.0
## Multiplies stamina regeneration while active (1 = none).
@export var stamina_regen_mult := 1.0
## Slows hunger loss while active (1 = normal).
@export var hunger_rate_mult := 1.0
