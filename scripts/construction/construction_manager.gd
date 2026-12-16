class_name ConstructionManager
extends Node3D
## Owns every player-built piece.
##
## Data model (persistent, independent of nodes):
##   records: id -> {id, def, pos[3], rot, hp, slot, paid[[item, qty]], on, region, open}
##   containers: id -> Inventory    (chest contents; saved under the record as "inv")
## Structure nodes are views rebuilt from records at any time.
##
## Placement uses two snapping modes:
##  * grid pieces (foundations, walls, doors, roofs, stairs) snap to a 2 m building
##    grid. Each owns a logical *slot* (cell or edge + height), so two pieces can never
##    occupy the same slot, and support is checked logically through slots
##    ("walls need a floor", "roofs need a wall", "doors need a doorway").
##  * free pieces (furniture, stations, chests, fences) snap to their own fine grid
##    and stand on terrain or on a floor.
## Every placement is validated twice: for the preview and again at commit time.
## Demolition policy: a piece other pieces depend on cannot be removed (you take the
## roof off before the wall under it). Cascading removal is deliberately not offered
## so one tap can never destroy a house. See docs/CONSTRUCTION_ARCHITECTURE.md.

signal structure_added(s: Structure)
signal structure_removed(id: String)
signal container_added(chest: StorageChest)
signal station_added(station: CraftingStation)
signal changed

const CELL := 2.0
const WALL_H := 2.4
const FOUNDATION_DEPTH := 1.5
const MIN_FOUNDATION_RISE := 0.25
const MAX_SLOPE_FREE := 0.35
const PLACE_COOLDOWN_MS := 220

## Debug: placement costs nothing (never available in release builds).
var free_build := false
## Water surface height (from the region's surface map).
var water_y := -0.55
## Areas nobody may build in: [Vector2 centre, radius].
var protected_zones: Array = []
var frontier_reserved: Callable
var bounds := Rect2(-37, -35, 80, 70)
var region_id := "verdant_wilds"
var player: Player

var records := {}
var containers := {}
var nodes := {}
var _slots := {}  # slot key -> record id
var _next := 1
var _last_place_ms := -100000
var _indoor_poll := 0.0
var _indoors := false
## Phase 4: (buildable id) -> "" or why it is locked (blueprints bought in Willowbrook).
var blueprint_check: Callable
var underground_check: Callable  # (Vector3) -> bool
## Phase 4: (Vector3) -> bool, true inside a village interior (walls cut like a house).
var indoor_check: Callable


func _ready() -> void:
	add_to_group(&"construction")


# ================================================================== queries
func def_of(rec: Dictionary) -> BuildableDefinition:
	return Registry.get_buildable(StringName(str(rec.get("def", ""))))


func record(id: String) -> Dictionary:
	return records.get(id, {})


func container_for(id: String) -> Inventory:
	if not containers.has(id):
		var rec := record(id)
		var def := def_of(rec) if not rec.is_empty() else null
		var inv := Inventory.new(def.container_slots if def else 12, 0)
		if def:
			inv.accept_filter = filter_for(def.container_filter)
		containers[id] = inv
	return containers[id]


static func filter_for(kind: StringName) -> Callable:
	match kind:
		&"materials":
			return func(it: ItemDefinition) -> bool: return it.category == ItemDefinition.Category.MATERIAL
		&"food":
			return func(it: ItemDefinition) -> bool:
				return it.has_tag(&"food") or it.has_tag(&"fish") or it.has_tag(&"crop") or it.has_tag(&"seed")
	return Callable()


func is_underground_at(p: Vector3) -> bool:
	return underground_check.is_valid() and bool(underground_check.call(p))


func count() -> int:
	return records.size()


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)


static func yq(y: float) -> int:
	return roundi(y * 4.0)


## Floor heights available in a cell: the foundation top and any upper floors.
func floor_levels(c: Vector2i) -> Array:
	var out: Array = []
	var f := _slot_record("f:%d:%d" % [c.x, c.y])
	if not f.is_empty():
		out.append(float(f.pos[1]))
	for id in records:
		var r: Dictionary = records[id]
		var s := str(r.get("slot", ""))
		if s.begins_with("u:%d:%d:" % [c.x, c.y]):
			var d := def_of(r)
			if d and d.provides_floor:
				out.append(float(r.pos[1]))
	out.sort()
	return out


func _slot_record(key: String) -> Dictionary:
	var id: String = _slots.get(key, "")
	return records.get(id, {}) if id != "" else {}


