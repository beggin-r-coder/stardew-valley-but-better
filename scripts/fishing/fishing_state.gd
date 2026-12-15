class_name FishingState
extends PlayerState
## Fishing as one player state with explicit sub-states:
##   AIMING -> CASTING -> WAITING -> BITE -> REELING -> SUCCESS | FAILURE
## plus CANCELLED (moved, dodged, hit by an enemy, rod put away). Leaving the state
## for any reason runs exit(), which removes the bobber and line, so combat can
## always interrupt fishing safely and nothing is ever granted twice.
##
## Controls (same on keyboard, controller and touch): press Use (or Interact) to cast
## at the marker, again when the bobber dips, then HOLD to reel while keeping the
## line tension out of the red. Move or dodge to cancel.

enum Phase { IDLE, AIMING, CASTING, WAITING, BITE, REELING, SUCCESS, FAILURE, CANCELLED }

const CAST_TIME := 0.55
const AIM_SPEED := 0.55   # marker sweeps per second (0..1..0)
const MIN_CAST := 1.6
const RESULT_TIME := 1.1
const GIVE_UP_TIME := 5.0

var phase := Phase.IDLE
var zone: FishingZone
var rod: ItemDefinition
var rod_slot := -1
var fish: FishDefinition
var tension := 0.0
var progress := 0.0
var message := ""
var aim := 0.0       # 0..1 marker position along the cast range
var target := Vector3.ZERO
var _t := 0.0
var _aim_dir := 1.0
var _wait := 0.0
var _low_t := 0.0
var _rng := RandomNumberGenerator.new()
var _bobber: MeshInstance3D
var _marker: MeshInstance3D
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _dir := Vector3.FORWARD
var _range := 5.0
var _pull_phase := 0.0


func enter(data: Dictionary) -> void:
	zone = data.get("zone")
	rod = data.get("rod")
	rod_slot = int(data.get("slot", -1))
	_dir = player.facing_vector()
	_dir.y = 0.0
	_dir = _dir.normalized()
	_range = zone.def.cast_range if zone and zone.def else 5.0
	_rng.randomize()
	fish = null
	tension = 0.0
	progress = 0.0
	message = ""
	aim = 0.5
	_aim_dir = 1.0
	_t = 0.0
	player.anim.play(&"idle", true)
	_make_visuals()
	_set_phase(Phase.AIMING)


func exit() -> void:
	if phase in [Phase.AIMING, Phase.CASTING, Phase.WAITING, Phase.BITE, Phase.REELING]:
		phase = Phase.CANCELLED
	for n in [_bobber, _marker, _line]:
		if is_instance_valid(n):
			n.queue_free()
	_bobber = null
	_marker = null
	_line = null
	player.gather_progress.emit(0.0, false)


func _set_phase(p: Phase) -> void:
	phase = p
	_t = 0.0
	match p:
		Phase.AIMING:
			message = "Press Use to cast"
		Phase.CASTING:
			player.anim.play(&"attack1", true)
			player.set_weapon_visual_for(&"interact")
			Sound.play(&"swing")
			message = ""
		Phase.WAITING:
			player.anim.play(&"idle", true)
			_wait = FishingService.bite_delay(zone.def, _raining(), _rng)
			message = "Waiting for a bite..."
		Phase.BITE:
			var hour := _hour()
			var tier := rod.tool_tier if rod else 0
			fish = FishingService.roll(zone.def, hour, _raining(), tier, _rng)
			if fish == null:
				_fail("Nothing's biting here right now")
				return
			message = "Bite! Press Use!"
			Sound.play(&"ui_open", 1.6)
			CombatFeel.text_popup(target + Vector3(0, 0.6, 0), "!", Color(1, 0.9, 0.4))
		Phase.REELING:
			player.anim.play(&"gather", true)
			tension = 0.25
			progress = 0.3
			_low_t = 0.0
			_pull_phase = _rng.randf() * TAU
			message = "Hold Use to reel - watch the tension!"
		Phase.SUCCESS, Phase.FAILURE:
			player.anim.play(&"idle", true)


## Debug / tests: the fish bites on the next frame.
func force_bite() -> void:
	if phase == Phase.WAITING:
		_wait = _t


func _fail(msg: String) -> void:
	message = msg
	player.notify_text(msg, true)
	_set_phase(Phase.FAILURE)


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)
	_t += delta
	var buf := player.input_buffer
	if phase in [Phase.AIMING, Phase.WAITING, Phase.CASTING, Phase.BITE, Phase.REELING]:
		if player.read_move_input().length() > 0.6 or buf.consume(&"dodge") or buf.consume(&"light"):
			message = "Stopped fishing"
			machine.change(&"idle")
			return
	match phase:
		Phase.AIMING:
			aim += _aim_dir * AIM_SPEED * delta
			if aim > 1.0 or aim < 0.0:
				_aim_dir = -_aim_dir
				aim = clampf(aim, 0.0, 1.0)
			target = _aim_point()
			if _marker:
				_marker.global_position = target + Vector3(0, 0.05, 0)
		Phase.CASTING:
			var k := clampf(_t / CAST_TIME, 0.0, 1.0)
			var start := _tip()
			var p := start.lerp(target, k) + Vector3.UP * sin(k * PI) * 1.4
			if _bobber:
				_bobber.global_position = p
			if k >= 1.0:
				if FishingZone.at(player.get_world_3d(), target) == null:
					_fail("The bobber landed on the bank")
					return
				Effects.burst(player.get_parent(), target, Color(0.7, 0.85, 1.0), 8)
				Sound.play_at(&"splash", target)
				_set_phase(Phase.WAITING)
		Phase.WAITING:
			_bob(0.02)
			if _t >= _wait:
				_set_phase(Phase.BITE)
		Phase.BITE:
			_bob(0.09 * (1.0 + sin(_t * 30.0)))
			if _t >= FishingService.bite_window(fish):
				_fail("It got away...")
		Phase.REELING:
			_reel(delta)
		Phase.SUCCESS, Phase.FAILURE:
			if _t >= RESULT_TIME:
				machine.change(&"idle")
				return
	_draw_line()


