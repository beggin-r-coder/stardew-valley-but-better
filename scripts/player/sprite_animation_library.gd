class_name SpriteAnimationLibrary
extends Resource
## Describes a directional sprite atlas exported by tools/art/character_gen.py
## (or any tool producing the same JSON manifest, e.g. an Aseprite export script).
##
## Atlas layout: each animation is a block of rows (one per direction) starting at
## (atlas_row, atlas_col); frames run left to right. Blocks are shelf-packed, so
## several short animations can share the same rows.
## Supports 8-direction sheets, 4-direction sheets (E,S,W,N) and "half" sheets that
## rely on horizontal mirroring for the west-facing directions.

const DIR8 := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
const MIRROR := {"W": "E", "SW": "SE", "NW": "NE", "E": "W", "SE": "SW", "NE": "NW"}

@export var atlas: Texture2D
@export var frame_size := Vector2i(96, 96)
@export var anchor := Vector2i(48, 90)
@export var columns: int = 8
@export var rows: int = 40
@export var pixels_per_meter: float = 48.0
@export var directions: PackedStringArray = PackedStringArray(DIR8)
## name -> {frames:int, fps:float, loop:bool, atlas_row:int, atlas_col:int, weapon:String}
@export var animations: Dictionary = {}


static var _cache: Dictionary = {}


## Libraries are immutable after loading, so every sprite using a manifest shares one.
static func from_manifest(json_path: String) -> SpriteAnimationLibrary:
	if _cache.has(json_path):
		return _cache[json_path]
	var lib := _parse_manifest(json_path)
	if lib.atlas != null:
		_cache[json_path] = lib
	return lib


static func _parse_manifest(json_path: String) -> SpriteAnimationLibrary:
	var lib := SpriteAnimationLibrary.new()
	var f := FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		push_error("SpriteAnimationLibrary: cannot open %s" % json_path)
		return lib
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		push_error("SpriteAnimationLibrary: bad manifest %s" % json_path)
		return lib
	var base := json_path.get_base_dir()
	lib.frame_size = Vector2i(int(data.frame_width), int(data.frame_height))
	lib.anchor = Vector2i(int(data.anchor[0]), int(data.anchor[1]))
	lib.pixels_per_meter = float(data.get("pixels_per_meter", 48))
	lib.directions = PackedStringArray(data.directions)
	lib.columns = int(data.atlas.columns)
	lib.rows = int(data.atlas.rows)
	lib.atlas = load(base.path_join(data.atlas.file))
	for anim_name in data.animations.keys():
		var a: Dictionary = data.animations[anim_name]
		lib.animations[StringName(anim_name)] = {"frames": int(a.frames), "fps": float(a.fps), "loop": bool(a.loop),
			"atlas_row": int(a.atlas_row), "atlas_col": int(a.get("atlas_col", 0)), "weapon": str(a.get("weapon", ""))}
	return lib


func has_animation(anim: StringName) -> bool:
	return animations.has(anim)


## Resolves one of the 8 logical directions to [row_offset, flip_h] for this sheet.
func resolve_direction(dir8: int) -> Array:
	var name: String = DIR8[posmod(dir8, 8)]
	var idx := directions.find(name)
	if idx >= 0:
		return [idx, false]
	if MIRROR.has(name):
		idx = directions.find(MIRROR[name])
		if idx >= 0:
			return [idx, true]
	# 4-direction fallback: snap diagonals to the nearest cardinal available
	var fallback := {"SE": "S", "SW": "S", "NE": "N", "NW": "N"}
	if fallback.has(name):
		idx = directions.find(fallback[name])
		if idx >= 0:
			return [idx, false]
	return [0, false]


func frame_index(anim: StringName, dir8: int, frame: int) -> int:
	var a: Dictionary = animations.get(anim, {})
	if a.is_empty():
		return 0
	var r: Array = resolve_direction(dir8)
	var row: int = a.atlas_row + int(r[0])
	return row * columns + int(a.get("atlas_col", 0)) + clampi(frame, 0, a.frames - 1)


func is_flipped(dir8: int) -> bool:
	return resolve_direction(dir8)[1]
