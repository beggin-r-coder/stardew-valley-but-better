class_name FarmManager
extends Node3D
## Farmland on a 1 m grid. Plots are plain dictionaries (no node, no physics body,
## no timer per crop); growth runs in WorldSimulation passes, so 150 plots cost one
## loop every few seconds. Rendering: one MultiMesh for soil, one for crops
## (sprite atlas), rebuilt only when something visible changed.
##
## plot: {x, z, y, moist (hours of water left), crop, prog (watered hours grown),
##        fert (0/1), harv (times harvested), idle (dry hours without crop), n (normal)}
## Growth only advances while the soil is moist; rain keeps every plot moist.
## Untended empty soil reverts to grass after UNTENDED_HOURS.

signal plots_changed

const MAX_PLOTS := 150
const UNTENDED_HOURS := 72.0
const DEFAULT_WATER_HOURS := 24.0
const CROP_ATLAS := "res://assets/environments/crops/crops.png"
const SOIL_TEX := "res://assets/textures/structures/soil.png"
const ATLAS_COLS := 5
const CROP_CELL := Vector2(32, 48)
const SIM_INTERVAL := 0.1

## Stage names, by index from stage_index().
const STAGES := ["Seed", "Germinating", "Sprout", "Growing", "Mature"]

var plots := {}  # Vector2i -> Dictionary
var raining := false
var local_rain: Callable
## Season source (returns Seasons.SPRING..WINTER). Unset: no seasonal rules.
var season_now: Callable

func wet_at(c: Vector2i) -> bool:
	return local_rain.call(c) if local_rain.is_valid() else raining

var construction: ConstructionManager
var player: Player
var water_y := -0.55
var protected_zones: Array = []
var bounds := Rect2(-37, -35, 80, 70)
var _rng := RandomNumberGenerator.new()
var _soil_mm: MultiMeshInstance3D
var _crop_mm: MultiMeshInstance3D
var _dirty := true
var _yaw := 0.0
var cursor: FarmCursor


func _ready() -> void:
	add_to_group(&"farm")
	add_to_group(&"billboards")
	_rng.randomize()
	_soil_mm = MultiMeshInstance3D.new()
	_soil_mm.name = "Soil"
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	smm.use_colors = true
	var q := PlaneMesh.new()
	q.size = Vector2(0.96, 0.96)
	smm.mesh = q
	_soil_mm.multimesh = smm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://assets/shaders/farm_soil.gdshader")
	if ResourceLoader.exists(SOIL_TEX):
		var t: Texture2D = load(SOIL_TEX)
		sm.set_shader_parameter(&"soil_tex", t)
		sm.set_shader_parameter(&"tex_size", float(t.get_width()))
	_soil_mm.material_override = sm
	_soil_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_soil_mm)
	_crop_mm = MultiMeshInstance3D.new()
	_crop_mm.name = "Crops"
	var cmm := MultiMesh.new()
	cmm.transform_format = MultiMesh.TRANSFORM_3D
	cmm.use_colors = true
	cmm.use_custom_data = true
	var cq := QuadMesh.new()
	cq.size = CROP_CELL / 48.0
	cq.center_offset = Vector3(0, cq.size.y * 0.5, 0)
	cmm.mesh = cq
	_crop_mm.multimesh = cmm
	var cm := ShaderMaterial.new()
	cm.shader = preload("res://assets/shaders/pixel_sprite.gdshader")
	if ResourceLoader.exists(CROP_ATLAS):
		cm.set_shader_parameter(&"albedo_tex", load(CROP_ATLAS))
	cm.set_shader_parameter(&"use_instance_uv", true)
	cm.set_shader_parameter(&"use_instance_params", true)
	cm.set_shader_parameter(&"wind_start", 0.1)
	_crop_mm.material_override = cm
	add_child(_crop_mm)
	cursor = FarmCursor.new()
	cursor.farm = self
	add_child(cursor)