func _reel(delta: float) -> void:
	var diff := fish.difficulty if fish else 0.3
	var holding := Input.is_action_pressed(&"use_item") or Input.is_action_pressed(&"interact")
	# the fish surges in waves; harder fish pull harder and less predictably
	var pull := diff * (0.55 + 0.45 * sin(_t * (2.2 + diff * 3.0) + _pull_phase)) \
		+ (diff * 0.6 if _rng.randf() < diff * delta * 2.0 else 0.0)
	if holding:
		progress += (0.34 - 0.16 * diff) * delta
		tension += (0.42 + pull * 0.9) * delta
	else:
		tension -= (0.75 - 0.25 * diff) * delta
		progress -= (0.05 + 0.08 * diff) * delta
	tension = clampf(tension, 0.0, 1.2)
	progress = clampf(progress, 0.0, 1.0)
	_bob(0.03 + pull * 0.05)
	if tension >= 1.0:
		_fail("The line snapped!")
		return
	if progress <= 0.0:
		_low_t += delta
		if _low_t > 1.0:
			_fail("It slipped the hook")
			return
	else:
		_low_t = 0.0
	if _t > GIVE_UP_TIME * 4.0:
		_fail("The fish wore you out")
		return
	if progress >= 1.0:
		_succeed()


func _succeed() -> void:
	var weight := FishingService.roll_weight(fish, _rng)
	var item := fish.item
	if not player.inventory.add_item_atomic(item, 1):
		WorldDrop.spawn(player.get_parent(), item, 1, player.global_position, _rng)
		player.notify_text("Bag full - the %s flops at your feet" % item.display_name, true)
	else:
		player.notify_text("Caught a %s (%.2f kg)!" % [item.display_name, weight], false, item.icon)
	var xp := {FishDefinition.Rarity.COMMON: 4, FishDefinition.Rarity.UNCOMMON: 7,
		FishDefinition.Rarity.RARE: 16, FishDefinition.Rarity.LEGENDARY: 30}.get(fish.rarity, 4) as int
	player.progression.add_repeatable_xp(xp, "fish_%s" % fish.id, "fish")
	player.wear_tool(&"fishing_rod")
	Sound.play(&"pickup", 1.2)
	CombatFeel.text_popup(player.global_position + Vector3(0, 1.6, 0), item.display_name, item.rarity_color())
	message = "Caught a %s!" % item.display_name
	player.fish_caught.emit(fish, weight)
	GameEvents.fished(item.id)
	_set_phase(Phase.SUCCESS)


func on_interact_pressed() -> bool:
	press()
	return true


## Use / Interact while fishing.
func press() -> void:
	match phase:
		Phase.AIMING:
			if target.distance_to(player.global_position) < MIN_CAST - 0.2:
				return
			_set_phase(Phase.CASTING)
		Phase.WAITING:
			_fail("Too early - you pulled the bait away")
		Phase.BITE:
			_set_phase(Phase.REELING)


func allows_ui() -> bool:
	return false


func _aim_point() -> Vector3:
	var d := lerpf(MIN_CAST, _range, aim)
	var p := player.global_position + _dir * d
	# drop the marker to the water surface / ground below
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 6.0, 1)
	var hit := space.intersect_ray(q)
	var y: float = (hit.position as Vector3).y if not hit.is_empty() else p.y
	var surface := zone.surface() if zone else y
	if zone and FishingZone.at(player.get_world_3d(), Vector3(p.x, surface, p.z)):
		y = surface
	return Vector3(p.x, y, p.z)


func _tip() -> Vector3:
	return player.global_position + Vector3(0, 1.2, 0) + _dir * 0.55


func _bob(amp: float) -> void:
	if _bobber:
		_bobber.global_position = target + Vector3(0, 0.04 - amp + sin(_t * 4.0) * 0.015, 0)


func _raining() -> bool:
	var w := player.get_tree().get_first_node_in_group(&"weather")
	return w != null and bool(w.call(&"is_raining"))


func _hour() -> float:
	var wt := player.get_tree().get_first_node_in_group(&"world_time") as WorldTime
	return wt.hour if wt else 12.0


func _make_visuals() -> void:
	var parent := player.get_parent()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.3, 0.25)
	_bobber = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.07
	s.height = 0.14
	s.radial_segments = 6
	s.rings = 3
	_bobber.mesh = s
	_bobber.material_override = mat
	_bobber.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_bobber)
	_bobber.global_position = _tip()
	_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.3
	ring.rings = 12
	ring.ring_segments = 4
	_marker.mesh = ring
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.9, 0.5, 0.8)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker.material_override = mm
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_marker)
	_line_mesh = ImmediateMesh.new()
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.92, 0.92, 0.85)
	_line.material_override = lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_line)


func _draw_line() -> void:
	if _line_mesh == null or _bobber == null:
		return
	if phase == Phase.AIMING:
		_bobber.visible = false
		_line_mesh.clear_surfaces()
		return
	_bobber.visible = true
	if _marker:
		_marker.visible = false
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var a := _tip()
	var b := _bobber.global_position
	for i in 9:
		var k := i / 8.0
		var sag := sin(k * PI) * (0.35 if phase == Phase.WAITING else 0.1)
		_line_mesh.surface_add_vertex(a.lerp(b, k) - Vector3(0, sag, 0))
	_line_mesh.surface_end()
