class_name Player
extends CharacterBody3D
## Player root. The physics body (this node) is fully separate from the visual
## representation (VisualRoot): gameplay never reads sprite state.
## Desktop, controller and touch input all arrive through the InputMap, so there is
## exactly one code path for every platform.
##
## Components: AnimationController, MovementController, PlayerStats (CharacterStats),
## InteractionDetector, PlayerStateMachine (scene) + Equipment, Progression, Hitbox,
## Hurtbox and an InputBuffer (created here).

signal gather_progress(value: float, visible: bool)
signal notification_requested(text: String, icon: Texture2D, warning: bool)
signal focus_changed(target: Interactable)
signal place_requested(item: ItemDefinition, at: Vector3)
signal died
signal respawned
signal rest_completed(spot: Node3D)
signal item_crafted(recipe_id: StringName)
signal hit_taken(amount: float)
## Phase 3
signal sleep_requested(spot: Node3D)
signal tool_use_requested(item: ItemDefinition, slot: int)
signal fish_caught(fish: FishDefinition, weight: float)
signal tool_broken(item: ItemDefinition)

## Hold the attack button at least this long for a heavy attack.
const HEAVY_HOLD := 0.28
## Brief invulnerability after being hit (prevents stun-locks by groups).
const HIT_GRACE := 0.55
const UNARMED_DAMAGE := 3.0

@export var inventory_capacity := 24
@export var hotbar_size := 6

@onready var visual_root: Node3D = $VisualRoot
@onready var body_sprite: Sprite3D = $VisualRoot/Body
@onready var anim: AnimationController = $AnimationController
@onready var movement: MovementController = $MovementController
@onready var stats: PlayerStats = $Stats
@onready var detector: InteractionDetector = $InteractionDetector
@onready var machine: PlayerStateMachine = $StateMachine
@onready var camera_target: Marker3D = $CameraTarget

var inventory: Inventory
var equipment: Equipment
var progression: Progression
var buffs: BuffSystem
var survival: Survival
var hitbox: Hitbox
var hurtbox: Hurtbox
var windstep := preload("res://scripts/player/windstep.gd").new()
var input_buffer := InputBuffer.new()
var feel: MovementFeel
var camera: Camera3D
var input_enabled := true
var combo_step_hint := 0
## Respawn point (set by resting at a campfire). Vector3.INF = region spawn.
var checkpoint := Vector3.INF
var _attack_down_at := -1.0
var _heavy_fired := false
var _grace := 0.0
var _flash := 0.0
var _unarmed_combo: Array[AttackDefinition] = []
var _unarmed_heavy: AttackDefinition
var _body_mat: ShaderMaterial
var _current_palette: Object = null


func _init() -> void:
	inventory = Inventory.new(inventory_capacity, hotbar_size)
	add_to_group(&"player")


