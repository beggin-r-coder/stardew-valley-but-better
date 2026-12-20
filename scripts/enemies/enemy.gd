class_name Enemy
extends CharacterBody3D
## Base enemy: a data-driven (EnemyDefinition) state machine.
##
##   Idle -> Wander -> (sees player) Alert -> Chase -> Prepare (telegraph) -> Attack
##   -> Recover -> Chase ...   Hurt interrupts Prepare; Return when the player leaves
##   the territory; Dead is final.
##
## Archetypes (SlimeEnemy, BoarEnemy, SpiritEnemy) override the attack hooks only.
##
## Performance: decisions ("think": sight raycast, path target) run on a staggered
## timer whose interval grows with distance to the player (AI LOD); far enemies that
## are idle stop moving entirely. Movement follows a baked NavigationMesh when the
## region has one, otherwise steers directly with wall sliding.

signal defeated(enemy: Enemy)

enum State { IDLE, WANDER, ALERT, CHASE, PREPARE, ATTACK, RECOVER, HURT, RETURN, DEAD }
const STATE_NAMES := ["Idle", "Wander", "Alert", "Chase", "Prepare", "Attack", "Recover", "Hurt", "Return", "Dead"]
const SPRITE_SHADER := preload("res://assets/shaders/pixel_sprite.gdshader")
const SHADOW_SHADER := preload("res://assets/shaders/blob_shadow.gdshader")
const BAR_SHADER := preload("res://assets/shaders/hp_bar.gdshader")
const GRAVITY := 22.0
const LOD_NEAR := 16.0
const LOD_MID := 32.0
const LOD_SLEEP := 45.0

## One blob-shadow material shared by every enemy.
static var _shadow_mat: ShaderMaterial

## Shows state labels and navigation paths (debug panel toggle).
static var debug_draw := false

var def: EnemyDefinition
var stats: CharacterStats
var anim: AnimationController
var sprite: Sprite3D
var visual: Node3D
var hurtbox: Hurtbox
var hitbox: Hitbox
var nav: NavigationAgent3D
var telegraph: Telegraph
var state := State.IDLE
var state_t := 0.0
var home := Vector3.ZERO
var territory := 12.0
var difficulty := 1.0
var target: Player
var lod := 0

var _think_t := 0.0
var _cooldown := 0.0
var _knock := Vector3.ZERO
var _desired := Vector3.ZERO
var _goal := Vector3.ZERO
var _attack_dir := Vector3.FORWARD
var _attack_point := Vector3.ZERO
var _mat: ShaderMaterial
var _flash := 0.0
var _rng := RandomNumberGenerator.new()
var _sees := false
var _lost_t := 0.0
var _dist := INF
var _bar: MeshInstance3D
var _bar_show := 0.0
var _label: Label3D
var _idle_wait := 2.0
var _rewarded := false
var _use_nav := false
## Physics-rate budget (see _physics_process): ticks skipped at range, the
## delta they carry over, and the cached result of the obstacle probes.
var _slow_dt := 0.0
var _probe_n := 0
var _probe_dir := Vector3.ZERO
## One snapshot of the "enemies" group per physics tick, shared by all.
static var _crowd: Array[Node] = []
static var _crowd_frame := -1
## Steer directly (no navmesh), e.g. in the mine which has no baked navigation.
var force_direct := false
## Set on split offspring so they never split again.
var offspring := false
var _summoned_at := 0
const CHILL := preload("res://data/buffs/chilled.tres")


## Call before adding to the tree.
func setup(p_def: EnemyDefinition, p_home: Vector3, p_territory: float, p_difficulty := 1.0) -> void:
	def = p_def
	home = p_home
	territory = p_territory
	difficulty = p_difficulty


