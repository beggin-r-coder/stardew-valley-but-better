class_name PointOfInterestDefinition
extends Resource
## Local offsets in metres, centred on the settlement-free portion of a cell.
@export var id: String
@export var label: String
@export var hint: String
@export var props: PackedStringArray
@export var loot: String
@export var xp := 45
@export var guarded := false
@export var radius := 3.0
@export var unique := false
@export var allowed: PackedInt32Array
@export var weight := 1
@export var max_slope := 0.65