## Edge key + centre + rotation for the edge of cell `c` on `side` (0 N, 1 E, 2 S, 3 W).
static func edge_of(c: Vector2i, side: int) -> Dictionary:
	match side:
		0:
			return {"key": "eh:%d:%d" % [c.x, c.y], "pos": Vector2((c.x + 0.5) * CELL, c.y * CELL), "rot": 0.0}
		2:
			return {"key": "eh:%d:%d" % [c.x, c.y + 1], "pos": Vector2((c.x + 0.5) * CELL, (c.y + 1) * CELL), "rot": 0.0}
		3:
			return {"key": "ev:%d:%d" % [c.x, c.y], "pos": Vector2(c.x * CELL, (c.y + 0.5) * CELL), "rot": 90.0}
	return {"key": "ev:%d:%d" % [c.x + 1, c.y], "pos": Vector2((c.x + 1) * CELL, (c.y + 0.5) * CELL), "rot": 90.0}


## The two cells an edge separates.
static func edge_cells(key: String) -> Array:
	var p := key.split(":")
	var x := int(p[1])
	var z := int(p[2])
	if p[0] == "eh":
		return [Vector2i(x, z - 1), Vector2i(x, z)]
	return [Vector2i(x - 1, z), Vector2i(x, z)]


static func nearest_side(c: Vector2i, p: Vector3) -> int:
	var lx := p.x / CELL - c.x  # 0..1 inside the cell
	var lz := p.z / CELL - c.y
	var d := [lz, 1.0 - lx, 1.0 - lz, lx]
	var best := 0
	for i in 4:
		if d[i] < d[best]:
			best = i
	return best


func is_indoors(p: Vector3) -> bool:
	var c := cell_of(p)
	for id in records:
		var r: Dictionary = records[id]
		var s := str(r.get("slot", ""))
		if s.begins_with("u:%d:%d:" % [c.x, c.y]) and float(r.pos[1]) > p.y + 1.2 and float(r.pos[1]) < p.y + 6.0:
			return true
	return false


## True if a built piece occupies the point (resource regrowth, tilling).
func is_occupied(p: Vector3, radius := 0.4) -> bool:
	for id in records:
		var r: Dictionary = records[id]
		var d := def_of(r)
		if d == null or not d.occupies:
			continue
		var bb := _record_aabb(r, d).grow(radius)
		if bb.has_point(Vector3(p.x, clampf(p.y, bb.position.y, bb.end.y), p.z)):
			return true
	return false


func _record_aabb(r: Dictionary, d: BuildableDefinition) -> AABB:
	return _aabb_for(d, BuildMaterials.v3(r.pos), float(r.get("rot", 0.0)))


static func _aabb_for(d: BuildableDefinition, pos: Vector3, rot: float) -> AABB:
	var fx := d.footprint.x
	var fz := d.footprint.z
	var a := deg_to_rad(rot)
	var ex := absf(cos(a)) * fx + absf(sin(a)) * fz
	var ez := absf(sin(a)) * fx + absf(cos(a)) * fz
	var y0 := pos.y
	var h := d.footprint.y
	if d.placement == BuildableDefinition.Placement.FOUNDATION:
		y0 = pos.y - FOUNDATION_DEPTH
		h = FOUNDATION_DEPTH
	return AABB(Vector3(pos.x - ex * 0.5, y0, pos.z - ez * 0.5), Vector3(ex, h, ez))


# ================================================================== validation
## Resolves where `def` would go for an aim point and checks every rule.
## Returns {ok, reason, pos, rot, slot, on}. `ignore` = record id being moved.
func validate(def: BuildableDefinition, aim: Vector3, rot: float, ignore := "") -> Dictionary:
	var res := {"ok": false, "reason": "", "pos": aim, "rot": rot, "slot": "", "on": ""}
	if def == null:
		res.reason = "Unknown piece"
		return res
	var P := BuildableDefinition.Placement
	match def.placement:
		P.FOUNDATION:
			_resolve_foundation(def, aim, res, ignore)
		P.EDGE, P.DOOR:
			_resolve_edge(def, aim, res, ignore)
		P.CELL_UPPER:
			_resolve_upper(def, aim, res, ignore)
		P.STAIRS:
			_resolve_stairs(def, aim, rot, res, ignore)
		_:
			_resolve_free(def, aim, rot, res, ignore)
	if res.reason != "":
		return res
	var pos: Vector3 = res.pos
	if frontier_reserved.is_valid() and frontier_reserved.call(pos):
		res.reason = "Keep this route clear"
		return res
	if not bounds.has_point(Vector2(pos.x, pos.z)) and not is_underground_at(pos):
		res.reason = "Outside the buildable area"
		return res
	for z in protected_zones:
		if Vector2(pos.x, pos.z).distance_to(z[0]) < float(z[1]):
			res.reason = "This place is protected"
			return res
	if player and def.required_level > player.progression.level:
		res.reason = "Requires level %d" % def.required_level
		return res
	if not free_build and blueprint_check.is_valid():
		var bp: String = blueprint_check.call(def.id)
		if bp != "":
			res.reason = bp
			return res
	var clash := _record_clash(def, pos, float(res.rot), ignore)
	if clash != "":
		res.reason = clash
		return res
	var phys := _physics_clear(def, pos, float(res.rot), ignore)
	if phys != "":
		res.reason = phys
		return res
	res.ok = true
	return res


