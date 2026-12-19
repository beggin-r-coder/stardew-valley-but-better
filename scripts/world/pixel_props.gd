class_name PixelProps
extends RefCounted
## Shared access to the environment sprite manifest written by tools/art/env_gen.py.
## Materials are cached per (texture, options) so identical props share one material
## (fewer state changes / draw-call friendly on mobile).

const MANIFEST := "res://assets/environments/props/props.json"
const PROP_DIR := "res://assets/environments/props/"
const SPRITE_SHADER := preload("res://assets/shaders/pixel_sprite.gdshader")

static var _manifest: Dictionary = {}
static var _materials: Dictionary = {}


static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var f := FileAccess.open(MANIFEST, FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_manifest = d
	return _manifest


static func info(id: String) -> Dictionary:
	return manifest().get(id, {})


static func has(id: String) -> bool:
	return manifest().has(id)


static func texture(id: String) -> Texture2D:
	var i := info(id)
	if i.is_empty():
		push_warning("PixelProps: unknown prop '%s'" % id)
		return null
	return load(PROP_DIR + str(i.file))


static func material_for(id: String, wind := 0.0, occlusion := false, emission := 0.0) -> ShaderMaterial:
	var sway := float(info(id).get("sway_px", 0.0))
	if sway > 0.0 and wind > 0.0:
		wind = 0.0  # texel-column sway replaces the quad shear for pixel-art trees
	else:
		sway = 0.0
	var key := "%s|%.2f|%s|%.2f" % [id, wind, occlusion, emission]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = SPRITE_SHADER
	m.set_shader_parameter("albedo_tex", texture(id))
	m.set_shader_parameter("wind_strength", wind)
	m.set_shader_parameter("occlusion_fade", 1.0 if occlusion else 0.0)
	m.set_shader_parameter("emission_energy", emission)
	m.set_shader_parameter("light_wrap", 0.6)
	m.set_shader_parameter("sway_px", sway)
	m.set_shader_parameter("seasonal", true)  # only green texels follow the seasons
	# "albedo" < 1 darkens a sprite authored in a darker reference palette so it lands
	# where intended under the scene's sun, ambient and grading (trees use it)
	var albedo := float(info(id).get("albedo", 1.0))
	m.set_shader_parameter("tint", Color(albedo, albedo, albedo, 1.0))
	_materials[key] = m
	return m


## Size of the prop sprite in metres (width, height before vertical stretch).
static func size_m(id: String) -> Vector2:
	var i := info(id)
	if i.is_empty():
		return Vector2.ONE
	var ppm := float(i.get("pixels_per_meter", 48))
	var frames := int(i.get("frames", 1))
	return Vector2(float(i.size[0]) / frames / ppm if frames > 1 else float(i.size[0]) / ppm, float(i.size[1]) / ppm)


static func configure(sprite: Sprite3D, id: String, wind := 0.0, occlusion := false, emission := 0.0) -> void:
	var i := info(id)
	if i.is_empty():
		return
	sprite.texture = texture(id)
	var frames := int(i.get("frames", 1))
	sprite.hframes = frames
	sprite.pixel_size = 1.0 / float(i.get("pixels_per_meter", 48))
	sprite.centered = false
	var w := int(i.size[0])
	var h := int(i.size[1])
	var ax := int(i.anchor[0])
	var ay := int(i.anchor[1])
	sprite.offset = Vector2(-ax, -(h - ay))
	sprite.material_override = material_for(id, wind, occlusion, emission)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
