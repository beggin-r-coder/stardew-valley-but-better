class_name BiomeDefinition
extends Resource
## Immutable catalog entry. Reorder only with a generator and save migration.
@export var id: String
@export var display_name: String
@export var post: String
@export var broker: String
@export var temperature: Vector2
@export var moisture: Vector2
@export var elevation: Vector2
@export var ground: Color
@export var material: Shader
@export var canopy: String
@export var understory: String
@export var density: int
@export var harvest: String
@export var enemy: String
@export var wildlife: Vector2i
@export var ambience: String
@export var forecast: PackedInt32Array
@export var dim: float
@export var danger: float
@export var relic_rolls := 3
@export var settlement_slope := 0.3
@export var snow := false