func _resolve_foundation(def: BuildableDefinition, aim: Vector3, res: Dictionary, ignore: String) -> void:
	var c := cell_of(aim)
	var key := "f:%d:%d" % [c.x, c.y]
	if _slots.has(key) and _slots[key] != ignore:
		res.reason = "There is already a foundation here"
		return
	var cc := cell_center(c)
	var lo := INF
	var hi := -INF
	for o in [Vector2(-0.9, -0.9), Vector2(0.9, -0.9), Vector2(-0.9, 0.9), Vector2(0.9, 0.9), Vector2.ZERO]:
		var g := ground_at(Vector3(cc.x + o.x, 0, cc.y + o.y))
		if g.is_empty():
			res.reason = "No solid ground here"
			return
		if float(g.y) < water_y + 0.08:
			res.reason = "Can't build in water"
			return
		lo = minf(lo, g.y)
		hi = maxf(hi, g.y)
	var top := ceilf((hi + MIN_FOUNDATION_RISE) * 4.0) / 4.0
	# line up with a neighbouring foundation when the ground allows it
	for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nr := _slot_record("f:%d:%d" % [c.x + n.x, c.y + n.y])
		if not nr.is_empty() and String(nr.id) != ignore:
			var t := float(nr.pos[1])
			if t >= hi + 0.1 and t - lo <= FOUNDATION_DEPTH - 0.1:
				top = t
				break
	if top - lo > FOUNDATION_DEPTH - 0.1:
		res.reason = "Ground too steep"
		return
	res.pos = Vector3(cc.x, top, cc.y)
	res.rot = 0.0
	res.slot = key


func _resolve_edge(def: BuildableDefinition, aim: Vector3, res: Dictionary, ignore: String) -> void:
	var c := cell_of(aim)
	var e := edge_of(c, nearest_side(c, aim))
	var levels: Array = []
	for cell in edge_cells(e.key):
		for l in floor_levels(cell):
			if not levels.has(l):
				levels.append(l)
	levels.sort()
	if levels.is_empty():
		res.reason = "Walls need a foundation or floor"
		return
	var is_door := def.placement == BuildableDefinition.Placement.DOOR
	for l in levels:
		var key := "%s:%d" % [e.key, yq(l)]
		if is_door:
			var host := _slot_record(key)
			var hd := def_of(host) if not host.is_empty() else null
			if hd and hd.is_doorway and not (_slots.has("d:" + key) and _slots["d:" + key] != ignore):
				res.pos = Vector3(e.pos.x, l, e.pos.y)
				res.rot = e.rot
				res.slot = "d:" + key
				return
		elif not _slots.has(key) or _slots[key] == ignore:
			res.pos = Vector3(e.pos.x, l, e.pos.y)
			res.rot = e.rot
			res.slot = key
			return
	res.reason = "Doors go into a doorway" if is_door else "This edge is already built"


func _resolve_upper(def: BuildableDefinition, aim: Vector3, res: Dictionary, ignore: String) -> void:
	var c := cell_of(aim)
	var cc := cell_center(c)
	var heights: Array = []
	for y in _upper_heights_near(c):
		if not heights.has(y):
			heights.append(y)
	heights.sort()
	for y in heights:
		var key := "u:%d:%d:%d" % [c.x, c.y, yq(y)]
		if _slots.has(key) and _slots[key] != ignore:
			continue
		if _upper_supported(c, y, {ignore: true}):
			res.pos = Vector3(cc.x, y, cc.y)
			res.rot = 0.0
			res.slot = key
			return
	res.reason = "Roofs and upper floors need a wall below" if heights.is_empty() else "Needs support: build a wall under it"