func _ready() -> void:
	if inventory.capacity != inventory_capacity:
		inventory = Inventory.new(inventory_capacity, hotbar_size)
	_body_mat = body_sprite.material_override as ShaderMaterial
	movement.setup(self)
	feel = MovementFeel.new()
	feel.setup(self)
	add_child(feel)
	progression = Progression.new()
	progression.name = "Progression"
	add_child(progression)
	progression.setup(stats)
	equipment = Equipment.new()
	equipment.name = "Equipment"
	add_child(equipment)
	equipment.setup(stats, inventory, func() -> int: return progression.level)
	equipment.changed.connect(func(_s: StringName) -> void: _refresh_weapon_palette())
	hitbox = Hitbox.new()
	hitbox.name = "Hitbox"
	hitbox.team = &"player"
	add_child(hitbox)
	hurtbox = Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.team = &"player"
	hurtbox.radius = 0.32
	hurtbox.height = 1.3
	hurtbox.receiver = self
	add_child(hurtbox)
	_build_unarmed_moves()
	machine.register(&"idle", IdleState.new(), self)
	machine.register(&"walk", WalkState.new(), self)
	machine.register(&"run", RunState.new(), self)
	machine.register(&"gather", GatherState.new(), self)
	machine.register(&"interact", InteractState.new(), self)
	machine.register(&"disabled", DisabledState.new(), self)
	machine.register(&"attack", AttackState.new(), self)
	machine.register(&"dodge", DodgeState.new(), self)
	machine.register(&"hurt", HurtState.new(), self)
	machine.register(&"dead", DeadState.new(), self)
	machine.register(&"rest", RestState.new(), self)
	machine.register(&"use", UseItemState.new(), self)
	machine.register(&"tool", ToolState.new(), self)
	machine.register(&"sit", SitState.new(), self)
	machine.register(&"fish", FishingState.new(), self)
	machine.change(&"idle")
	buffs = BuffSystem.new()
	buffs.name = "Buffs"
	add_child(buffs)
	buffs.setup(stats)
	survival = Survival.new()
	survival.name = "Survival"
	add_child(survival)
	survival.setup(stats, buffs)
	buffs.buffs_changed.connect(survival._apply)
	detector.focus_changed.connect(func(t: Interactable) -> void: focus_changed.emit(t))
	stats.died.connect(_on_died)
	add_child(windstep)
	var grass := GrassTrail.new()
	grass.name = "GrassTrail"
	add_child(grass)
	var ground := GroundFX.new()
	ground.name = "GroundFX"
	add_child(ground)
	_refresh_weapon_palette()


func _build_unarmed_moves() -> void:
	var a := AttackDefinition.make(&"punch_1", &"punch", 1.0, 0.07, 0.08, 0.16, 1.05, 100.0, 2.5, 4.0)
	a.impact_frame = 1
	a.vfx = &"none"
	a.hitstop = 0.04
	a.shake = 0.12
	var b := AttackDefinition.make(&"punch_2", &"punch", 1.15, 0.07, 0.08, 0.2, 1.05, 100.0, 3.0, 4.0)
	b.impact_frame = 1
	b.vfx = &"none"
	b.hitstop = 0.045
	b.shake = 0.15
	_unarmed_combo = [a, b]
	_unarmed_heavy = AttackDefinition.make(&"punch_heavy", &"punch", 2.0, 0.22, 0.1, 0.3, 1.15, 110.0, 6.0, 14.0)
	_unarmed_heavy.impact_frame = 1
	_unarmed_heavy.vfx = &"none"
	_unarmed_heavy.hitstop = 0.07
	_unarmed_heavy.shake = 0.35
	_unarmed_heavy.sfx = &"swing_heavy"


func _physics_process(delta: float) -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera:
		var yaw := camera.global_basis.get_euler().y
		movement.camera_basis = Basis(Vector3.UP, yaw)
		visual_root.rotation.y = yaw  # card faces the fixed camera direction
	movement.speed_multiplier = stats.speed
	# hold-to-heavy: fires the moment the hold threshold is crossed
	if _attack_down_at >= 0.0 and not _heavy_fired and _now() - _attack_down_at >= HEAVY_HOLD:
		_heavy_fired = true
		input_buffer.push(&"heavy")
	if _grace > 0.0:
		_grace -= delta
	machine.physics_update(delta)
	windstep.tick(delta,machine.current_name,movement.horizontal_speed()>1.)
	detector.facing = facing_vector()