func _ready() -> void:
	_rng.randomize()
	add_to_group(&"enemies")
	collision_layer = 64  # layer 7 enemy_body
	collision_mask = 1
	floor_snap_length = 0.4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = def.body_radius
	cap.height = maxf(def.hurtbox_height, def.body_radius * 2.0 + 0.05)
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	stats = CharacterStats.new()
	stats.name = "Stats"
	stats.base_max_health = def.max_health * difficulty
	stats.base_attack = def.attack * (0.75 + 0.25 * difficulty)
	stats.base_defense = def.defense
	stats.base_crit_chance = 0.0
	add_child(stats)
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	sprite = Sprite3D.new()
	_mat = ShaderMaterial.new()
	_mat.shader = SPRITE_SHADER
	_mat.set_shader_parameter(&"tint",def.coat)
	_mat.set_shader_parameter(&"alpha_cut", 0.5)
	_mat.set_shader_parameter(&"light_wrap", 0.65)
	_mat.set_shader_parameter(&"ambient_boost", 0.25)
	sprite.material_override = _mat
	visual.add_child(sprite)
	_apply_shadow_quality()
	Settings.changed.connect(_apply_shadow_quality)
	var shadow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = def.shadow_size
	q.orientation = PlaneMesh.FACE_Y
	shadow.mesh = q
	if _shadow_mat == null:
		_shadow_mat = ShaderMaterial.new()
		_shadow_mat.shader = SHADOW_SHADER
		_shadow_mat.render_priority = -1
	shadow.material_override = _shadow_mat
	shadow.position.y = 0.03
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(shadow)
	anim = AnimationController.new()
	anim.name = "Anim"
	anim.sprite = sprite
	anim.manifest_path = def.sprite_manifest
	add_child(anim)
	hurtbox = Hurtbox.new()
	hurtbox.team = &"enemy"
	hurtbox.radius = def.hurtbox_radius
	hurtbox.height = def.hurtbox_height
	hurtbox.receiver = self
	add_child(hurtbox)
	hitbox = Hitbox.new()
	hitbox.team = &"enemy"
	add_child(hitbox)
	nav = NavigationAgent3D.new()
	nav.path_desired_distance = 0.6
	nav.target_desired_distance = 0.7
	nav.radius = def.body_radius
	nav.path_max_distance = 3.0
	add_child(nav)
	telegraph = Telegraph.new()
	add_child(telegraph)
	_bar = MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(0.5, 0.0833)
	_bar.mesh = bq
	var bm := ShaderMaterial.new()
	bm.shader = BAR_SHADER
	_bar.material_override = bm
	_bar.position.y = def.health_bar_height
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.visible = false
	add_child(_bar)
	visual.scale = Vector3.ONE * def.size
	if def.boss:
		# Bosses fight in dim halls: keep the silhouette readable.
		_mat.set_shader_parameter(&"ambient_boost", 0.8)
		_mat.set_shader_parameter(&"emission_energy", 0.45)
	_bar.position.y = def.health_bar_height * def.size
	if has_trait("glow"):
		var glow := OmniLight3D.new()
		glow.light_color = def.coat.lerp(Color.WHITE, 0.25)
		glow.light_energy = 0.9
		glow.omni_range = 3.2
		glow.shadow_enabled = false
		glow.position.y = 0.6 * def.size
		visual.add_child(glow)
	_think_t = _rng.randf() * maxf(def.think_interval, 0.05)  # stagger thinking across enemies
	_idle_wait = _rng.randf_range(0.5, 2.5)
	_on_spawned()


func _on_spawned() -> void:
	pass


func has_trait(t: String) -> bool:
	return def != null and t in def.traits


## Called for every hit this enemy lands, after the target accepted it.
func _on_hit_landed(hb: Hurtbox) -> void:
	if has_trait("chill") and hb.receiver is Player:
		var p := hb.receiver as Player
		if p.buffs and p.buffs.apply(CHILL) == "":
			CombatFeel.text_popup(p.global_position + Vector3(0, 1.6, 0), "Chilled", Color(0.62, 0.9, 1.0))