## Candidate heights for an upper piece in/near cell c: wall tops around it.
func _upper_heights_near(c: Vector2i) -> Array:
	var out: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var cell := c + Vector2i(dx, dz)
			for side in 4:
				var ek: String = edge_of(cell, side).key
				for id in records:
					var r: Dictionary = records[id]
					var s := str(r.get("slot", ""))
					if s.begins_with(ek + ":"):
						out.append(float(r.pos[1]) + WALL_H)
	return out


## Upper piece support: a wall on one of the cell's edges at (y - WALL_H), or a
## neighbouring upper piece at the same height that itself rests on a wall
## (one cell of overhang).
func _upper_supported(c: Vector2i, y: float, excl: Dictionary, depth := 0) -> bool:
	for side in 4:
		var key := "%s:%d" % [edge_of(c, side).key, yq(y - WALL_H)]
		if _slots.has(key) and not excl.has(_slots[key]):
			return true
	if depth >= 1:
		return false
	for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var key := "u:%d:%d:%d" % [c.x + n.x, c.y + n.y, yq(y)]
		if _slots.has(key) and not excl.has(_slots[key]) and _upper_supported(c + n, y, excl, depth + 1):
			return true
	return false


func _resolve_stairs(def: BuildableDefinition, aim: Vector3, rot: float, res: Dictionary, ignore: String) -> void:
	var c := cell_of(aim)
	var cc := cell_center(c)
	for l in floor_levels(c):
		var key := "st:%d:%d:%d" % [c.x, c.y, yq(l)]
		if not _slots.has(key) or _slots[key] == ignore:
			res.pos = Vector3(cc.x, l, cc.y)
			res.rot = snappedf(rot, 90.0)
			res.slot = key
			return
	res.reason = "Stairs need a foundation or floor"


func _resolve_free(def: BuildableDefinition, aim: Vector3, rot: float, res: Dictionary, _ignore: String) -> void:
	var step := maxf(def.grid_step, 0.05)
	var p := Vector3(snappedf(aim.x, step), aim.y, snappedf(aim.z, step))
	res.rot = snappedf(rot, maxf(def.rotation_step, 1.0))
	var center := support_at(p)
	if center.is_empty():
		res.reason = "No solid ground here"
		return
	var P := BuildableDefinition.Placement
	var on_floor: bool = center.floor
	if on_floor and def.placement == P.GROUND:
		res.reason = "Build this outside"
		return
	if not on_floor and def.placement == P.FLOOR:
		res.reason = "Place this on a floor indoors"
		return
	if def.placement == P.WATER:
		if not center.water:
			res.reason = "Needs water"
			return
	elif center.water:
		res.reason = "Can't build in water"
		return
	var base: float = center.y
	# every corner of the footprint must rest on the same kind of support, level
	var a := deg_to_rad(res.rot)
	var hx := def.footprint.x * 0.45
	var hz := def.footprint.z * 0.45
	for o in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(-hx, hz), Vector2(hx, hz)]:
		var w := Vector2(o.x * cos(a) + o.y * sin(a), -o.x * sin(a) + o.y * cos(a))
		var s := support_at(Vector3(p.x + w.x, base, p.z + w.y))
		if s.is_empty() or bool(s.floor) != on_floor:
			res.reason = "Not enough room on this floor" if on_floor else "Uneven ground"
			return
		if absf(float(s.y) - base) > (0.05 if on_floor else MAX_SLOPE_FREE):
			res.reason = "Ground too steep"
			return
		if bool(s.water) and def.placement != P.WATER:
			res.reason = "Can't build in water"
			return
		base = maxf(base, float(s.y)) if not on_floor else base
	res.pos = Vector3(p.x, base, p.z)
	res.on = str(center.get("id", ""))
	res.slot = ""


## Logical overlap with other records (catches pieces added this frame, which the
## physics broadphase has not seen yet).
func _record_clash(def: BuildableDefinition, pos: Vector3, rot: float, ignore: String) -> String:
	if def.is_grid_piece() or not def.occupies:
		return ""
	var mine := _aabb_for(def, pos, rot).grow(-0.06)
	for id in records:
		if id == ignore:
			continue
		var r: Dictionary = records[id]
		var d := def_of(r)
		if d == null or not d.occupies or d.placement == BuildableDefinition.Placement.FOUNDATION:
			continue
		if d.placement == BuildableDefinition.Placement.CELL_UPPER and d.provides_floor and absf(float(r.pos[1]) - pos.y) < 0.05:
			continue  # standing on an upper floor
		if mine.intersects(_record_aabb(r, d)):
			return "Too close to %s" % d.display_name
	return ""