func _process(delta: float) -> void:
	# grass push / occlusion follow the rendered (interpolated) body, every frame
	RenderingServer.global_shader_parameter_set(&"player_position", get_global_transform_interpolated().origin)
	if _flash > 0.0 and _body_mat:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		_body_mat.set_shader_parameter(&"hit_flash", _flash)
	# blink while invulnerable after a hit
	body_sprite.visible = not (_grace > 0.0 and not stats.is_dead() and int(_grace * 20.0) % 2 == 1)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _unhandled_input(event: InputEvent) -> void:
	# Touch screens also emit an emulated left click for every finger (needed for the
	# UI). It must not count as the "attack" mouse binding, or steering the joystick
	# would swing the weapon: on-screen buttons send real actions instead.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not input_enabled:
		if event.is_action_released("attack"):
			_attack_down_at = -1.0
		return
	if event.is_action_pressed("attack"):
		_attack_down_at = _now()
		_heavy_fired = false
		get_viewport().set_input_as_handled()
	elif event.is_action_released("attack"):
		if _attack_down_at >= 0.0 and not _heavy_fired:
			input_buffer.push(&"light")
		_attack_down_at = -1.0
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dodge"):
		input_buffer.push(&"dodge")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		if machine.current:
			machine.current.on_interact_pressed()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("use_item"):
		if machine.current is FishingState:
			(machine.current as FishingState).press()
		else:
			use_selected_item()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hotbar_next"):
		inventory.select_hotbar(inventory.selected_hotbar + 1)
	elif event.is_action_pressed("hotbar_prev"):
		inventory.select_hotbar(inventory.selected_hotbar - 1)
	else:
		for i in inventory.hotbar_size:
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				inventory.select_hotbar(i)
				get_viewport().set_input_as_handled()


func read_move_input() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Programmatic interaction entry point (touch button, tests, input).
func request_interact() -> void:
	if input_enabled and machine.current:
		machine.current.on_interact_pressed()


## Programmatic combat commands (tests, debug, touch fallbacks).
func request_attack(heavy := false) -> void:
	if input_enabled:
		input_buffer.push(&"heavy" if heavy else &"light")


func request_dodge() -> void:
	if input_enabled:
		input_buffer.push(&"dodge")


func try_begin_interaction() -> bool:
	var target := detector.focus
	if target == null:
		detector.refresh()
		target = detector.focus
	if target == null:
		return false
	if not target.can_interact(self):
		var reason := target.get_block_reason(self)
		if reason != "":
			notify_text(reason, true)
			Sound.play(&"ui_error")
		return true
	if not target.begin(self):
		return true
	if target.kind == Interactable.Kind.TIMED:
		machine.change(&"gather", {"target": target, "duration": target.get_duration(self)})
	else:
		machine.change(&"interact", {"target": target})
	return true


func face_point(p: Vector3) -> void:
	var to := p - global_position
	to.y = 0.0
	anim.face_screen(movement.to_screen(to))


func facing_vector() -> Vector3:
	var a := deg_to_rad(anim.direction * 45.0)
	var s := Vector2(cos(a), sin(a))
	var right := movement.camera_basis.x
	var fwd := -movement.camera_basis.z
	return (right * s.x - fwd * s.y).normalized()


func set_controls_enabled(on: bool) -> void:
	input_enabled = on
	if not on:
		_attack_down_at = -1.0
		input_buffer.clear()
		if machine.current_name in [&"gather", &"interact", &"dead", &"attack", &"dodge", &"hurt", &"use", &"rest",
				&"tool", &"fish", &"sit"]:
			return
		machine.change(&"disabled")
	elif machine.current_name == &"disabled":
		machine.change(&"idle")


func is_busy() -> bool:
	return machine.current_name in [&"gather", &"interact", &"attack", &"dodge", &"hurt", &"dead", &"use", &"rest",
		&"tool", &"fish", &"sit"]


func is_in_combat_action() -> bool:
	return machine.current_name in [&"attack", &"dodge", &"hurt"]


# ================================================================== tools
func has_tool(tool_type: StringName) -> bool:
	return best_tool(tool_type) != null


## Best working (not broken) tool of a type, equipped or carried.
func best_tool(tool_type: StringName) -> ItemDefinition:
	var best := inventory.best_tool(tool_type)
	var eq := equipment.get_item(&"main_hand")
	if eq and eq.tool_type == tool_type and not equipment.is_broken(&"main_hand") and (best == null
			or eq.tool_tier > best.tool_tier or (eq.tool_tier == best.tool_tier and eq.tool_efficiency >= best.tool_efficiency)):
		best = eq
	return best