func face_camera_yaw(yaw: float) -> void:
	if absf(yaw - _yaw) > 0.001:
		_yaw = yaw
		_dirty = true


# ================================================================== queries
static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))


func plot_at(c: Vector2i) -> Dictionary:
	return plots.get(c, {})


func plot_center(c: Vector2i) -> Vector3:
	var pl := plot_at(c)
	return Vector3(c.x + 0.5, float(pl.get("y", 0.0)), c.y + 0.5)


func crop_def(pl: Dictionary) -> CropDefinition:
	return Registry.get_crop(StringName(str(pl.get("crop", "")))) if str(pl.get("crop", "")) != "" else null


static func stage_index(def: CropDefinition, prog: float) -> int:
	if def == null:
		return -1
	var f := prog / maxf(def.growth_hours, 0.001)
	if f >= 1.0 - 0.00001:
		return 4
	var idx := 0
	for i in def.stage_thresholds.size():
		if f >= def.stage_thresholds[i]:
			idx = i
	return clampi(idx, 0, 3)


func is_mature(pl: Dictionary) -> bool:
	var d := crop_def(pl)
	return d != null and float(pl.get("prog", 0.0)) >= d.growth_hours - 0.00001


## One-line status for the HUD inspect prompt.
func describe(c: Vector2i) -> String:
	var pl := plot_at(c)
	if pl.is_empty():
		return ""
	var d := crop_def(pl)
	var wet := float(pl.get("moist", 0.0)) > 0.0
	if d == null:
		return "Tilled soil · %s" % ("watered" if wet else "dry")
	var st := stage_index(d, float(pl.prog))
	if st == 4:
		return "%s · ready to harvest" % d.display_name
	var pct := int(100.0 * float(pl.prog) / d.growth_hours)
	var left := (d.growth_hours - float(pl.prog))
	var frost := season_now.is_valid() and Seasons.growth(d, int(season_now.call())) < 1.0
	return "%s · %s %d%% · %s · ~%dh of water to go%s" % [d.display_name, STAGES[st].to_lower(), pct,
		"watered" if wet else "needs water", ceili(left), " · slowed by frost" if frost else ""]


# ================================================================== tilling
func can_till(p: Vector3) -> String:
	var c := cell_of(p)
	if plots.has(c):
		return "Already tilled"
	if plots.size() >= MAX_PLOTS:
		return "You can't tend more than %d plots" % MAX_PLOTS
	var center := Vector3(c.x + 0.5, p.y, c.y + 0.5)
	if not bounds.has_point(Vector2(center.x, center.z)):
		return "Outside the farmable area"
	for z in protected_zones:
		if Vector2(center.x, center.z).distance_to(z[0]) < float(z[1]):
			return "This place is protected"
	if construction == null:
		return "No ground here"
	if construction.frontier_reserved.is_valid() and construction.frontier_reserved.call(center):
		return "Keep this route clear"
	var lo := INF
	var hi := -INF
	for o in [Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95), Vector2(0.5, 0.5)]:
		var g := construction.ground_at(Vector3(c.x + o.x, 0, c.y + o.y))
		if g.is_empty():
			return "Only soil can be tilled"
		lo = minf(lo, float(g.y))
		hi = maxf(hi, float(g.y))
	if lo < water_y + 0.12:
		return "Too wet to till"
	if hi - lo > 0.32:
		return "Too steep to farm"
	if construction.is_occupied(Vector3(center.x, hi, center.z), 0.05):
		return "Can't till under a building"
	if _blocked(Vector3(center.x, hi, center.z)):
		return "Something is in the way"
	return ""


func _blocked(at: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var sq := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.8, 0.8, 0.8)
	sq.shape = sh
	sq.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.5, 0))
	sq.collision_mask = 1
	for hit in space.intersect_shape(sq, 6):
		if hit.collider is Node and (hit.collider as Node).name == &"Terrain":
			continue
		return true
	return false