## The blob shadow always grounds the enemy; a real sprite shadow costs one extra
## shadow-pass draw per enemy, so it is only cast on High and Ultra.
func _apply_shadow_quality() -> void:
	if sprite:
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if Settings.quality >= Settings.Quality.HIGH \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ================================================================== queries
func is_dead() -> bool:
	return state == State.DEAD


func is_threatening() -> bool:
	return state in [State.ALERT, State.CHASE, State.PREPARE, State.ATTACK, State.RECOVER, State.HURT]


func state_name() -> String:
	return STATE_NAMES[state]


func _player() -> Player:
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as Player
	return target


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func dir_to(p: Vector3) -> Vector3:
	var d := _flat(p - global_position)
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.FORWARD


## Clear line from our eyes to a point (trees, rocks, walls block it).
func has_los(p: Vector3) -> bool:
	var from := global_position + Vector3(0, 0.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, p + Vector3(0, 0.5, 0), 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ================================================================== frame
func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		_dead_update(delta)
		return
	var p := _player()
	_dist = global_position.distance_to(p.global_position) if p else INF
	lod = 0 if _dist < LOD_NEAR else (1 if _dist < LOD_MID else 2)
	if lod == 2 and _dist > LOD_SLEEP and state in [State.IDLE, State.WANDER, State.RETURN]:
		# asleep: nothing moves, one cheap check per second
		_think_t -= delta
		if _think_t <= 0.0:
			_think_t = 1.0
		return
	# Beyond LOD_NEAR, outside the moments that need frame accuracy, update at
	# half rate with the skipped time carried over (alternate enemies on
	# alternate ticks, so the cost is spread evenly).
	# The skipped tick still glides on the last velocity, so interpolated
	# motion stays even; collisions and AI catch up on the next tick.
	var step := delta
	if lod >= 1 and state in [State.IDLE, State.WANDER, State.RETURN, State.CHASE, State.ALERT]:
		if (Engine.get_physics_frames() + get_instance_id()) % 2 == 0:
			_slow_dt += delta
			if is_on_floor():
				global_position += Vector3(velocity.x, 0.0, velocity.z) * delta
			_update_visuals(delta)
			return
		delta += _slow_dt
	_slow_dt = 0.0
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = def.think_interval if lod == 0 else (0.4 if lod == 1 else 1.0)
		_think(p)
	state_t += delta
	_cooldown -= delta
	_update_state(delta, p)
	stats.tick(delta)
	_move(step)
	_update_visuals(delta)


func _think(p: Player) -> void:
	_sees = false
	if p == null or p.is_dead():
		return
	if _dist <= def.detect_radius * (1.5 if is_threatening() else 1.0):
		_sees = has_los(p.global_position)
	if state in [State.CHASE, State.RETURN, State.WANDER] and _use_nav:
		nav.target_position = _goal


func set_state(s: State) -> void:
	if state == State.PREPARE and s != State.ATTACK:
		telegraph.hide_shape()
	state = s
	state_t = 0.0
	match s:
		State.IDLE:
			_idle_wait = _rng.randf_range(1.2, 3.5)
			_play(&"idle")
		State.WANDER:
			var a := _rng.randf() * TAU
			_set_goal(home + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.0, def.wander_radius))
			_play_move(false)
		State.ALERT:
			if target:
				_face(target.global_position)
			_play(&"idle")
			CombatFeel.text_popup(global_position + Vector3(0, def.health_bar_height + 0.25, 0), "!", Color(1.0, 0.85, 0.3))
			_on_alert()
		State.CHASE:
			_play_move(true)
		State.PREPARE:
			_desired = Vector3.ZERO
			_begin_prepare()
		State.ATTACK:
			telegraph.hide_shape()
			hitbox.begin_swing()
			_begin_attack()
		State.RECOVER:
			_play_recover()
		State.HURT:
			_play(&"hurt", true)
		State.RETURN:
			_set_goal(home)
			_play_move(false)