## Uses up durability on the tool that best_tool() returned. No-op for tools
## without durability or when Settings.tool_durability is off.
func wear_tool(tool_type: StringName, amount := 1) -> void:
	if not Settings.tool_durability:
		return
	var tool := best_tool(tool_type)
	if tool == null or not tool.has_durability():
		return
	var eq := equipment.get_item(&"main_hand")
	if eq == tool and equipment.durability.has(&"main_hand"):
		if equipment.wear(&"main_hand", amount):
			_on_tool_broke(tool)
		return
	var slot := inventory.best_tool_slot(tool_type)
	var st := inventory.get_slot(slot)
	if st and st.durability > 0:
		st.durability = maxi(st.durability - amount, 0)
		inventory.slot_changed.emit(slot)
		if st.durability == 0:
			_on_tool_broke(st.item)


func _on_tool_broke(item: ItemDefinition) -> void:
	notify_text("Your %s broke! Repair it at a workbench." % item.display_name, true, item.icon)
	Sound.play(&"ui_error")
	tool_broken.emit(item)


# ================================================================== combat
func next_combo_attack(step: int) -> AttackDefinition:
	var w := equipment.weapon()
	if w == null:
		return _unarmed_combo[step] if step < _unarmed_combo.size() else null
	if step >= w.light_combo.size():
		return null
	return w.light_combo[step]


func heavy_attack_def() -> AttackDefinition:
	var w := equipment.weapon()
	if w == null:
		return _unarmed_heavy
	return w.heavy_attack if w.heavy_attack else w.attack_for(w.light_combo.size() - 1)


func _stamina_cost(a: AttackDefinition) -> float:
	var w := equipment.weapon()
	return a.stamina_cost * (w.stamina_multiplier if w else 1.0)


## Starts an attack (checks stamina). Returns false when it could not start.
func start_attack(a: AttackDefinition, step: int, heavy: bool) -> bool:
	if a == null or stats.is_dead():
		return false
	if not stats.spend_stamina(_stamina_cost(a)):
		_too_tired()
		return false
	machine.change(&"attack", {"attack": a, "step": step, "heavy": heavy})
	return true


func start_heavy() -> bool:
	return start_attack(heavy_attack_def(), 0, true)


func try_dodge() -> bool:
	if stats.is_dead():
		return false
	if not stats.spend_stamina(20.0):
		_too_tired()
		return false
	var input := read_move_input()
	var dir := movement.world_direction(input) if input.length() > 0.2 else facing_vector()
	machine.change(&"dodge", {"dir": dir})
	return true


func _too_tired() -> void:
	notify_text("Too tired!", true)
	Sound.play(&"ui_error", 0.8)
	stats.stamina_changed.emit(stats.stamina, stats.max_stamina)  # HUD flashes the bar


## Before a swing: face the input direction, or softly snap to the closest enemy in
## front (small aim assist that makes touch combat comfortable).
func aim_for_attack(reach: float) -> void:
	var input := read_move_input()
	if input.length() > 0.3:
		anim.face_screen(input)
	var fwd := facing_vector()
	var best: Node3D = null
	var best_score := INF
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node3D
		if en == null or (en.has_method("is_dead") and en.call("is_dead")):
			continue
		var to := en.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > reach + 1.2 or d < 0.01:
			continue
		var ang := rad_to_deg(fwd.angle_to(to / d))
		if ang > 70.0:
			continue
		var score := d + ang * 0.02
		if score < best_score:
			best_score = score
			best = en
	if best:
		face_point(best.global_position)


func build_hit(a: AttackDefinition, hb: Hurtbox) -> HitInfo:
	var w := equipment.weapon()
	var dmg := w.damage if w else UNARMED_DAMAGE
	var target_def := 0.0
	if hb.receiver and hb.receiver.get("stats") is CharacterStats:
		target_def = (hb.receiver.get("stats") as CharacterStats).defense
	var r := DamageCalculator.compute(a, dmg, stats.attack, stats.crit_chance, target_def, randf())
	var info := HitInfo.new()
	info.attacker = self
	info.attack = a
	info.amount = r.amount
	info.crit = r.crit
	info.position = hb.centre()
	info.direction = (hb.global_position - global_position) * Vector3(1, 0, 1)
	info.direction = info.direction.normalized() if info.direction.length() > 0.01 else facing_vector()
	info.knockback = info.direction * a.knockback
	info.swing_id = hitbox.swing_id
	return info