## Physics check against trees, rocks, the player and existing pieces.
func _physics_clear(def: BuildableDefinition, pos: Vector3, rot: float, ignore: String) -> String:
	if not is_inside_tree():
		return ""
	var space := get_world_3d().direct_space_state
	var sq := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	var size := def.footprint
	var y0 := pos.y + 0.08
	match def.placement:
		BuildableDefinition.Placement.FOUNDATION:
			size = Vector3(CELL * 0.85, 1.6, CELL * 0.85)
			y0 = pos.y + 0.05
		BuildableDefinition.Placement.EDGE, BuildableDefinition.Placement.DOOR:
			size = Vector3(CELL * 0.8, WALL_H - 0.3, 0.12)
			y0 = pos.y + 0.12
		BuildableDefinition.Placement.CELL_UPPER:
			size = Vector3(CELL * 0.85, 0.2, CELL * 0.85)
			y0 = pos.y + 0.08
		_:
			size = Vector3(maxf(def.footprint.x - 0.12, 0.1), maxf(def.footprint.y - 0.1, 0.1), maxf(def.footprint.z - 0.12, 0.1))
	if not def.occupies:
		size.y = 0.05
	box.size = size
	sq.shape = box
	sq.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), Vector3(pos.x, y0 + size.y * 0.5, pos.z))
	sq.collision_mask = 1 | 2
	var excl: Array[RID] = []
	if ignore != "" and nodes.has(ignore) and is_instance_valid(nodes[ignore]):
		excl.append((nodes[ignore] as Structure).get_rid())
	sq.exclude = excl
	for hit in space.intersect_shape(sq, 8):
		var col: Object = hit.collider
		if col is Node and (col as Node).name == &"Terrain":
			continue
		if col is Structure:
			var other := col as Structure
			# doors sit inside their doorway; open doors never block
			if def.placement == BuildableDefinition.Placement.DOOR and other.def.is_doorway:
				continue
			if def.is_grid_piece() and other.def.is_grid_piece():
				continue  # slots already guarantee grid pieces never overlap
			return "Too close to %s" % other.def.display_name
		if col is Player:
			return "You're standing in the way"
		return "Something is in the way"
	return ""


## Ground or floor under a point: {y, floor: bool, water: bool, id} or {}.
func support_at(p: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, p + Vector3.DOWN * 4.0, 1)
	for _i in 4:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col: Object = hit.collider
		var y := float((hit.position as Vector3).y)
		if col is Node and (col as Node).name == &"Terrain":
			return {"y": y, "floor": false, "water": y < water_y + 0.08, "id": ""}
		if col is Structure:
			var s := col as Structure
			var top := float(s.record.pos[1]) + s.def.floor_height
			if s.def.provides_floor and absf(y - top) < 0.08:
				return {"y": top, "floor": true, "water": false, "id": String(s.record.id)}
		# something else (a piece of furniture, a rock): look below it
		var ex: Array[RID] = q.exclude
		ex.append(hit.rid)
		q.exclude = ex
	return {}


## Terrain only (foundations dig into the ground).
func ground_at(p: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 30.0, p.z), Vector3(p.x, -10.0, p.z), 1)
	var ex: Array[RID] = []
	for _i in 6:
		q.exclude = ex
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		if hit.collider is Node and (hit.collider as Node).name == &"Terrain":
			return {"y": float((hit.position as Vector3).y)}
		ex.append(hit.rid)
	return {}


# ================================================================== costs
func can_afford(def: BuildableDefinition, inv: Inventory) -> bool:
	if free_build:
		return true
	if def.from_item and inv.count_item(def.from_item.id) < 1:
		return false
	for ing in def.materials:
		if ing.count_in(inv) < ing.quantity:
			return false
	return true


func missing_text(def: BuildableDefinition, inv: Inventory) -> String:
	var out: PackedStringArray = []
	if def.from_item and inv.count_item(def.from_item.id) < 1:
		out.append(def.from_item.display_name)
	for ing in def.materials:
		var have := ing.count_in(inv)
		if have < ing.quantity:
			out.append("%d %s" % [ing.quantity - have, ing.label()])
	return "Need " + ", ".join(out) if not out.is_empty() else ""


