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
## Absolute game hour this node grows back (ResourceRegrowth); -1 = not depleted.
var regrow_at := -1.0
## Fallback countdown (real seconds) only used when no ResourceRegrowth exists
## (isolated tests / tools).
var respawn_left := 0.0
var strike_health := 0.0
var _since_strike := 0.0
var sprite: Sprite3D
var sapling: MeshInstance3D
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	kind = Kind.TIMED
	if data == null:
		push_error("ResourceNode %s has no data" % name)
		return
	player_animation = data.gather_animation
	strike_health = data.strike_health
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
	if data.required_tool == &"":
		return true
	if not player is Player:
		return false
	var t := (player as Player).best_tool(data.required_tool)
	return t != null and t.tool_tier >= data.required_tier


func uses_strikes() -> bool:
	return data.strike_health > 0.0


## Damage one strike does: gather power x the best matching tool's efficiency
## (bare hands on a rock that merely prefers a pickaxe: half power).
func strike_power(player: Player) -> float:
	var eff := 0.5
	for t in [data.required_tool, data.bonus_tool]:
		if t != &"":
			var tool := player.best_tool(t)
			if tool:
				eff = tool.tool_efficiency
				break
	if data.required_tool == &"" and data.bonus_tool == &"":
		eff = 1.0
	return player.stats.gather_power * eff


## One tool strike (from the impact frame of the chop/mine animation).
## Returns true when this strike finished a harvest (reward granted).
func strike(player: Player) -> bool:
	if is_depleted():
		return true
	strike_health -= strike_power(player)
	for t in [data.required_tool, data.bonus_tool]:
		if t != &"" and player.has_tool(t):
			player.wear_tool(t)
			break
	_since_strike = 0.0
	set_process(true)
	play_hit_feedback(player)
	if strike_health <= 0.0:
		complete(player)
		strike_health = data.strike_health
		return true
	return false


## 0..1 remaining strike health (HUD progress for strike nodes).
func strike_fraction() -> float:
	return clampf(strike_health / maxf(data.strike_health, 0.01), 0.0, 1.0) if uses_strikes() else 1.0


func can_interact(player: Node) -> bool:
	return super.can_interact(player) and not is_depleted() and _tool_ok(player)


func get_block_reason(player: Node) -> String:
	if is_depleted():
		return "Nothing left to gather"
	if not _tool_ok(player):
		if data.required_tier > 0 and player is Player and (player as Player).has_tool(data.required_tool):
			return "Needs a %s %s or better" % [TIER_NAMES[data.required_tier], data.required_tool]
		return "Requires %s" % _tool_label(data.required_tool)
	return ""


const TIER_NAMES := ["wooden", "stone", "copper", "iron"]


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


