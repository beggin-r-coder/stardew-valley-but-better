class_name Butterflies
extends Node3D
## Daytime butterflies drifting around the camera focus. A handful of billboard
## quads with a tiny procedural pixel-art wing texture (two colourways); each one
## flaps by squashing its X scale and wanders between random points near flowers'
## height. Count = MAX * Settings.ambient_life * particle quality, none at night.
## They flee (speed up and climb) when the player runs past.
## Rendering: one MultiMesh per colourway, so at most 3 draw calls for all of them.

const MAX := 10
const RADIUS := 11.0

@export var follow: Node3D

var _bugs: Array[Dictionary] = []
var _night := 0.0
var _still := 0.0
var _rng := RandomNumberGenerator.new()
var _mats: Array[StandardMaterial3D] = []
var _mm: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	add_to_group(&"night_listeners")
	_rng.randomize()
	for pal in [[Color(0.98, 0.78, 0.25), Color(0.55, 0.3, 0.08)], [Color(0.75, 0.88, 1.0), Color(0.25, 0.35, 0.6)],
			[Color(1.0, 0.98, 0.92), Color(0.55, 0.5, 0.45)]]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = _wing_texture(pal[0], pal[1])
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats.append(m)
		var q := QuadMesh.new()
		q.size = Vector2(0.24, 0.18)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.top_level = true
		add_child(mmi)
		_mm.append(mmi)
	Settings.changed.connect(_apply_count)
	_apply_count()


static func _wing_texture(main: Color, edge: Color) -> ImageTexture:
	# 8x6 pixel butterfly, symmetric wings around a 1-px dark body
	var rows := [
		"XX....XX",
		"XmX..XmX",
		"XmmBBmmX",
		".XmBBmX.",
		".XmBBmX.",
		"..X..X..",
	]
	var img := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var r: String = rows[y]
		for x in r.length():
			match r[x]:
				"X":
					img.set_pixel(x, y, edge)
				"m":
					img.set_pixel(x, y, main)
				"B":
					img.set_pixel(x, y, Color(0.12, 0.1, 0.08))
	return ImageTexture.create_from_image(img)


func _target_count() -> int:
	var day := 1.0 - _night
	return int(round(MAX * clampf(Settings.ambient_life, 0.0, 1.0) * Settings.particle_quality * (1.0 if day > 0.5 else 0.0)))


func _apply_count() -> void:
	var want := _target_count()
	if want == 0: _still = 0.
	while _bugs.size() > want:
		_bugs.pop_back()
	while _bugs.size() < want:
		_bugs.append(_spawn(_bugs.size()))
	var counts := [0, 0, 0]
	for b in _bugs:
		counts[int(b.kind)] += 1
	for k in _mm.size():
		_mm[k].multimesh.instance_count = counts[k]
		_mm[k].visible = counts[k] > 0
	_write_instances()


func _spawn(i: int) -> Dictionary:
	var c := _center()
	var p := c + Vector3(_rng.randf_range(-RADIUS, RADIUS), _rng.randf_range(0.4, 1.4), _rng.randf_range(-RADIUS, RADIUS))
	return {"kind": i % _mats.size(), "pos": p, "goal": p, "phase": _rng.randf() * TAU,
		"speed": _rng.randf_range(0.6, 1.1), "flee": 0.0}


func _write_instances() -> void:
	var idx := [0, 0, 0]
	for b in _bugs:
		var k: int = b.kind
		var mm := _mm[k].multimesh
		if idx[k] >= mm.instance_count:
			continue
		var sx := 0.25 + 0.75 * absf(sin(float(b.phase)))
		mm.set_instance_transform(idx[k], Transform3D(Basis.from_scale(Vector3(sx, 1, 1)), b.pos))
		idx[k] += 1


func _center() -> Vector3:
	return follow.global_position if follow else Vector3.ZERO


func set_night(f: float) -> void:
	var was := _night > 0.5
	_night = f
	if (f > 0.5) != was:
		_apply_count()


func _process(delta: float) -> void:
	if _bugs.is_empty():
		return
	var c := _center()
	var player := get_tree().get_first_node_in_group(&"player") as Player
	var pp := player.global_position if player else Vector3.INF
	# Let one golden visitor approach a quiet player. It takes flight
	# again on movement, using the same flee behaviour as the flock.
	var resting := player and player.input_enabled and player.machine.current_name == &"idle"
	_still = _still + delta if resting else 0.
	for i in _bugs.size():
		var b := _bugs[i]
		var pos: Vector3 = b.pos
		# recycle bugs left far behind by the camera
		if Vector2(pos.x - c.x, pos.z - c.z).length() > RADIUS * 1.6:
			pos = c + Vector3(_rng.randf_range(-RADIUS, RADIUS), _rng.randf_range(0.4, 1.4), _rng.randf_range(-RADIUS, RADIUS))
			b.goal = pos
		if i == 0 and _still > 2.5:
			var perch := pp + Vector3(.45,1.24 + .07*sin(_still*3.),.12)
			b.pos = pos.move_toward(perch,minf(2.6,pos.distance_to(perch)*3.)*delta)
			b.phase = float(b.phase)+delta*(4. if pos.distance_squared_to(perch)<.1 else 11.)
			b.flee = 0.
			b.goal = perch
			continue
		var flee: float = maxf(float(b.flee) - delta, 0.0)
		if pp != Vector3.INF and pos.distance_to(pp) < 1.6 and flee <= 0.0:
			flee = 1.6
			var away := (pos - pp).normalized()
			b.goal = pos + Vector3(away.x * 4.0, 1.6, away.z * 4.0)
		b.flee = flee
		var to: Vector3 = b.goal - pos
		if to.length() < 0.25:
			b.goal = c + Vector3(_rng.randf_range(-RADIUS, RADIUS), _rng.randf_range(0.4, 1.4), _rng.randf_range(-RADIUS, RADIUS))
		var spd: float = b.speed * (2.6 if flee > 0.0 else 1.0)
		b.phase = float(b.phase) + delta * (15.0 if flee > 0.0 else 9.0)
		var bob := Vector3(0, sin(float(b.phase) * 0.35) * 0.25, 0)
		b.pos = pos + (to.normalized() * spd + bob) * delta
	_write_instances()