func till(p: Vector3) -> String:
	var why := can_till(p)
	if why != "":
		return why
	var c := cell_of(p)
	var hs := []
	for o in [Vector2(0.02, 0.02), Vector2(0.98, 0.02), Vector2(0.02, 0.98), Vector2(0.98, 0.98)]:
		hs.append(float(construction.ground_at(Vector3(c.x + o.x, 0, c.y + o.y)).get("y", 0.0)))
	plots[c] = {"x": c.x, "z": c.y, "y": (hs[0] + hs[1] + hs[2] + hs[3]) * 0.25, "h": hs,
		"moist": DEFAULT_WATER_HOURS if wet_at(c) else 0.0, "crop": "", "prog": 0.0, "fert": 0, "harv": 0, "idle": 0.0}
	_changed()
	return ""


## Removes an empty plot (hoe on bare soil). Crops must be harvested or dug up first.
func untill(c: Vector2i) -> String:
	var pl := plot_at(c)
	if pl.is_empty():
		return "Nothing to clear"
	if str(pl.crop) != "":
		return "Harvest it first"
	plots.erase(c)
	_changed()
	return ""


# ================================================================== crops
func plant(c: Vector2i, seed_item: ItemDefinition, inv: Inventory) -> String:
	var pl := plot_at(c)
	if pl.is_empty():
		return "Till the soil first"
	if str(pl.crop) != "":
		return "Something is already growing here"
	if seed_item == null or not seed_item.is_seed():
		return "Those aren't seeds"
	var d := Registry.get_crop(seed_item.seed_crop)
	if d == null:
		return "Unknown crop"
	if d.soil != &"tilled":
		return "Wrong soil"
	if season_now.is_valid() and not Seasons.crop_allowed(d, int(season_now.call())):
		return "%s can only be planted in %s" % [d.display_name, Seasons.crop_seasons_text(d)]
	if not inv.remove_item(seed_item.id, 1):
		return "No seeds left"
	pl.crop = String(d.id)
	pl.prog = 0.0
	pl.harv = 0
	pl.idle = 0.0
	_changed()
	return ""


## Waters a plot. Returns true if it was dry enough to need water.
func water(c: Vector2i) -> bool:
	var pl := plot_at(c)
	if pl.is_empty():
		return false
	var d := crop_def(pl)
	pl.moist = d.water_hours if d else DEFAULT_WATER_HOURS
	pl.idle = 0.0
	_changed()
	return true


## Harvests a mature crop into `inv` atomically. Full bag: nothing happens
## ("reject" policy - the crop stays ready, so nothing is ever lost).
func harvest(c: Vector2i, inv: Inventory) -> Dictionary:
	var pl := plot_at(c)
	var d := crop_def(pl)
	if d == null:
		return {"ok": false, "reason": "Nothing to harvest", "items": []}
	if not is_mature(pl):
		return {"ok": false, "reason": "Not ready yet", "items": []}
	var qty := _rng.randi_range(d.yield_min, maxi(d.yield_min, d.yield_max))
	var got: Array = [[d.harvest_item, qty]]
	if d.seed_item and _rng.randf() < d.seed_return_chance:
		got.append([d.seed_item, 1])
	var sim := inv.snapshot()
	for g in got:
		if not sim.add_item_atomic(g[0], g[1]):
			return {"ok": false, "reason": "Your bag is full", "items": []}
	inv.commit_from(sim)
	pl.harv = int(pl.harv) + 1
	if d.regrow_hours > 0.0:
		pl.prog = maxf(d.growth_hours - d.regrow_hours, 0.0)
	else:
		pl.crop = ""
		pl.prog = 0.0
	_changed()
	GameEvents.harvested(d.harvest_item.id, qty)
	return {"ok": true, "reason": "", "items": got, "xp": d.xp, "crop": d}