func on_attack_landed(a: AttackDefinition, info: HitInfo) -> void:
	var w := equipment.get_item(&"main_hand")
	if w and w.has_durability() and Settings.tool_durability and equipment.wear(&"main_hand", 1):
		_on_tool_broke(w)
	CombatFeel.hitstop(a.hitstop * (1.3 if info.crit else 1.0))
	CombatFeel.shake(info.direction, a.shake * (1.4 if info.crit else 1.0))
	CombatFeel.spark(info.position)
	Sound.play_at(a.impact_sfx, info.position)


## Called by our Hurtbox. Returns true when the hit landed.
func receive_hit(hit: HitInfo) -> bool:
	if stats.is_dead() or stats.invulnerable or _grace > 0.0:
		return false
	var taken := stats.take_damage(hit.amount, hit.crit)
	if taken <= 0.0:
		return false
	_grace = HIT_GRACE
	_flash = 1.0
	hit_taken.emit(taken)
	CombatFeel.damage_number(global_position + Vector3(0, 1.4, 0), taken, hit.crit, Color(1.0, 0.45, 0.4))
	CombatFeel.shake(hit.direction, 0.45)
	CombatFeel.hitstop(0.05)
	Sound.play_at(&"player_hurt", global_position)
	if machine.current_name == &"gather" or machine.current_name == &"interact":
		var st := machine.current
		if st.get("target") is Interactable and is_instance_valid(st.get("target")):
			(st.get("target") as Interactable).cancel(self)
	if not stats.is_dead():
		machine.change(&"hurt", {"knockback": hit.knockback})
	return true


func _on_died() -> void:
	machine.change(&"dead")
	CombatFeel.clear_hitstop()
	died.emit()


func respawn(at: Vector3, health_fraction := 1.0) -> void:
	global_position = at
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	stats.revive(health_fraction)
	_grace = 1.5
	anim.direction = 2
	machine.change(&"idle")
	respawned.emit()


func is_dead() -> bool:
	return stats.is_dead()


## True if a living, aggressive enemy is within `radius` metres.
func threat_nearby(radius: float) -> bool:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var en := e as Node3D
		if en and en.global_position.distance_to(global_position) < radius and en.has_method("is_threatening") \
				and en.call("is_threatening"):
			return true
	return false


func dust_puff(amount: int) -> void:
	var g := get_node_or_null("GroundFX")
	if g and g.has_method("puff"):
		g.call("puff", amount)
	else:
		Effects.burst(self, global_position + Vector3(0, 0.1, 0), Color(0.62, 0.55, 0.42), amount)


# ================================================================== weapon visuals
## Picks the palette for the weapon that the given animation shows.
func set_weapon_visual_for(anim_name: StringName) -> void:
	var item: ItemDefinition = null
	match anim_name:
		&"chop":
			item = best_tool(&"axe")
		&"mine":
			item = best_tool(&"pickaxe")
		_:
			item = equipment.weapon()
	_apply_palette(item)


func _refresh_weapon_palette() -> void:
	_apply_palette(equipment.weapon() if equipment else null)


func _apply_palette(item: ItemDefinition) -> void:
	if _body_mat == null or item == _current_palette:
		return
	_current_palette = item
	var w := item as WeaponDefinition
	var pal: PackedColorArray = w.palette if w and w.palette.size() == 12 else PackedColorArray(WeaponPalettes.DEFAULT)
	_body_mat.set_shader_parameter(&"use_weapon_palette", true)
	_body_mat.set_shader_parameter(&"weapon_palette", pal)


