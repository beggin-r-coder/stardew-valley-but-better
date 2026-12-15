class_name CivUI
extends RefCounted
## Shared helpers for the Phase 4 panels: villager portraits, small styled rows,
## and the gold text. Presentation only.

const PORTRAIT_SHADER := preload("res://assets/shaders/npc_portrait.gdshader")
const GOLD_COIN := "●"
static var _libs: Dictionary = {}


## A TextureRect showing the villager's head and shoulders (idle, facing the camera),
## palette-swapped like the world sprite.
static func portrait(def: NPCDefinition, px := 96.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if def == null:
		return tr
	set_portrait(tr, def)
	return tr


static func set_portrait(tr: TextureRect, def: NPCDefinition) -> void:
	var path := "res://assets/characters/npcs/%s_animations.json" % def.body
	if not _libs.has(path):
		_libs[path] = SpriteAnimationLibrary.from_manifest(path)
	var lib: SpriteAnimationLibrary = _libs[path]
	if lib == null or lib.atlas == null:
		tr.texture = null
		return
	var idx := lib.frame_index(&"idle", 2, 0)
	var fw := lib.frame_size.x
	var fh := lib.frame_size.y
	var at := AtlasTexture.new()
	at.atlas = lib.atlas
	# head and shoulders: upper part of the frame, centred
	var col := idx % lib.columns
	var row := floori(float(idx) / float(lib.columns))
	at.region = Rect2(col * fw + fw * 0.22, row * fh + fh * 0.18, fw * 0.56, fh * 0.5)
	tr.texture = at
	var m := ShaderMaterial.new()
	m.shader = PORTRAIT_SHADER
	var pal := PackedColorArray()
	for r in def.palette:
		for c in r:
			pal.append(Color(str(c)))
	while pal.size() < 25:
		pal.append(Color.MAGENTA)
	m.set_shader_parameter(&"npc_palette", pal)
	tr.material = m


static func gold_text(n: int) -> String:
	return "%s %d" % [GOLD_COIN, n]


static func gold_label(n: int, size := 16) -> Label:
	var l := UIKit.label(gold_text(n), size, UIKit.GOLD, true)
	return l


static func hsep(w := 8.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, w)
	return c


static func expand() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## Touch-friendly list button (left aligned, full width).
static func row_button(text: String, h := 48.0) -> Button:
	var b := UIKit.button(text, 100)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	return b


static func clear(c: Node) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


static func scroll(min_h := 200.0) -> Array:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, min_h)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	return [sc, v]


## Sizes a modal panel to its content and centres it in the viewport. It stays
## centred when its content later grows or shrinks (tab switches, detail text),
## instead of keeping the top-left corner of the first layout.
static func center(panel: Control) -> void:
	var fit := func() -> void:
		var vp := panel.get_viewport_rect().size
		panel.position = ((vp - panel.size) * 0.5).max(Vector2.ZERO)
	panel.size = panel.get_combined_minimum_size()
	fit.call()
	if not panel.has_meta(&"civ_centered"):
		panel.set_meta(&"civ_centered", true)
		panel.resized.connect(fit)
	# wrapped labels report their real height only after the first layout pass
	panel.reset_size.call_deferred()


## Fade-in for centred modal panels. Only opacity is animated, so re-centring
## after a late layout change is never undone by a position tween.
static func pop(panel: Control) -> void:
	panel.visible = true
	panel.modulate.a = 0.0
	panel.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
		.tween_property(panel, "modulate:a", 1.0, 0.18)
