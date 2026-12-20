class_name BackdropTrees
extends RefCounted
## The clearing's backdrop forest (beyond the walkable map) was baked by
## tools/build/build_region.gd as flat atlas cards, one MultiMesh per chunk.
## The playable woods and Southreach use the 3D grove trees, so the cards read
## as cut-outs beside them. upgrade() recovers each card's species, scale and
## ground point from its atlas rect and transform, and adds grove trees in the
## same places. Low quality keeps the cards (two triangles per tree instead of
## a few hundred); other presets hide the cards and show the groves.

## The builder's atlas order (build_region.gd, _build_backdrop). Each entry's
## horizontal offset follows from the sprite widths plus a 2 px gap.
const IDS := ["tree_oak_round", "tree_oak_big", "tree_oak_tall", "tree_oak_wide", "tree_tiered",
	"tree_branchy", "tree_autumn", "tree_pine_tall", "tree_pine_small", "tree_cypress"]
const GAP := 2
const VISIBLE_TO := 140.0


## Atlas rects as the builder computed them: id -> {u, size_m, anchor_m}.
static func atlas_rects() -> Dictionary:
	var w := 0
	for id in IDS:
		var tex := PixelProps.texture(id)
		if tex == null: return {}
		w += tex.get_width() + GAP
	var rects := {}
	var x := 0
	for id in IDS:
		var tex := PixelProps.texture(id)
		var info := PixelProps.info(id)
		var ppm := float(info.get("pixels_per_meter", 48))
		rects[id] = {
			"u": float(x) / w,
			"size_m": Vector2(tex.get_width(), tex.get_height()) / ppm,
			"anchor_m": Vector2(float(info.anchor[0]), float(info.anchor[1])) / ppm,
		}
		x += tex.get_width() + GAP
	return rects


static func species(rects: Dictionary, u: float) -> String:
	for id in rects:
		if absf(float(rects[id].u) - u) < 0.002: return id
	return ""


## Card transform -> [ground point, scale] (inverse of the builder's placement).
static func base_of(t: Transform3D, r: Dictionary) -> Array:
	var sz: Vector2 = r.size_m
	var an: Vector2 = r.anchor_m
	var sc := t.basis.y.length() / sz.y
	var flip := signf(t.basis.x.x) if t.basis.x.x != 0.0 else 1.0
	var off := Vector3((sz.x * 0.5 - an.x) * sc * flip, -(sz.y - an.y) * sc, 0.0)
	var p := t.origin - off
	p.y += 0.05
	return [p, sc]


## Adds grove trees under every visible Trees_* chunk of backdrop. Returns the
## number of trees, or -1 if the atlas no longer matches the baked cards (the
## cards then stay as they are).
static func upgrade(backdrop: Node3D) -> int:
	if DisplayServer.get_name() == "headless": return 0  # no MultiMesh buffers to read
	var rects := atlas_rects()
	if rects.is_empty(): return -1
	var plans := []
	for child in backdrop.get_children():
		var mmi := child as MultiMeshInstance3D
		if mmi == null or not mmi.visible or not String(mmi.name).begins_with("Trees_") or mmi.multimesh == null:
			continue
		var trees := {}
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var id := species(rects, mm.get_instance_custom_data(i).r)
			if id == "":
				push_warning("BackdropTrees: atlas no longer matches %s; keeping cards" % mmi.name)
				return -1
			if not trees.has(id): trees[id] = []
			trees[id].append(base_of(mm.get_instance_transform(i), rects[id]))
		plans.append([mmi, trees])
	var count := 0
	for plan in plans:
		var mmi: MultiMeshInstance3D = plan[0]
		var holder := Node3D.new()
		holder.name = "Grove"
		mmi.add_child(holder)
		mmi.set_meta(&"cards", mmi.multimesh.instance_count)
		count += mmi.multimesh.instance_count
		PropBatch.commit(holder, plan[1], {})
		for g in holder.get_children():
			var gi := g as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = VISIBLE_TO
			gi.visibility_range_end_margin = 8.0
	apply_quality(backdrop)
	return count


## Cards on Low, grove trees otherwise.
static func apply_quality(backdrop: Node3D) -> void:
	var groves := Settings.quality != Settings.Quality.LOW
	for child in backdrop.get_children():
		if not child.has_meta(&"cards"): continue
		var mmi := child as MultiMeshInstance3D
		mmi.multimesh.visible_instance_count = 0 if groves else -1
		mmi.get_node("Grove").visible = groves
