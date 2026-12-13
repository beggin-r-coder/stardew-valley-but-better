class_name CraftingStation
extends Interactable
## Opens the crafting interface filtered to this station's recipes.

signal opened(station_id: StringName, station: CraftingStation)

@export var station_id: StringName = &"workbench"


func _ready() -> void:
	kind = Kind.INSTANT
	prompt_verb = "Craft at"
	add_to_group(&"stations")
	if get_child_count() == 0:
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 1.1
		cs.shape = s
		cs.position.y = 0.4
		add_child(cs)


func _on_completed(_player: Node) -> void:
	opened.emit(station_id, self)
