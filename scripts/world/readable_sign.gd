class_name ReadableSign
extends Interactable
## Environmental storytelling: signposts, carved stones, journals.

signal read(title: String, body: String)

@export var title := "Signpost"
@export_multiline var body := ""


func _ready() -> void:
	kind = Kind.INSTANT
	prompt_verb = "Read"
	display_name = title
	add_to_group(&"readables")
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.9
	cs.shape = s
	cs.set_meta(&"generated", true)
	cs.position.y = 0.4
	add_child(cs)


func _on_completed(_player: Node) -> void:
	read.emit(title, body)