## Removes the cost from `inv` atomically; returns what was taken ([[id, qty]]) or
## null when the inventory could not pay (nothing removed).
func _pay(def: BuildableDefinition, inv: Inventory) -> Variant:
	if free_build:
		return []
	if not can_afford(def, inv):
		return null
	var before := inv.counts()
	var sim := inv.snapshot()
	if def.from_item and not sim.remove_item(def.from_item.id, 1):
		return null
	for ing in def.materials:
		if not ing.remove_from(sim):
			return null
	var after := sim.counts()
	inv.commit_from(sim)
	var taken: Array = []
	for id in before:
		var d := int(before[id]) - int(after.get(id, 0))
		if d > 0:
			taken.append([String(id), d])
	return taken


# ================================================================== mutations
## Validates again and places the piece, paying from `inv`. Returns
## {ok, reason, id}. Rapid repeats (double taps) are ignored.
func place(def: BuildableDefinition, aim: Vector3, rot: float, inv: Inventory) -> Dictionary:
	var now := Time.get_ticks_msec()
	if now - _last_place_ms < PLACE_COOLDOWN_MS:
		return {"ok": false, "reason": "", "id": ""}
	var v := validate(def, aim, rot)
	if not v.ok:
		return {"ok": false, "reason": v.reason, "id": ""}
	var paid: Variant = _pay(def, inv)
	if paid == null:
		return {"ok": false, "reason": missing_text(def, inv), "id": ""}
	_last_place_ms = now
	var id := "s%d" % _next
	_next += 1
	var pos: Vector3 = v.pos
	var rec := {"id": id, "def": String(def.id), "pos": [pos.x, pos.y, pos.z], "rot": float(v.rot),
		"hp": def.max_health, "slot": v.slot, "on": v.on, "paid": paid, "region": region_id}
	_add_record(rec)
	if player:
		player.progression.add_repeatable_xp(def.xp, "build_%s" % def.id, "build")
	return {"ok": true, "reason": "", "id": id}


func _add_record(rec: Dictionary) -> void:
	var id := String(rec.id)
	records[id] = rec
	var s := str(rec.get("slot", ""))
	if s != "":
		_slots[s] = id
	_instantiate(rec)
	changed.emit()


# Inventories and production belong to records, only the physical view is streamed.
func stream_views(geo: Geography, cells: Dictionary) -> void:
	for id in records:
		var rec: Dictionary = records[id]
		var pos := BuildMaterials.v3(rec.pos)
		if pos.z<Geography.GATE: continue
		if cells.has(geo.cell(pos)):
			if not nodes.has(id): _instantiate(rec)
		elif nodes.has(id):
			nodes[id].queue_free()
			nodes.erase(id)

func _instantiate(rec: Dictionary) -> void:
	var def := def_of(rec)
	if def == null:
		return
	var id := String(rec.id)
	if nodes.has(id) and is_instance_valid(nodes[id]):
		(nodes[id] as Node).free()
	var s := Structure.new()
	s.setup(def, rec, self)
	add_child(s)
	s.global_position = BuildMaterials.v3(rec.pos)
	s.rotation_degrees.y = float(rec.get("rot", 0.0))
	nodes[id] = s
	structure_added.emit(s)


func hook_container(chest: StorageChest) -> void:
	container_added.emit(chest)


func hook_station(st: CraftingStation) -> void:
	station_added.emit(st)


## Ids of pieces that would lose their support if `id` were removed.
func dependants(id: String) -> Array:
	var out: Array = []
	var excl := {id: true}
	for other in records:
		if other == id:
			continue
		if not _supported(records[other], excl):
			out.append(other)
	return out


func _supported(r: Dictionary, excl: Dictionary) -> bool:
	var d := def_of(r)
	if d == null:
		return true
	var s := str(r.get("slot", ""))
	var y := float(r.pos[1])
	var P := BuildableDefinition.Placement
	match d.placement:
		P.FOUNDATION:
			return true
		P.EDGE:
			var ek := s.substr(0, s.rfind(":"))
			for c in edge_cells(ek):
				if _has_floor(c, y, excl):
					return true
			return false
		P.DOOR:
			var host: String = _slots.get(s.substr(2), "")
			return host != "" and not excl.has(host)
		P.STAIRS:
			var p := s.split(":")
			return _has_floor(Vector2i(int(p[1]), int(p[2])), y, excl)
		P.CELL_UPPER:
			var q := s.split(":")
			return _upper_supported(Vector2i(int(q[1]), int(q[2])), y, excl)
	var on := str(r.get("on", ""))
	return on == "" or (records.has(on) and not excl.has(on))