## Debug / tests: instantly matures crops within `radius` of p (all if radius < 0).
func grow_all(p := Vector3.ZERO, radius := -1.0) -> int:
	var n := 0
	for c in plots:
		var pl: Dictionary = plots[c]
		var d := crop_def(pl)
		if d and (radius < 0.0 or plot_center(c).distance_to(p) <= radius):
			pl.prog = d.growth_hours
			n += 1
	if n > 0:
		_changed()
	return n


func water_near(p: Vector3, radius: float) -> int:
	var n := 0
	for c in plots:
		if plot_center(c).distance_to(p) <= radius:
			water(c)
			n += 1
	return n


## Rain soaks every plot.
func rain_watering() -> void:
	for c in plots:
		if local_rain.is_valid() and not wet_at(c): continue
		var pl: Dictionary = plots[c]
		var d := crop_def(pl)
		pl.moist = maxf(float(pl.moist), d.water_hours if d else DEFAULT_WATER_HOURS)
	_changed()


# ================================================================== simulation
func simulate(from_h: float, to_h: float) -> void:
	var dt := to_h - from_h
	if dt <= 0.0:
		return
	var vis_change := false
	var remove: Array = []
	for c in plots:
		var pl: Dictionary = plots[c]
		var d := crop_def(pl)
		if wet_at(c):
			pl.moist = maxf(float(pl.moist), d.water_hours if d else DEFAULT_WATER_HOURS)
		var moist := float(pl.moist)
		var wet_time := minf(dt, moist)
		var was_wet := moist > 0.0
		pl.moist = maxf(moist - dt, 0.0)
		if was_wet != (float(pl.moist) > 0.0):
			vis_change = true
		if d:
			var before := stage_index(d, float(pl.prog))
			var mult := d.fertilizer_bonus if int(pl.get("fert", 0)) > 0 else 1.0
			if season_now.is_valid():
				mult *= Seasons.growth(d, Seasons.at_hours(to_h))
			pl.prog = minf(float(pl.prog) + wet_time * mult, d.growth_hours)
			if stage_index(d, float(pl.prog)) != before:
				vis_change = true
		else:
			# bare soil only reverts once dry and untouched for a few days
			pl.idle = float(pl.get("idle", 0.0)) + (dt - wet_time)
			if float(pl.idle) >= UNTENDED_HOURS:
				remove.append(c)
	for c in remove:
		plots.erase(c)
		vis_change = true
	if vis_change:
		_changed()


func _changed() -> void:
	_dirty = true
	plots_changed.emit()


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		_rebuild_view()


## Grass blades rooted on tilled cells are hidden by the grass shader (farm_mask).
var _mask_img: Image
var _mask_tex: ImageTexture


func _update_grass_mask() -> void:
	var w := int(bounds.size.x)
	var h := int(bounds.size.y)
	if w <= 0 or h <= 0:
		return
	if _mask_img == null or _mask_img.get_width() != w or _mask_img.get_height() != h:
		_mask_img = Image.create(w, h, false, Image.FORMAT_L8)
		_mask_tex = null
	_mask_img.fill(Color.BLACK)
	var ox := int(floor(bounds.position.x))
	var oz := int(floor(bounds.position.y))
	for c in plots:
		var px: int = c.x - ox
		var pz: int = c.y - oz
		if px >= 0 and pz >= 0 and px < w and pz < h:
			_mask_img.set_pixel(px, pz, Color.WHITE)
	if _mask_tex == null:
		_mask_tex = ImageTexture.create_from_image(_mask_img)
	else:
		_mask_tex.update(_mask_img)
	RenderingServer.global_shader_parameter_set(&"farm_mask", _mask_tex)
	RenderingServer.global_shader_parameter_set(&"farm_mask_rect",
		Vector4(ox, oz, w, h) if not plots.is_empty() else Vector4.ZERO)