func _update_state(delta: float, p: Player) -> void:
	var player_ok := p != null and not p.is_dead()
	var player_in_territory := player_ok and _flat(p.global_position - home).length() <= territory + 2.0
	match state:
		State.IDLE:
			_desired = Vector3.ZERO
			if _sees and player_in_territory:
				set_state(State.ALERT)
			elif state_t > _idle_wait:
				set_state(State.WANDER)
		State.WANDER:
			_steer(_goal, def.move_speed)
			if _sees and player_in_territory:
				set_state(State.ALERT)
			elif _flat(_goal - global_position).length() < 0.6 or state_t > 6.0:
				set_state(State.IDLE)
		State.ALERT:
			_desired = Vector3.ZERO
			if state_t > 0.45:
				set_state(State.CHASE)
		State.CHASE:
			if not player_ok or not player_in_territory or _flat(global_position - home).length() > territory + 3.0:
				set_state(State.RETURN)
				return
			_lost_t = 0.0 if _sees else _lost_t + delta
			if _lost_t > 4.0:
				set_state(State.RETURN)
				return
			_chase(delta, p)
			if _cooldown <= 0.0 and _wants_attack(p) and _sees:
				set_state(State.PREPARE)
		State.PREPARE:
			_desired = Vector3.ZERO
			telegraph.set_progress(state_t / maxf(def.telegraph_time, 0.05))
			_prepare_update(delta, p)
			if state_t >= def.telegraph_time:
				set_state(State.ATTACK)
		State.ATTACK:
			if _attack_update(delta, p):
				set_state(State.RECOVER)
		State.RECOVER:
			_desired = Vector3.ZERO
			if state_t >= _recover_time():
				_cooldown = _next_cooldown()
				set_state(State.CHASE if player_ok else State.RETURN)
		State.HURT:
			_desired = Vector3.ZERO
			if state_t >= 0.28:
				set_state(State.CHASE if player_ok else State.RETURN)
		State.RETURN:
			_steer(home, def.move_speed * 1.25)
			stats.heal(stats.max_health * 0.25 * delta)
			if _flat(home - global_position).length() < 1.2 or state_t > 12.0:
				set_state(State.IDLE)


func _move(delta: float) -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.lerp(_desired, 1.0 - exp(-10.0 * delta))
	hv += _knock
	_knock = _knock.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
	if is_on_floor() and hv.length_squared() < 0.0004 and _desired == Vector3.ZERO:
		# Resting on the ground: nothing to slide.
		velocity = Vector3.ZERO
		return
	var vy := -0.5 if is_on_floor() else maxf(velocity.y - GRAVITY * delta, -30.0)
	velocity = Vector3(hv.x, vy, hv.z)
	move_and_slide()
	velocity -= Vector3(_knock.x, 0, _knock.z)  # knockback is an offset, not momentum


## Moves toward a point: path following when a navmesh exists, else direct steering.
func _steer(point: Vector3, speed: float) -> void:
	_goal = point
	var dir := dir_to(point)
	if _use_nav and not nav.is_navigation_finished():
		var nxt := nav.get_next_path_position()
		var d := _flat(nxt - global_position)
		if d.length() > 0.05:
			dir = d.normalized()
	if force_direct and dir.length_squared()>0.01:
		# Short collision probes include live construction and cave walls.
		# Probing every fourth update is enough at walking speed; between
		# probes the last detour is kept.
		_probe_n += 1
		if _probe_n % 4 == 1:
			_probe_dir = Vector3.ZERO
			var start := global_position+Vector3.UP*0.55
			var query := PhysicsRayQueryParameters3D.create(start,start+dir*1.35,1,[get_rid()])
			var space := get_world_3d().direct_space_state
			if not space.intersect_ray(query).is_empty():
				for angle in [0.79,-0.79,1.45,-1.45]:
					var side := dir.rotated(Vector3.UP,angle)
					query.to = start+side*1.35
					if space.intersect_ray(query).is_empty():
						_probe_dir = side
						break
		if _probe_dir != Vector3.ZERO:
			dir = _probe_dir
	dir += _separation()
	_desired = dir.normalized() * speed * stats.speed if dir.length() > 0.01 else Vector3.ZERO
	if _desired.length() > 0.2:
		anim.set_facing_screen(_to_screen(_desired))


