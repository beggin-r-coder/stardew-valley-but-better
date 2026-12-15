class_name ServiceDefinition
extends RefCounted
## A paid service (data/phase4/services.json): repair, meal, drink, room, rumor,
## blueprint. Kind-specific parameters live in `params`.

var id: StringName
var kind: StringName       # repair | meal | room | rumor | blueprint
var display_name := ""
var description := ""
var price := 0
var npc_id: StringName = &""
var params: Dictionary = {}


static func from_dict(d: Dictionary) -> ServiceDefinition:
	var s := ServiceDefinition.new()
	s.id = StringName(str(d.get("id", "")))
	s.kind = StringName(str(d.get("kind", "")))
	s.display_name = str(d.get("name", s.id))
	s.description = str(d.get("description", ""))
	s.price = maxi(int(d.get("price", 0)), 0)
	s.npc_id = StringName(str(d.get("npc", "")))
	s.params = d.get("params", {}) if d.get("params") is Dictionary else {}
	return s


func validate() -> PackedStringArray:
	var e: PackedStringArray = []
	if not [&"repair", &"meal", &"room", &"rumor", &"blueprint"].has(kind):
		e.append("%s: unknown service kind %s" % [id, kind])
	if kind == &"meal" and Registry.get_item(StringName(str(params.get("item", "")))) == null:
		e.append("%s: meal item missing" % id)
	if kind == &"blueprint" and Registry.get_buildable(StringName(str(params.get("buildable", "")))) == null:
		e.append("%s: blueprint buildable missing" % id)
	return e
