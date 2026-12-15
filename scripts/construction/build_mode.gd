class_name BuildMode
extends Node3D
## Build-mode controller (no UI code: BuildPanel drives it and listens to it).
##
## * PLACE: a ghost of the selected piece follows the aim point (mouse on desktop,
##   otherwise a spot in front of the player, so it moves camera-relative with the
##   joystick), snapped by ConstructionManager rules. Green = valid, red = invalid
##   with the reason. Confirm places it (validated again, paid atomically).
## * MOVE / DEMOLISH / REPAIR: the piece nearest the aim point is highlighted;
##   confirm acts on it (MOVE picks it up, a second confirm puts it down).
## The preview never touches the inventory.
##
## Input while active (consumed before the player sees it): attack / Enter = confirm,
## use / R = rotate, dodge / Esc / B = cancel or close.

signal opened
signal closed
signal state_changed
signal placed(id: String)

enum Mode { OFF, PLACE, MOVE, DEMOLISH, REPAIR }

const AIM_DIST := 2.4
const PICK_RADIUS := 1.6
const HIGHLIGHT := {Mode.MOVE: Color(0.5, 0.8, 1.0, 0.45), Mode.DEMOLISH: Color(1.0, 0.35, 0.3, 0.5),
	Mode.REPAIR: Color(1.0, 0.85, 0.4, 0.45)}

var mode := Mode.OFF
var def: BuildableDefinition
var rot := 0.0
var construction: ConstructionManager
var player: Player
## Tests: fixed aim point (Vector3.INF = normal aiming).
var aim_override := Vector3.INF
var validation := {}
var target_id := ""
var move_id := ""
var message := ""
var _ghost: Node3D
var _ghost_def: BuildableDefinition
var _ghost_valid := true
var _key := ""
var _mouse_aim := false
var _mouse_pos := Vector2.ZERO
var _poll := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func is_active() -> bool:
	return mode != Mode.OFF


func open(p_def: BuildableDefinition = null) -> void:
	if p_def:
		def = p_def
	mode = Mode.PLACE
	move_id = ""
	target_id = ""
	_key = ""
	opened.emit()
	state_changed.emit()


func close() -> void:
	if mode == Mode.OFF:
		return
	_clear_highlight()
	_free_ghost()
	mode = Mode.OFF
	move_id = ""
	closed.emit()


func set_mode(m: Mode) -> void:
	_clear_highlight()
	if m != Mode.PLACE:
		_free_ghost()
	mode = m
	move_id = ""
	_key = ""
	state_changed.emit()


func select(p_def: BuildableDefinition) -> void:
	def = p_def
	if p_def and p_def.rotation_step < 90.0 and fmod(rot, 90.0) != 0.0:
		pass
	if mode != Mode.PLACE:
		set_mode(Mode.PLACE)
	_key = ""
	state_changed.emit()


func rotate_step(dir := 1.0) -> void:
	var step := def.rotation_step if def and mode == Mode.PLACE else 90.0
	if move_id != "":
		var d := construction.def_of(construction.record(move_id))
		step = d.rotation_step if d else 90.0
	rot = fposmod(rot + step * dir, 360.0)
	_key = ""
	Sound.play(&"ui_click", 1.2)


