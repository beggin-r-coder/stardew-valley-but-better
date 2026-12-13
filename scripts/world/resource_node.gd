class_name ResourceNode
extends Interactable
## A gatherable world object (branches, logs, stone, plants).
## Rewards are granted exactly once per completed interaction and only if the whole
## yield fits in the inventory; otherwise nothing is consumed (no duplication/loss).

signal depleted_changed(is_depleted: bool)

@export var data: ResourceNodeData
## Stable id used by the save system (never a node path). Unique per region.
@export var persistent_id := ""

var harvests_left := 1
var respawn_left := 0.0
var sprite: Sprite3D
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	kind = Kind.TIMED
	player_animation = &"gather"
	if data == null:
		push_error("ResourceNode %s has no data" % name)
		return
	display_name = data.display_name
	prompt_verb = data.prompt_verb
	add_to_group(&"persistent")
	add_to_group(&"billboards")
	add_to_group(&"resource_nodes")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = maxf(data.collision_radius + 0.25, 0.55)
	cs.shape = sh
	cs.position.y = 0.4
	add_child(cs)
	sprite = Sprite3D.new()
	add_child(sprite)
	if data.blocks_movement:
		_body = StaticBody3D.new()
		_body.collision_layer = 1
		var bcs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = data.collision_radius
		cyl.height = data.collision_height
		bcs.shape = cyl
		bcs.position.y = data.collision_height * 0.5
		_body.add_child(bcs)
		add_child(_body)
	harvests_left = data.max_harvests
	_refresh_visual()
	set_process(false)


func face_camera_yaw(yaw: float) -> void:
	if sprite:
		sprite.global_rotation.y = yaw


func is_depleted() -> bool:
	return harvests_left <= 0


func _tool_ok(player: Node) -> bool:
	return data.required_tool == &"" or (player is Player and (player as Player).inventory.has_tool(data.required_tool))


func can_interact(player: Node) -> bool:
	return super.can_interact(player) and not is_depleted() and _tool_ok(player)


func get_block_reason(player: Node) -> String:
	if is_depleted():
		return "Nothing left to gather"
	if not _tool_ok(player):
		return "Requires %s" % _tool_label(data.required_tool)
	return ""


func get_prompt(player: Node) -> String:
	if not _tool_ok(player):
		return "%s  (needs %s)" % [data.display_name, _tool_label(data.required_tool)]
	return "%s %s" % [data.prompt_verb, data.display_name]


func get_duration(player: Node) -> float:
	var d := data.interaction_duration
	if player is Player:
		var inv := (player as Player).inventory
		for t in [data.required_tool, data.bonus_tool]:
			if t != &"":
				var tool := inv.best_tool(t)
				if tool:
					d /= maxf(tool.tool_efficiency, 0.1)
					break
	return d


func get_focus_point() -> Vector3:
	return global_position


func play_hit_feedback(_player: Node) -> void:
	Sound.play_at(data.gather_sound, global_position)
	Effects.burst(self, global_position + Vector3(0, 0.35, 0), data.particle_color, 10)
	if sprite:
		var tw := create_tween()
		sprite.scale = Vector3(1.06, 0.92, 1.0)
		tw.tween_property(sprite, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_completed(player: Node) -> void:
	if not player is Player or is_depleted():
		return
	var p := player as Player
	var qty := _rng.randi_range(data.yield_min, maxi(data.yield_min, data.yield_max))
	if not p.inventory.add_item_atomic(data.yield_item, qty):
		p.notify_text("Inventory full", true)
		Sound.play(&"ui_error")
		return
	p.notify_text("+%d %s" % [qty, data.yield_item.display_name], false, data.yield_item.icon)
	if data.bonus_item and _rng.randf() < data.bonus_chance:
		if p.inventory.add_item_atomic(data.bonus_item, data.bonus_amount):
			p.notify_text("+%d %s" % [data.bonus_amount, data.bonus_item.display_name], false, data.bonus_item.icon)
	Sound.play(&"pickup")
	harvests_left -= 1
	if is_depleted():
		respawn_left = data.respawn_seconds
		set_process(data.respawn_seconds > 0.0)
		Effects.burst(self, global_position + Vector3(0, 0.3, 0), data.particle_color, 16)
	_refresh_visual()


func _process(delta: float) -> void:
	if respawn_left > 0.0:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()


func respawn() -> void:
	harvests_left = data.max_harvests
	respawn_left = 0.0
	set_process(false)
	_refresh_visual()


func _refresh_visual() -> void:
	var dep := is_depleted()
	var id := data.depleted_prop if dep and data.depleted_prop != "" else data.full_prop
	PixelProps.configure(sprite, id, data.wind, data.occlude and not dep)
	sprite.visible = not (dep and (data.hide_when_depleted or data.depleted_prop == ""))
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not dep else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monitorable = not dep
	if _body:
		_body.process_mode = Node.PROCESS_MODE_DISABLED if dep else Node.PROCESS_MODE_INHERIT
		for c in _body.get_children():
			(c as CollisionShape3D).disabled = dep
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		sprite.global_rotation.y = cam.global_rotation.y
	depleted_changed.emit(dep)


static func _tool_label(t: StringName) -> String:
	match t:
		&"axe":
			return "an axe"
		&"pickaxe":
			return "a pickaxe"
	return "a %s" % t


# ---------------------------------------------------------------- persistence
func get_save_state() -> Dictionary:
	return {"h": harvests_left, "r": respawn_left}


func apply_save_state(d: Dictionary) -> void:
	harvests_left = clampi(int(d.get("h", data.max_harvests)), 0, data.max_harvests)
	respawn_left = maxf(float(d.get("r", 0.0)), 0.0)
	set_process(is_depleted() and respawn_left > 0.0)
	_refresh_visual()


func reset_state() -> void:
	respawn()