# ================================================================== items
func use_selected_item() -> void:
	var stack := inventory.selected_stack()
	if stack == null or is_busy():
		return
	var item := stack.item
	var slot := inventory.hotbar[inventory.selected_hotbar]
	if stack.is_broken():
		notify_text("Your %s is broken. Repair it at a workbench." % item.display_name, true)
		Sound.play(&"ui_error")
		return
	if item.is_seed() or item.tool_type in [&"hoe", &"watering_can", &"fishing_rod", &"hammer"]:
		tool_use_requested.emit(item, slot)
		return
	if item.is_consumable():
		if item.restores_health > 0.0 and stats.health >= stats.max_health and item.restores_stamina <= 0.0 \
				and item.restores_hunger <= 0.0 and item.buff == null:
			notify_text("Already at full health", true)
			return
		machine.change(&"use", {"slot": slot, "item": item})
	elif item.is_placeable():
		place_requested.emit(item, global_position + facing_vector() * 1.3)
	elif item.is_equippable():
		var idx := inventory.hotbar[inventory.selected_hotbar]
		var reason := equipment.equip_from_inventory(idx)
		if reason != "":
			notify_text(reason, true)
			Sound.play(&"ui_error")
		else:
			notify_text("Equipped %s" % item.display_name, false, item.icon)
			Sound.play(&"craft", 1.3)


## Applies a consumable from a bag slot exactly once (UseItemState calls this).
func apply_consumable(slot: int, item: ItemDefinition) -> void:
	var s := inventory.get_slot(slot)
	if s == null or s.item != item:
		return  # the stack moved or was used up meanwhile: no effect, no loss
	if not inventory.remove_from_slot(slot, 1):
		return
	stats.heal(item.restores_health)
	stats.restore_stamina(item.restores_stamina)
	if item.restores_health > 0.0:
		CombatFeel.text_popup(global_position + Vector3(0, 1.5, 0), "+%d" % int(item.restores_health))
	if item.restores_hunger > 0.0 and survival:
		survival.eat(item.restores_hunger)
	if item.buff and buffs:
		var why := buffs.apply(item.buff)
		if why == "":
			CombatFeel.text_popup(global_position + Vector3(0, 1.8, 0), item.buff.display_name, item.buff.color)
		else:
			notify_text(why, true)
	notify_text("%s %s" % ["Ate" if item.has_tag(&"food") else "Used", item.display_name], false, item.icon)
	Sound.play(&"pickup", 0.8)


func on_item_picked_up(_item: ItemDefinition, _qty: int) -> void:
	pass


func notify_text(text: String, warning := false, icon: Texture2D = null) -> void:
	notification_requested.emit(text, icon, warning)


# ---------------------------------------------------------------- persistence
func to_dict() -> Dictionary:
	var p := global_position
	var d := {"position": [p.x, p.y, p.z], "facing": anim.direction, "stats": stats.to_dict(),
		"progression": progression.to_dict(), "equipment": equipment.to_dict(),
		"survival": survival.to_dict(), "buffs": buffs.to_dict()}
	if checkpoint != Vector3.INF:
		d["checkpoint"] = [checkpoint.x, checkpoint.y, checkpoint.z]
	return d


func load_dict(d: Dictionary) -> void:
	windstep.clear()
	var p: Array = d.get("position", [0, 0, 0])
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	anim.direction = clampi(int(d.get("facing", 2)), 0, 7)
	anim.play(&"idle", true)
	progression.load_dict(d.get("progression", {}))
	equipment.load_dict(d.get("equipment", {}), Registry.item_resolver())
	stats.load_dict(d.get("stats", {}))
	survival.load_dict(d.get("survival", {}) if d.get("survival") is Dictionary else {})
	buffs.load_list(d.get("buffs", []) if d.get("buffs") is Array else [])
	var cp: Variant = d.get("checkpoint")
	checkpoint = Vector3(float(cp[0]), float(cp[1]), float(cp[2])) if cp is Array and cp.size() == 3 else Vector3.INF
	_grace = 0.0
	_flash = 0.0
	input_buffer.clear()
	machine.change(&"idle")