func _rebuild_view() -> void:
	_update_grass_mask()
	var smm := _soil_mm.multimesh
	var cmm := _crop_mm.multimesh
	smm.instance_count = plots.size()
	var crops: Array = []
	var i := 0
	for c in plots:
		var pl: Dictionary = plots[c]
		var h: Array = pl.get("h", [pl.y, pl.y, pl.y, pl.y])
		# tilt the soil patch to the ground under its corners
		var dx := ((float(h[1]) - float(h[0])) + (float(h[3]) - float(h[2]))) * 0.5
		var dz := ((float(h[2]) - float(h[0])) + (float(h[3]) - float(h[1]))) * 0.5
		var n := Vector3(-dx, 1.0, -dz).normalized()
		var b := Basis(Vector3(1, dx, 0).normalized(), n, Vector3(0, dz, 1).normalized()).orthonormalized()
		smm.set_instance_transform(i, Transform3D(b, Vector3(c.x + 0.5, float(pl.y) + 0.035, c.y + 0.5)))
		var d := crop_def(pl)
		var wet := float(pl.moist) > 0.0
		smm.set_instance_color(i, Color(1.0 if wet else 0.0, 1.0 if (d and not wet and not is_mature(pl)) else 0.0, 0, 1))
		if d:
			crops.append([c, pl, d])
		i += 1
	cmm.instance_count = crops.size()
	var uv := Vector2(1.0 / ATLAS_COLS, 1.0)
	var tex: Texture2D = (_crop_mm.material_override as ShaderMaterial).get_shader_parameter(&"albedo_tex")
	var rows := 6
	if tex:
		rows = maxi(int(tex.get_height() / CROP_CELL.y), 1)
	uv.y = 1.0 / rows
	var rot := Basis(Vector3.UP, _yaw)
	for k in crops.size():
		var e: Array = crops[k]
		var c: Vector2i = e[0]
		var pl: Dictionary = e[1]
		var d: CropDefinition = e[2]
		var st := stage_index(d, float(pl.prog))
		cmm.set_instance_transform(k, Transform3D(rot, Vector3(c.x + 0.5, float(pl.y) + 0.02, c.y + 0.5)))
		cmm.set_instance_custom_data(k, Color(st * uv.x, d.atlas_row * uv.y, uv.x, uv.y))
		# r: sway px / 2, g: wind * 10, b: occlusion, a: tint
		cmm.set_instance_color(k, Color(0.0, 0.25 if st >= 2 else 0.0, 0.0, 1.0))


# ================================================================== persistence
func to_dict() -> Dictionary:
	var out: Array = []
	for c in plots:
		out.append((plots[c] as Dictionary).duplicate(true))
	return {"plots": out}


func load_dict(d: Dictionary) -> void:
	plots.clear()
	for e in d.get("plots", []):
		if not e is Dictionary:
			continue
		var c := Vector2i(int(e.get("x", 0)), int(e.get("z", 0)))
		if plots.has(c) or plots.size() >= MAX_PLOTS:
			continue
		var pl: Dictionary = (e as Dictionary).duplicate(true)
		pl.x = c.x
		pl.z = c.y
		pl.y = float(pl.get("y", 0.0))
		pl.moist = clampf(float(pl.get("moist", 0.0)), 0.0, 240.0)
		pl.crop = str(pl.get("crop", ""))
		var cd := crop_def(pl)
		if pl.crop != "" and cd == null:
			pl.crop = ""  # crop removed from the game: keep the soil
		pl.prog = clampf(float(pl.get("prog", 0.0)), 0.0, cd.growth_hours if cd else 0.0)
		pl.harv = maxi(int(pl.get("harv", 0)), 0)
		pl.fert = int(pl.get("fert", 0))
		pl.idle = maxf(float(pl.get("idle", 0.0)), 0.0)
		if not (pl.get("h") is Array and (pl.h as Array).size() == 4):
			pl.h = [pl.y, pl.y, pl.y, pl.y]
		plots[c] = pl
	_changed()


func clear() -> void:
	plots.clear()
	_changed()