func play_hit_feedback(player: Node) -> void:
	# Each strike lands a touch higher, so the last blow is anticipated.
	var rise := 1.0 + 0.16 * (1.0 - strike_fraction()) if uses_strikes() else 1.0
	Sound.play_at(data.gather_sound, global_position, rise)
	var h := 0.35 if data.collision_height < 1.5 else 0.9
	Effects.burst(self, global_position + Vector3(0, h, 0), data.particle_color, 12 if uses_strikes() else 10)
	if sprite:
		var tw := create_tween()
		if uses_strikes():
			# shake away from the striker: a quick lean and wobble back
			var away := 1.0
			if player is Node3D:
				var cam := get_viewport().get_camera_3d()
				if cam:
					away = signf((global_position - (player as Node3D).global_position).dot(cam.global_basis.x))
			sprite.rotation.z = -0.06 * away
			sprite.scale = Vector3(1.03, 0.97, 1.0)
			tw.set_parallel(true)
			tw.tween_property(sprite, "rotation:z", 0.0, 0.28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			sprite.scale = Vector3(1.06, 0.92, 1.0)
			tw.tween_property(sprite, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Gathering rhythm: harvests in quick succession build a streak, marked with
## a popup and a brighter burst. Cosmetic only, so yields stay balanced.
const RHYTHM_WINDOW_MS := 9000
static var rhythm := 0
static var _rhythm_at := -100000


static func note_rhythm() -> int:
	var now := Time.get_ticks_msec()
	rhythm = rhythm + 1 if now - _rhythm_at < RHYTHM_WINDOW_MS else 1
	_rhythm_at = now
	return rhythm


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
	if data.yield_item.has_tag(&"ore"):
		GameEvents.mined(data.yield_item.id, qty)
	else:
		GameEvents.gathered(data.yield_item.id, qty)
	if data.bonus_item and _rng.randf() < data.bonus_chance:
		if p.inventory.add_item_atomic(data.bonus_item, data.bonus_amount):
			p.notify_text("+%d %s" % [data.bonus_amount, data.bonus_item.display_name], false, data.bonus_item.icon)
	if data.ore_item and (data.bonus_tool == &"" or p.has_tool(data.bonus_tool)) and _rng.randf() < data.ore_chance:
		if p.inventory.add_item_atomic(data.ore_item, 1):
			p.notify_text("+1 %s" % data.ore_item.display_name, false, data.ore_item.icon)
			GameEvents.mined(data.ore_item.id, 1)
			CombatFeel.text_popup(global_position + Vector3(0, 1.0, 0), data.ore_item.display_name, Color(0.95, 0.75, 0.45))
	p.progression.add_repeatable_xp(int(p.progression.table.xp_rewards.get(String(data.xp_kind), 2)),
		"gather_%s" % data.id, String(data.xp_kind))
	Sound.play_chain()
	var streak := note_rhythm()
	if streak >= 3:
		var warm := Color(0.72, 0.95, 0.62).lerp(Color(1.0, 0.86, 0.45), clampf((streak - 3) / 9.0, 0.0, 1.0))
		CombatFeel.text_popup(global_position + Vector3(0, 1.35, 0), "Rhythm ×%d" % streak, warm)
		if streak % 5 == 0:
			CombatFeel.ring(global_position + Vector3(0, 0.3, 0))
			Sound.play_at(&"dew", global_position, 1.0 + minf(streak, 20) * 0.02)
	if uses_strikes():
		# The node gives way: a short settle, a deep knock and a nudge.
		Sound.play_at(&"fell", global_position)
		CombatFeel.hitstop(0.045)
		if player is Node3D:
			CombatFeel.shake(global_position - (player as Node3D).global_position, 0.18)
	harvests_left -= 1
	if is_depleted():
		_schedule_regrowth()
		Effects.burst(self, global_position + Vector3(0, 0.3, 0), data.particle_color, 16)
	_refresh_visual()


func _process(delta: float) -> void:
	if respawn_left > 0.0:
		respawn_left -= delta
		if respawn_left <= 0.0:
			respawn()
		return
	if uses_strikes() and strike_health < data.strike_health:
		_since_strike += delta
		if _since_strike >= data.strike_heal_delay:
			strike_health = data.strike_health  # left alone: the cut heals over
			set_process(false)
	else:
		set_process(false)


func _schedule_regrowth() -> void:
	if data.respawn_seconds <= 0.0:
		return
	var rg := ResourceRegrowth.instance
	if rg:
		regrow_at = rg.now() + rg.hours_for(data.respawn_seconds)
		rg.schedule(self)
	else:
		respawn_left = data.respawn_seconds
		set_process(true)


func respawn() -> void:
	harvests_left = data.max_harvests
	respawn_left = 0.0
	regrow_at = -1.0
	if ResourceRegrowth.instance:
		ResourceRegrowth.instance.unschedule(self)
	strike_health = data.strike_health
	set_process(false)
	_refresh_visual()


func _refresh_visual() -> void:
	var dep := is_depleted()
	var id := data.depleted_prop if dep and data.depleted_prop != "" else data.full_prop
	# Keep the strike tween on the parent and swap back to the stump on harvest.
	if id == "young_tree" and not dep:
		if not sapling:
			sapling = MeshInstance3D.new()
			sapling.mesh = preload("res://scripts/world/grove.gd").mesh_for("young_tree")
			sprite.add_child(sapling)
		sprite.texture = null
		sapling.show()
	else:
		if sapling: sapling.hide()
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
	var d := {"h": harvests_left}
	if is_depleted():
		d["g"] = regrow_at
		if respawn_left > 0.0:
			d["r"] = respawn_left
	return d


func apply_save_state(d: Dictionary) -> void:
	harvests_left = clampi(int(d.get("h", data.max_harvests)), 0, data.max_harvests)
	respawn_left = 0.0
	regrow_at = -1.0
	set_process(false)
	var rg := ResourceRegrowth.instance
	if is_depleted() and data.respawn_seconds > 0.0:
		if rg:
			if d.has("g") and float(d["g"]) >= 0.0:
				regrow_at = float(d["g"])
			else:
				# v2 saves stored real seconds left
				regrow_at = rg.now() + rg.hours_for(maxf(float(d.get("r", data.respawn_seconds)), 0.0))
			rg.schedule(self)
		else:
			respawn_left = maxf(float(d.get("r", data.respawn_seconds)), 0.0)
			set_process(true)
	elif rg:
		rg.unschedule(self)
	_refresh_visual()


func reset_state() -> void:
	respawn()

func _exit_tree() -> void:
	if is_instance_valid(ResourceRegrowth.instance):
		ResourceRegrowth.instance.unschedule(self)
