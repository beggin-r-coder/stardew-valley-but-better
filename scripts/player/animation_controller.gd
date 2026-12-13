class_name AnimationController
extends Node
## Drives a Sprite3D from a SpriteAnimationLibrary at pixel-art frame rates while the
## game runs at 60 FPS. Owns facing direction with angular hysteresis so diagonal
## input noise never flickers between directions.

signal animation_finished(anim: StringName)
signal frame_changed(anim: StringName, frame: int)

@export var sprite: Sprite3D
@export_file("*.json") var manifest_path := "res://assets/characters/player/player_animations.json"
## Extra degrees beyond the 22.5 deg sector edge before the facing direction changes.
@export_range(0.0, 20.0) var direction_hysteresis_deg := 9.0
## Optional child sprites that must mirror the body frame (future equipment layers).
@export var layer_sprites: Array[Sprite3D] = []

var library: SpriteAnimationLibrary
var current: StringName = &""
var frame := 0
var speed_scale := 1.0
var direction := 2  # index into SpriteAnimationLibrary.DIR8 (2 = S, facing the camera)
var _time := 0.0
var _finished := false


func _ready() -> void:
	library = SpriteAnimationLibrary.from_manifest(manifest_path)
	if sprite and library.atlas:
		sprite.texture = library.atlas
		sprite.hframes = library.columns
		sprite.vframes = library.rows
		sprite.pixel_size = 1.0 / library.pixels_per_meter
		sprite.centered = false
		sprite.offset = Vector2(-library.anchor.x, -(library.frame_size.y - library.anchor.y))
		if sprite.material_override is ShaderMaterial:
			(sprite.material_override as ShaderMaterial).set_shader_parameter("albedo_tex", library.atlas)
	play(&"idle")


func play(anim: StringName, restart := false, p_speed := 1.0) -> void:
	speed_scale = p_speed
	if anim == current and not restart:
		return
	if not library.has_animation(anim):
		push_warning("AnimationController: missing animation %s" % anim)
		return
	current = anim
	frame = 0
	_time = 0.0
	_finished = false
	_apply()
	frame_changed.emit(current, frame)


func is_looping() -> bool:
	return library.animations.get(current, {}).get("loop", true)


## Updates facing from a screen-space direction (x right, y down). Returns true if changed.
func set_facing_screen(v: Vector2) -> bool:
	if v.length_squared() < 0.0001:
		return false
	var ang := rad_to_deg(atan2(v.y, v.x))
	var center := direction * 45.0
	var diff := absf(wrapf(ang - center, -180.0, 180.0))
	if diff <= 22.5 + direction_hysteresis_deg:
		return false
	var nd := posmod(int(round(ang / 45.0)), 8)
	if nd != direction:
		direction = nd
		_apply()
		return true
	return false


## Immediately faces a direction (no hysteresis) - used when turning toward a target.
func face_screen(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		return
	direction = posmod(int(round(rad_to_deg(atan2(v.y, v.x)) / 45.0)), 8)
	_apply()


func _process(delta: float) -> void:
	if library == null or current == &"" or _finished:
		return
	var a: Dictionary = library.animations[current]
	_time += delta * a.fps * speed_scale
	while _time >= 1.0:
		_time -= 1.0
		frame += 1
		if frame >= a.frames:
			if a.loop:
				frame = 0
			else:
				frame = a.frames - 1
				_finished = true
				_apply()
				animation_finished.emit(current)
				return
		_apply()
		frame_changed.emit(current, frame)


func _apply() -> void:
	if sprite == null or library == null or current == &"":
		return
	var idx := library.frame_index(current, direction, frame)
	var flip := library.is_flipped(direction)
	sprite.frame = idx
	sprite.flip_h = flip
	for s in layer_sprites:
		if s:
			s.frame = idx
			s.flip_h = flip