func _set_goal(p: Vector3) -> void:
	_goal = p
	_use_nav = not force_direct and NavigationServer3D.map_get_iteration_id(nav.get_navigation_map()) > 0 \
		and not NavigationServer3D.map_get_regions(nav.get_navigation_map()).is_empty()
	if _use_nav:
		nav.target_position = p


## Keeps enemies from stacking on each other and on the player.
func _separation() -> Vector3:
	var push := Vector3.ZERO
	var tick := Engine.get_physics_frames()
	if tick != _crowd_frame:
		_crowd_frame = tick
		_crowd = get_tree().get_nodes_in_group(&"enemies")
	var here := global_position
	for e in _crowd:
		var o := e as Node3D
		if o == self or o == null or not is_instance_valid(o):
			continue
		var q := o.global_position
		if absf(q.x - here.x) > 1.0 or absf(q.z - here.z) > 1.0:
			continue
		var d := _flat(global_position - o.global_position)
		var l := d.length()
		if l < 1.0 and l > 0.001:
			push += d / l * (1.0 - l) * 1.2
	if target and is_instance_valid(target):
		var dp := _flat(global_position - target.global_position)
		var lp := dp.length()
		if lp < 0.7 and lp > 0.001:
			push += dp / lp * (0.7 - lp) * 3.0
	return push


func _to_screen(v: Vector3) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2(v.x, v.z)
	var r := cam.global_basis.x
	var f := -cam.global_basis.z
	f.y = 0.0
	return Vector2(v.dot(r), -v.dot(f.normalized()))


func _face(p: Vector3) -> void:
	anim.face_screen(_to_screen(dir_to(p)))


func _update_visuals(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		visual.rotation.y = cam.global_rotation.y
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 7.0, 0.0)
		_mat.set_shader_parameter(&"hit_flash", _flash)
	if _bar_show > 0.0:
		_bar_show -= delta
		_bar.visible = true
		_bar.set_instance_shader_parameter(&"fill", stats.health / stats.max_health)
		_bar.set_instance_shader_parameter(&"alpha", clampf(_bar_show, 0.0, 1.0))
	elif _bar.visible:
		_bar.visible = false
	if debug_draw:
		if _label == null:
			_label = Label3D.new()
			_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_label.no_depth_test = true
			_label.pixel_size = 0.006
			_label.font_size = 24
			_label.position.y = def.health_bar_height + 0.3
			add_child(_label)
		_label.text = "%s %d/%d lod%d" % [state_name(), int(stats.health), int(stats.max_health), lod]
		nav.debug_enabled = true
	elif _label:
		_label.queue_free()
		_label = null
		nav.debug_enabled = false


func _play(a: StringName, restart := false) -> void:
	if anim.library and anim.library.has_animation(a):
		anim.play(a, restart)


func _play_move(fast: bool) -> void:
	_play(&"move" if anim.library and anim.library.has_animation(&"move") else &"walk")
	anim.speed_scale = 1.3 if fast else 1.0


func _play_recover() -> void:
	_play(&"recover" if anim.library and anim.library.has_animation(&"recover") else &"idle", true)


# ================================================================== archetype hooks
func _on_alert() -> void:
	pass


func _chase(_delta: float, p: Player) -> void:
	_steer(p.global_position, def.chase_speed)


func _wants_attack(p: Player) -> bool:
	return _dist <= def.attack_trigger_range and p != null


func _recover_time() -> float:
	return def.recover_time


## Default: committed lunge in the direction locked at the start of the windup.
func _begin_prepare() -> void:
	_attack_dir = dir_to(target.global_position) if target else Vector3.FORWARD
	anim.face_screen(_to_screen(_attack_dir))
	_play(&"windup", true)
	var a := def.attack_def
	telegraph.show_shape(Telegraph.Shape.RECT, global_position, Vector2(0.9, a.attack_range + a.lunge), _attack_dir)