func _has_floor(c: Vector2i, y: float, excl: Dictionary) -> bool:
	var f: String = _slots.get("f:%d:%d" % [c.x, c.y], "")
	if f != "" and not excl.has(f) and absf(float(records[f].pos[1]) - y) < 0.05:
		return true
	var u: String = _slots.get("u:%d:%d:%d" % [c.x, c.y, yq(y)], "")
	if u != "" and not excl.has(u):
		var d := def_of(records[u])
		return d != null and d.provides_floor
	return false


func can_demolish(id: String, inv: Inventory) -> String:
	if not records.has(id):
		return "Nothing to remove"
	var deps := dependants(id)
	if not deps.is_empty():
		var d := def_of(records[deps[0]])
		return "Remove the %s resting on it first" % (d.display_name if d else "piece")
	if containers.has(id) and (containers[id] as Inventory).used_slots() > 0:
		var sim := inv.snapshot()
		var c: Inventory = containers[id]
		for i in c.capacity:
			var st := c.get_slot(i)
			if st and not sim.add_stack(st):
				return "Empty it first: your bag can't hold its contents"
	var ps := ProductionService.get_state(id)
	if ps and not ps.is_empty():
		var sim2 := inv.snapshot()
		if not ps.refund_into(sim2, true):
			return "Collect its output first: your bag is full"
	return ""


## Removes a piece. Contents go to `inv` (never lost); materials are refunded by
## refund_fraction x remaining health of what was actually paid. Overflow of the
## refund drops at the player's feet. Returns {ok, reason, refund}.
func demolish(id: String, inv: Inventory) -> Dictionary:
	var why := can_demolish(id, inv)
	if why != "":
		return {"ok": false, "reason": why, "refund": []}
	var rec: Dictionary = records[id]
	var def := def_of(rec)
	if containers.has(id):
		var c: Inventory = containers[id]
		var sim := inv.snapshot()
		for i in c.capacity:
			var st := c.get_slot(i)
			if st:
				sim.add_stack(st)
		inv.commit_from(sim)
		containers.erase(id)
	var ps := ProductionService.get_state(id)
	if ps:
		ps.refund_into(inv, false)
		ProductionService.remove_state(id)
	var refund := refund_for(rec, def)
	var dropped := 0
	for e in refund:
		var it := Registry.get_item(StringName(str(e[0])))
		if it:
			var left := inv.add_item(it, int(e[1]))
			if left > 0 and player:
				dropped += left
				WorldDrop.spawn(get_parent(), it, left, player.global_position, RandomNumberGenerator.new())
	_remove_record(id)
	return {"ok": true, "reason": "", "refund": refund, "dropped": dropped}


func refund_for(rec: Dictionary, def: BuildableDefinition) -> Array:
	var frac := def.refund_fraction if def else 0.5
	var hp := float(rec.get("hp", def.max_health if def else 1)) / float(maxi(def.max_health if def else 1, 1))
	var out: Array = []
	for e in rec.get("paid", []):
		if e is Array and e.size() == 2:
			var q := floori(int(e[1]) * frac * clampf(hp, 0.0, 1.0) + 0.0001)
			if q > 0:
				out.append([str(e[0]), q])
	return out


func _remove_record(id: String) -> void:
	var rec: Dictionary = records.get(id, {})
	var s := str(rec.get("slot", ""))
	if s != "" and _slots.get(s, "") == id:
		_slots.erase(s)
	records.erase(id)
	if nodes.has(id):
		if is_instance_valid(nodes[id]):
			(nodes[id] as Node).queue_free()
		nodes.erase(id)
	structure_removed.emit(id)
	changed.emit()


## Moves/rotates an existing piece (keeps contents, health and cost record).
func relocate(id: String, aim: Vector3, rot: float) -> Dictionary:
	if not records.has(id):
		return {"ok": false, "reason": "Nothing to move"}
	if not dependants(id).is_empty():
		return {"ok": false, "reason": "Other pieces rest on it"}
	var rec: Dictionary = records[id]
	var def := def_of(rec)
	var v := validate(def, aim, rot, id)
	if not v.ok:
		return {"ok": false, "reason": v.reason}
	var old := str(rec.get("slot", ""))
	if old != "" and _slots.get(old, "") == id:
		_slots.erase(old)
	var pos: Vector3 = v.pos
	rec.pos = [pos.x, pos.y, pos.z]
	rec.rot = float(v.rot)
	rec.slot = v.slot
	rec.on = v.on
	if str(v.slot) != "":
		_slots[v.slot] = id
	_instantiate(rec)
	changed.emit()
	return {"ok": true, "reason": ""}