## The world point the player is aiming at.
func aim_point() -> Vector3:
	if aim_override != Vector3.INF:
		return aim_override
	if _mouse_aim:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var from := cam.project_ray_origin(_mouse_pos)
			var to := from + cam.project_ray_normal(_mouse_pos) * 80.0
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			q.exclude = [player.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and (hit.position as Vector3).distance_to(player.global_position) < 9.0:
				return hit.position
	var d := AIM_DIST
	if def and mode == Mode.PLACE:
		d = maxf(AIM_DIST, maxf(def.footprint.x, def.footprint.z) * 0.5 + 1.0)
		if def.placement == BuildableDefinition.Placement.EDGE or def.placement == BuildableDefinition.Placement.DOOR:
			d = 1.4
	return player.global_position + player.facing_vector() * d


# ================================================================== actions
func confirm() -> void:
	match mode:
		Mode.PLACE:
			_place()
		Mode.MOVE:
			if move_id == "":
				if target_id != "":
					var rec := construction.record(target_id)
					if not construction.dependants(target_id).is_empty():
						_say("Other pieces rest on it", true)
						return
					move_id = target_id
					rot = float(rec.get("rot", 0.0))
					_clear_highlight()
					_key = ""
					_say("Choose a new spot")
				else:
					_say("Aim at a piece to move", true)
			else:
				var r := construction.relocate(move_id, aim_point(), rot)
				if r.ok:
					_say("Moved")
					Sound.play_at(&"craft", aim_point(), 1.2)
					move_id = ""
					_free_ghost()
				else:
					_say(r.reason, true)
		Mode.DEMOLISH:
			if target_id == "":
				_say("Aim at a piece to remove", true)
				return
			var d := construction.def_of(construction.record(target_id))
			var r2 := construction.demolish(target_id, player.inventory)
			if r2.ok:
				var txt := "Removed %s" % (d.display_name if d else "piece")
				if not (r2.refund as Array).is_empty():
					var parts: PackedStringArray = []
					for e in r2.refund:
						var it := Registry.get_item(StringName(str(e[0])))
						parts.append("%d %s" % [e[1], it.display_name if it else str(e[0])])
					txt += " (+%s)" % ", ".join(parts)
				_say(txt)
				Sound.play_at(&"chop", player.global_position, 0.8)
				target_id = ""
				_swing()
			else:
				_say(r2.reason, true)
		Mode.REPAIR:
			if target_id == "":
				_say("Aim at a piece to repair", true)
				return
			var r3 := construction.repair(target_id, player.inventory)
			_say("Repaired" if r3.ok else r3.reason, not r3.ok)
			if r3.ok:
				_swing()
	state_changed.emit()


func _place() -> void:
	if def == null:
		_say("Choose something to build", true)
		return
	var r := construction.place(def, aim_point(), rot, player.inventory)
	if r.ok:
		_say("Built %s" % def.display_name)
		Sound.play_at(&"craft", aim_point())
		Effects.burst(construction, BuildMaterials.v3(construction.record(r.id).pos) + Vector3(0, 0.4, 0),
			Color(0.75, 0.62, 0.42), 12)
		_swing()
		placed.emit(r.id)
		GameEvents.built(def.id)
		_key = ""
		# placeable items (kit, chest) are single-use: leave build mode when none are left
		if def.from_item and player.inventory.count_item(def.from_item.id) <= 0 and not construction.free_build:
			close()
	elif r.reason != "":
		_say(r.reason, true)
		Sound.play(&"ui_error")


func _swing() -> void:
	if player and not player.is_busy():
		player.machine.change(&"tool", {"anim": &"mine", "duration": 0.42, "impact": 1.0,
			"face": aim_point(), "label": "build"})


func cancel() -> void:
	if mode == Mode.MOVE and move_id != "":
		move_id = ""
		_free_ghost()
		_say("Move cancelled")
		state_changed.emit()
		return
	close()


func _say(t: String, warn := false) -> void:
	message = t
	if player:
		player.notify_text(t, warn)


# ================================================================== frame
func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.OFF:
		return
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_aim = true
		_mouse_pos = event.position
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
		if event is InputEventMouseButton:
			_mouse_pos = event.position
			_mouse_aim = true
		confirm()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("rotate") or event.is_action_pressed("use_item"):
		rotate_step()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dodge") or event.is_action_pressed("build") or event.is_action_pressed("pause"):
		cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action("attack") or event.is_action("interact"):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadMotion:
		if event.is_action("move_left") or event.is_action("move_right") or event.is_action("move_up") or event.is_action("move_down"):
			_mouse_aim = false


func _process(delta: float) -> void:
	if mode == Mode.OFF or player == null:
		return
	if player.read_move_input().length() > 0.3:
		_mouse_aim = false
	_poll -= delta
	var aim := aim_point()
	if mode == Mode.PLACE or move_id != "":
		var d := def if mode == Mode.PLACE else construction.def_of(construction.record(move_id))
		if d == null:
			_free_ghost()
			return
		var key := "%s|%.2f|%.2f|%.2f|%.0f" % [d.id, snappedf(aim.x, 0.25), snappedf(aim.y, 0.25), snappedf(aim.z, 0.25), rot]
		if key != _key or _poll <= 0.0:
			_key = key
			_poll = 0.25
			validation = construction.validate(d, aim, rot, move_id)
			var ok: bool = validation.ok and (move_id != "" or construction.can_afford(d, player.inventory))
			if validation.ok and not ok:
				validation.reason = construction.missing_text(d, player.inventory)
			_show_ghost(d, ok)
			_ghost.global_position = validation.pos
			_ghost.rotation_degrees.y = float(validation.rot)
			state_changed.emit()
	else:
		_pick_target(aim)


func _pick_target(aim: Vector3) -> void:
	var best := ""
	var best_d := PICK_RADIUS
	for id in construction.nodes:
		var s: Structure = construction.nodes[id]
		if not is_instance_valid(s):
			continue
		var c := s.global_position + Vector3(0, minf(s.def.footprint.y * 0.5, 1.2), 0)
		var dist := Vector2(c.x - aim.x, c.z - aim.z).length() + absf(c.y - aim.y) * 0.25
		if s.def.is_edge_piece():
			dist -= 0.3  # walls are thin: be generous
		if dist < best_d:
			best_d = dist
			best = id
	if best != target_id:
		_clear_highlight()
		target_id = best
		if best != "":
			(construction.nodes[best] as Structure).set_highlight(HIGHLIGHT.get(mode, Color(1, 1, 1, 0.4)))
		state_changed.emit()


func _clear_highlight() -> void:
	if target_id != "" and construction and construction.nodes.has(target_id) and is_instance_valid(construction.nodes[target_id]):
		(construction.nodes[target_id] as Structure).set_highlight(Color(0, 0, 0, 0))
	target_id = ""


func _show_ghost(d: BuildableDefinition, valid: bool) -> void:
	if _ghost and _ghost_def == d and _ghost_valid == valid:
		return
	_free_ghost()
	_ghost = Node3D.new()
	_ghost.name = "BuildGhost"
	construction.add_child(_ghost)
	BuildMaterials.build_parts(d, _ghost, valid)
	_ghost_def = d
	_ghost_valid = valid


func _free_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
	_ghost = null
	_ghost_def = null


func target_description() -> String:
	if target_id == "":
		return ""
	var rec := construction.record(target_id)
	var d := construction.def_of(rec)
	if d == null:
		return ""
	match mode:
		Mode.DEMOLISH:
			var why := construction.can_demolish(target_id, player.inventory)
			if why != "":
				return "%s: %s" % [d.display_name, why]
			var parts: PackedStringArray = []
			for e in construction.refund_for(rec, d):
				var it := Registry.get_item(StringName(str(e[0])))
				parts.append("%d %s" % [e[1], it.display_name if it else str(e[0])])
			return "Remove %s - refund: %s" % [d.display_name, ", ".join(parts) if not parts.is_empty() else "nothing"]
		Mode.REPAIR:
			var cost := construction.repair_cost(target_id)
			if cost.is_empty():
				return "%s is in good condition (%d/%d)" % [d.display_name, int(rec.hp), d.max_health]
			return "Repair %s (%d/%d) for %d %s" % [d.display_name, int(rec.hp), d.max_health, cost[1], (cost[0] as RecipeIngredient).label()]
		Mode.MOVE:
			return "Move %s" % d.display_name
	return d.display_name