func _prepare_update(_delta: float, _p: Player) -> void:
	pass


func _begin_attack() -> void:
	_play(&"attack", true)
	Sound.play_at(def.attack_def.sfx, global_position)


## Returns true when the attack is over.
func _attack_update(_delta: float, _p: Player) -> bool:
	var a := def.attack_def
	if state_t < a.active:
		_desired = _attack_dir * a.lunge / maxf(a.active, 0.05) * 1.5
		_sweep(a, _attack_dir)
	else:
		_desired = Vector3.ZERO
	return state_t >= a.active + 0.12


func _sweep(a: AttackDefinition, fwd: Vector3) -> void:
	for hb in hitbox.sweep(a, fwd):
		var info := build_hit(a, hb)
		if hb.deliver(info):
			Sound.play_at(a.impact_sfx, info.position)
			_on_hit_landed(hb)


func build_hit(a: AttackDefinition, hb: Hurtbox) -> HitInfo:
	var def_val := 0.0
	if hb.receiver and hb.receiver.get("stats") is CharacterStats:
		def_val = (hb.receiver.get("stats") as CharacterStats).defense
	# zone difficulty scales the move's flat damage (1.2 = +20 %)
	var r := DamageCalculator.compute(a, 0.0, stats.attack + a.base_damage * (difficulty - 1.0), 0.0, def_val, 1.0)
	var info := HitInfo.new()
	info.attacker = self
	info.attack = a
	info.amount = r.amount
	info.position = hb.centre()
	info.direction = dir_to(hb.global_position)
	info.knockback = info.direction * a.knockback
	info.swing_id = hitbox.swing_id
	return info


# ================================================================== damage
func receive_hit(hit: HitInfo) -> bool:
	if state == State.DEAD:
		return false
	if has_trait("shell") and state not in [State.RECOVER, State.HURT]:
		# Shut tight: most of the blow glances off. Strike after it lunges.
		hit.amount *= 0.3
		CombatFeel.spark(global_position + Vector3(0, 0.5 * def.size, 0))
		CombatFeel.text_popup(global_position + Vector3(0, def.health_bar_height * def.size + 0.4, 0), "Clink", Color(0.8, 0.9, 1.0))
		Sound.play_at(&"stone", global_position, 1.5)
	var taken := stats.take_damage(hit.amount, hit.crit)
	if taken <= 0.0:
		return false
	_flash = 1.0
	_bar_show = 4.0
	CombatFeel.damage_number(global_position + Vector3(0, def.health_bar_height + 0.15, 0), taken, hit.crit)
	_knock = hit.knockback / maxf(def.mass, 0.1)
	if hit.attacker is Player:
		target = hit.attacker as Player
	if stats.is_dead():
		_die(hit.attacker)
		return true
	if has_trait("summon"):
		var stage := int(floor((1.0 - stats.health / maxf(stats.max_health, 1.0)) * 3.0))
		if stage > _summoned_at and _summoned_at < 2:
			_summoned_at = mini(stage, 2)
			_summon()
	var armored := def.super_armor_when_attacking and state == State.ATTACK
	if state == State.PREPARE or (hit.attack and hit.attack.staggers and not armored):
		set_state(State.HURT)
	elif state in [State.IDLE, State.WANDER, State.RETURN, State.ALERT]:
		set_state(State.CHASE)
	return true


func _die(killer: Node) -> void:
	set_state(State.DEAD)
	telegraph.hide_shape()
	hurtbox.enabled = false
	collision_layer = 0
	_desired = Vector3.ZERO
	_bar.visible = false
	remove_from_group(&"enemies")
	if has_trait("split") and not offspring:
		_split()
	_play(&"death", true)
	Sound.play_at(&"defeat", global_position)
	CombatFeel.ring(global_position + Vector3(0, 0.4, 0))
	if not _rewarded:
		_rewarded = true
		_grant_rewards(killer as Player)
		GameEvents.enemy(def.id, killer is Player, global_position)
	defeated.emit(self)


