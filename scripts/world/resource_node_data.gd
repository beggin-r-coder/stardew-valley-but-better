class_name ResourceNodeData
extends Resource
## Designer-facing configuration for a gatherable resource type.
## Create a new .tres in res://data/world/resource_nodes/ to add a resource kind.

@export var id: StringName = &""
@export var display_name := "Resource"
@export var prompt_verb := "Gather"
@export var yield_item: ItemDefinition
@export_range(1, 99) var yield_min := 1
@export_range(1, 99) var yield_max := 2
@export var bonus_item: ItemDefinition
@export_range(0.0, 1.0) var bonus_chance := 0.0
@export_range(1, 99) var bonus_amount := 1
## Tool that must be carried (e.g. &"axe"). Empty = bare hands.
@export var required_tool: StringName = &""
## Minimum tier of required_tool (0 wooden, 1 stone, 2 copper, 3 iron).
@export_range(0, 3) var required_tier := 0
## Tool that is optional but speeds gathering up (uses ItemDefinition.tool_efficiency).
@export var bonus_tool: StringName = &""
@export_range(0.1, 10.0) var interaction_duration := 1.0
## Number of harvests before the node is depleted (gathering capacity).
@export_range(1, 99) var max_harvests := 1
## Seconds until a depleted node regrows (0 = never respawns).
@export var respawn_seconds := 180.0
@export var full_prop := ""
@export var depleted_prop := ""
@export var hide_when_depleted := false
@export var gather_sound: StringName = &"rustle"
@export var particle_color := Color(0.5, 0.7, 0.3)
@export var blocks_movement := false
@export var collision_radius := 0.4
@export var collision_height := 1.0
@export var wind := 0.0
@export var occlude := false

@export_group("Strikes")
## > 0: gathered by repeated tool strikes instead of a timed bar. Each strike removes
## the striker's gather power x tool efficiency; at 0 one harvest is granted.
@export var strike_health := 0.0
## Player animation for strikes (&"chop", &"mine") or a quick pick (&"pickup").
@export var gather_animation: StringName = &"gather"
## Seconds without strikes before a damaged node heals back to full.
@export var strike_heal_delay := 12.0
## Optional ore yielded with every harvest when the right tool is used.
@export var ore_item: ItemDefinition
@export_range(0.0, 1.0) var ore_chance := 0.0
## XP source kind for Progression (&"chop", &"mine", &"gather").
@export var xp_kind: StringName = &"gather"