## Repair cost: half the first material, scaled by missing health (at least 1).
func repair_cost(id: String) -> Array:
	var rec := record(id)
	var def := def_of(rec) if not rec.is_empty() else null
	if def == null or int(rec.get("hp", 0)) >= def.max_health:
		return []
	var missing := 1.0 - float(rec.hp) / def.max_health
	if def.materials.is_empty():
		return []
	var ing: RecipeIngredient = def.materials[0]
	return [ing, maxi(1, ceili(ing.quantity * 0.5 * missing))]


func repair(id: String, inv: Inventory) -> Dictionary:
	var cost := repair_cost(id)
	if cost.is_empty():
		return {"ok": false, "reason": "Nothing to repair"}
	var ing: RecipeIngredient = cost[0]
	if ing.count_in(inv) < int(cost[1]):
		return {"ok": false, "reason": "Need %d %s" % [cost[1], ing.label()]}
	var tmp := RecipeIngredient.new()
	tmp.item = ing.item
	tmp.tag = ing.tag
	tmp.quantity = int(cost[1])
	if not tmp.remove_from(inv):
		return {"ok": false, "reason": "Need %d %s" % [cost[1], ing.label()]}
	var rec: Dictionary = records[id]
	rec.hp = def_of(rec).max_health
	return {"ok": true, "reason": ""}


func damage(id: String, amount: int) -> void:
	if records.has(id):
		records[id].hp = maxi(int(records[id].hp) - amount, 1)


# ================================================================== per frame
func _process(delta: float) -> void:
	_indoor_poll -= delta
	if _indoor_poll > 0.0 or player == null:
		return
	_indoor_poll = 0.12
	var p := player.global_position
	# underground the camera-side rock is cut the same way as house walls
	var inside := (not records.is_empty() and is_indoors(p)) or is_underground_at(p) \
			or (indoor_check.is_valid() and bool(indoor_check.call(p)))
	if inside != _indoors or inside:
		_indoors = inside
		RenderingServer.global_shader_parameter_set(&"build_cut", Vector4(p.x, p.y, p.z, 1.0 if inside else 0.0))
		var cam := get_viewport().get_camera_3d()
		if cam:
			var f := -cam.global_basis.z
			RenderingServer.global_shader_parameter_set(&"build_cut_fwd", Vector2(f.x, f.z).normalized())


func indoors() -> bool:
	return _indoors


# ================================================================== persistence
func to_dict() -> Dictionary:
	var out: Array = []
	for id in records:
		var r: Dictionary = (records[id] as Dictionary).duplicate(true)
		if containers.has(id):
			r["inv"] = (containers[id] as Inventory).to_dict()
		out.append(r)
	return {"next": _next, "records": out}


## Rebuilds everything from saved records. Unknown definitions are kept in the
## data (so content removed in an update comes back if it returns) but not shown.
func load_dict(d: Dictionary) -> void:
	clear()
	_next = maxi(int(d.get("next", 1)), 1)
	var pending: Array = []
	for r in d.get("records", []):
		if not r is Dictionary:
			continue
		var rec: Dictionary = (r as Dictionary).duplicate(true)
		var id := str(rec.get("id", ""))
		if id == "" or records.has(id):
			continue
		rec.id = id
		var def := def_of(rec)
		rec.rot = float(rec.get("rot", 0.0))
		rec.slot = str(rec.get("slot", ""))
		rec.on = str(rec.get("on", ""))
		if not rec.get("paid") is Array:
			rec.paid = []
		if def:
			rec.hp = clampi(int(rec.get("hp", def.max_health)), 1, def.max_health)
			if def.container_slots > 0:
				var inv := Inventory.new(def.container_slots, 0)
				inv.accept_filter = filter_for(def.container_filter)
				containers[id] = inv
				if rec.get("inv") is Dictionary:
					inv.load_dict(rec["inv"], Registry.item_resolver())
		rec.erase("inv")
		if rec.slot != "":
			if _slots.has(rec.slot):
				continue  # corrupted duplicate slot: first one wins
			_slots[rec.slot] = id
		records[id] = rec
		var n := id.trim_prefix("s")
		if n.is_valid_int():
			_next = maxi(_next, int(n) + 1)
		pending.append(rec)
	for rec in pending:
		_instantiate(rec)
	changed.emit()


func clear() -> void:
	for id in nodes:
		if is_instance_valid(nodes[id]):
			(nodes[id] as Node).free()
	nodes.clear()
	records.clear()
	containers.clear()
	_slots.clear()
	_next = 1
	RenderingServer.global_shader_parameter_set(&"build_cut", Vector4.ZERO)
	_indoors = false