## Two smaller copies burst out where this one fell.
func _split() -> void:
	var small := def.duplicate() as EnemyDefinition
	small.max_health = def.max_health * 0.4
	small.size = def.size * 0.68
	small.xp = maxi(1, int(def.xp * 0.25))
	small.loot = null
	small.hurtbox_radius = def.hurtbox_radius * 0.75
	small.body_radius = def.body_radius * 0.75
	for side in [-1.0, 1.0]:
		var e: Enemy = get_script().new()
		e.setup(small, global_position, 6.0, difficulty)
		e.offspring = true
		e.force_direct = force_direct
		for g in [&"mine_enemies", &"vault_enemies"]:
			if is_in_group(g): e.add_to_group(g)
		get_parent().add_child(e)
		e.global_position = global_position + Vector3(side * 0.6, 0.2, 0)
		e.target = target
		e.set_state.call_deferred(State.CHASE)
	CombatFeel.text_popup(global_position + Vector3(0, 1.0, 0), "Split!", Color(0.72, 0.94, 0.47))


## Calls allies (summon trait). Uses the archetype script of each ally.
func _summon() -> void:
	var ids := def.summons if not def.summons.is_empty() else PackedStringArray(["corrupted_spirit"])
	for i in 2:
		var d := load("res://data/enemies/%s.tres" % ids[i % ids.size()]) as EnemyDefinition
		if d == null: continue
		var e: Enemy = EncounterZone.ARCHETYPE_SCRIPTS[d.archetype].new()
		var a := _rng.randf() * TAU
		var at := global_position + Vector3(cos(a), 0, sin(a)) * 3.0
		e.setup(d, at, 9.0, difficulty * 0.8)
		e.force_direct = true
		for g in [&"mine_enemies", &"vault_enemies"]:
			if is_in_group(g): e.add_to_group(g)
		get_parent().add_child(e)
		e.global_position = at + Vector3.UP * 0.3
		e.target = target
		e.set_state.call_deferred(State.CHASE)
		CombatFeel.ring(at + Vector3(0, 0.3, 0))
	Sound.play_at(&"enemy_attack", global_position, 0.6)
	CombatFeel.shake(Vector3.ZERO, 0.3)


## Seconds before the next attack may start.
func _next_cooldown() -> float:
	return def.attack_cooldown * _rng.randf_range(0.85, 1.25)


func _grant_rewards(p: Player) -> void:
	if p == null:
		return
	var first := not p.progression.has_claimed("first_kill_%s" % def.id)
	var ctx := {"night": _is_night(), "level": p.progression.level, "first_kill": first}
	if def.loot:
		var parent := get_tree().current_scene
		for e in def.loot.roll(_rng, ctx):
			WorldDrop.spawn(parent, e[0], e[1], global_position, _rng)
	var xp := p.progression.add_repeatable_xp(int(round(def.xp * difficulty)), "kill_%s" % def.id, "defeat")
	if first:
		p.progression.add_once_xp(0, "first_kill_%s" % def.id)
	if xp > 0:
		CombatFeel.text_popup(global_position + Vector3(0, def.health_bar_height + 0.5, 0), "+%d XP" % xp, Color(0.7, 0.9, 1.0))


func _is_night() -> bool:
	var wt := get_tree().get_first_node_in_group(&"world_time")
	return wt != null and wt.has_method("is_night") and bool(wt.call("is_night"))


func _dead_update(delta: float) -> void:
	state_t += delta
	_knock = _knock.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
	velocity = Vector3(_knock.x, -0.5 if is_on_floor() else velocity.y - GRAVITY * delta, _knock.z)
	move_and_slide()
	_update_visuals(delta)
	if state_t > 1.4:
		# classic retro exit: blink faster and faster, then vanish
		visual.visible = int(state_t * (10.0 + state_t * 12.0)) % 2 == 0
		if state_t > 2.1:
			queue_free()
