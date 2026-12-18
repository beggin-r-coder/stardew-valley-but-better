class_name SaveService
extends RefCounted
## Versioned JSON save files in user://saves/.
##
## * Plain JSON only - no Object/Resource deserialisation (no code-injection risk).
## * Safe replacement: write to <file>.tmp, verify it parses, keep the previous
##   save as <file>.bak, then rename into place.
## * Validation + migration hooks; corrupted primary saves fall back to the backup.

const SAVE_VERSION := 4
const SAVE_DIR := "user://saves"
const DEFAULT_SLOT := "slot_1"
const MAX_FILE_BYTES := 4 * 1024 * 1024

enum Status { OK, NOT_FOUND, CORRUPTED, RECOVERED_FROM_BACKUP, WRITE_FAILED, TOO_NEW }


static func path_for(slot: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, slot]


static func has_save(slot: String = DEFAULT_SLOT) -> bool:
	return FileAccess.file_exists(path_for(slot)) or FileAccess.file_exists(path_for(slot) + ".bak")


static func save(data: Dictionary, slot: String = DEFAULT_SLOT) -> Status:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var payload := data.duplicate(true)
	payload["save_version"] = SAVE_VERSION
	payload["saved_unix"] = int(Time.get_unix_time_from_system())
	payload["game_version"] = str(ProjectSettings.get_setting("application/config/version", "0"))
	if payload.has("frontier") and not write_regions(payload.frontier,slot):
		return Status.WRITE_FAILED
	var text := JSON.stringify(payload, "\t")
	var final_path := path_for(slot)
	var tmp_path := final_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_error("SaveService: cannot open %s (%s)" % [tmp_path, FileAccess.get_open_error()])
		return Status.WRITE_FAILED
	f.store_string(text)
	f.close()
	# verify what actually hit the disk before replacing the good save
	if _read_and_validate(tmp_path).is_empty():
		push_error("SaveService: verification of temp save failed")
		return Status.WRITE_FAILED
	var dir := DirAccess.open(SAVE_DIR)
	if FileAccess.file_exists(final_path) and not _read_and_validate(final_path).is_empty():
		# Never overwrite a recoverable backup with a damaged primary.
		if dir.rename(final_path, final_path + ".bak")!=OK: return Status.WRITE_FAILED
	var err := dir.rename(tmp_path, final_path)
	if err != OK:
		push_error("SaveService: rename failed (%s)" % err)
		return Status.WRITE_FAILED
	prune_regions(slot)
	return Status.OK


## Returns [Status, Dictionary]. The dictionary is empty unless status is OK/RECOVERED.
static func load_save(slot: String = DEFAULT_SLOT) -> Array:
	var p := path_for(slot)
	if not FileAccess.file_exists(p) and not FileAccess.file_exists(p + ".bak"):
		return [Status.NOT_FOUND, {}]
	var data := _read_and_validate(p)
	if not data.is_empty():
		if int(data.get("save_version", 0)) > SAVE_VERSION:
			return [Status.TOO_NEW, {}]
		return [Status.OK, migrate(data)]
	push_warning("SaveService: primary save invalid, trying backup")
	data = _read_and_validate(p + ".bak")
	if not data.is_empty():
		return [Status.RECOVERED_FROM_BACKUP, migrate(data)]
	return [Status.CORRUPTED, {}]


static func delete_save(slot: String = DEFAULT_SLOT) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var p: String = path_for(slot) + suffix
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	prune_regions(slot)


## Upgrades older save layouts in-place. Add a branch per version bump.
static func migrate(data: Dictionary) -> Dictionary:
	var v := int(data.get("save_version", 1))
	if v < 2:
		# v2 (Phase 2): the player gains progression, equipment and a checkpoint.
		# Older saves start at level 1 with nothing equipped; every item they carried
		# (including the old wooden axe) stays in the bag and can be equipped later.
		var pl: Dictionary = data.get("player", {})
		if not pl.get("progression") is Dictionary:
			pl["progression"] = {"level": 1, "xp": 0, "once": []}
		if not pl.get("equipment") is Dictionary:
			pl["equipment"] = {}
		data["player"] = pl
		v = 2
	if v < 3:
		_migrate_v3(data)
		v = 3
	if v < 4:
		_migrate_v4(data)
		v = 4
	data["save_version"] = maxi(v, SAVE_VERSION)
	_sanitize(data)
	return data


## v4 (Phase 4): Willowbrook. Older saves gain an empty civilization block - the
## player starts with the default purse, no relationships, reputation or quests,
## and every merchant at full stock. Their position is always on the surface or in
## the mine (the village did not exist), so the location is kept as it was.
static func _migrate_v4(data: Dictionary) -> void:
	var w: Dictionary = data.get("world", {}) if data.get("world") is Dictionary else {}
	if not w.get("civ") is Dictionary:
		w["civ"] = {}
	data["world"] = w


## v3 (Phase 3): world simulation state (structures, farm, production, weather,
## mine), survival and buffs. Phase 2 placed chests and campfires become regular
## construction records so they can be moved/demolished like everything else; their
## contents and positions carry over unchanged.
static func _migrate_v3(data: Dictionary) -> void:
	var world: Dictionary = data.get("world", {}) if data.get("world") is Dictionary else {}
	var records: Array = []
	var regions: Dictionary = data.get("regions", {}) if data.get("regions") is Dictionary else {}
	var n := 0
	for rid in regions:
		var rs: Variant = regions[rid]
		if not rs is Dictionary:
			continue
		var keep: Array = []
		for e in (rs as Dictionary).get("placed", []):
			if not e is Dictionary:
				continue
			var item := str(e.get("item", ""))
			var map := {"storage_chest": "small_chest", "campfire_kit": "campfire"}
			if map.has(item) and e.get("pos") is Array and (e["pos"] as Array).size() == 3:
				n += 1
				var rec := {"id": "m%d" % n, "def": map[item], "pos": e["pos"], "rot": 0.0, "slot": "",
					"paid": [[item, 1]], "region": str(rid)}
				if item == "storage_chest" and e.get("state") is Dictionary:
					rec["inv"] = e["state"]
				records.append(rec)
			else:
				keep.append(e)
		(rs as Dictionary)["placed"] = keep
	var st: Dictionary = world.get("structures", {}) if world.get("structures") is Dictionary else {}
	var existing: Array = st.get("records", []) if st.get("records") is Array else []
	existing.append_array(records)
	st["records"] = existing
	st["next"] = maxi(int(st.get("next", 1)), 1)
	world["structures"] = st
	for k in ["farm", "production", "weather", "mine", "survival_world"]:
		if not world.get(k) is Dictionary:
			world[k] = {}
	data["world"] = world
	var pl: Dictionary = data.get("player", {})
	if not pl.get("survival") is Dictionary:
		pl["survival"] = {"hunger": 100.0, "fatigue": 0.0}
	if not pl.get("buffs") is Array:
		pl["buffs"] = []
	data["player"] = pl


## Repairs out-of-range values instead of rejecting the whole save.
static func _sanitize(data: Dictionary) -> void:
	var pl: Dictionary = data.get("player", {})
	var pr: Variant = pl.get("progression")
	if pr is Dictionary:
		var prd: Dictionary = pr
		prd["level"] = clampi(int(prd.get("level", 1)), 1, 10)
		prd["xp"] = maxi(int(prd.get("xp", 0)), 0)
		if not prd.get("once", []) is Array:
			prd["once"] = []
	if pl.has("equipment") and not pl["equipment"] is Dictionary:
		pl["equipment"] = {}
	var cp: Variant = pl.get("checkpoint")
	if cp != null and not (cp is Array and (cp as Array).size() == 3 and _finite_coords(cp)):
		pl.erase("checkpoint")
	var sv: Variant = pl.get("survival")
	if sv is Dictionary:
		(sv as Dictionary)["hunger"] = clampf(float((sv as Dictionary).get("hunger", 100.0)), 0.0, 100.0)
		(sv as Dictionary)["fatigue"] = clampf(float((sv as Dictionary).get("fatigue", 0.0)), 0.0, 100.0)
	var world: Variant = data.get("world")
	if world is Dictionary:
		var st: Variant = (world as Dictionary).get("structures")
		if st is Dictionary:
			var good: Array = []
			for r in (st as Dictionary).get("records", []):
				if r is Dictionary and r.get("pos") is Array and (r["pos"] as Array).size() == 3 \
						and _finite_coords(r["pos"]) and str(r.get("def", "")) != "" and str(r.get("id", "")) != "":
					good.append(r)
			(st as Dictionary)["records"] = good


static func _finite_coords(a: Array) -> bool:
	for c in a:
		if not (c is float or c is int) or is_nan(float(c)) or absf(float(c)) > 100000.0:
			return false
	return true


static func validate(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var d: Dictionary = data
	if not d.has("save_version") or not d.has("player") or not d.has("inventory"):
		return false
	if not d["player"] is Dictionary or not d["inventory"] is Dictionary:
		return false
	if d.has("frontier"):
		if not d.frontier is Dictionary: return false
		var f: Dictionary = d.frontier
		if typeof(f.get("width")) not in [TYPE_FLOAT,TYPE_INT]: return false
		if typeof(f.get("version")) not in [TYPE_FLOAT,TYPE_INT] or (int(f.version) < 1 or int(f.version) > Geography.VERSION) or int(f.width) not in [512,1024,2048]: return false
		if typeof(f.get("seed")) not in [TYPE_FLOAT,TYPE_INT]: return false
		for field in ["changes","caves","stops","seen"]:
			if not f.get(field) is Dictionary: return false
		for field in ["changes","caves"]:
			for state in f[field].values():
				if not state is Dictionary: return false
		for field in ["pin","shaft"]:
			if not f.get(field) is String: return false
		if not f.get("uid","") is String or typeof(f.get("created",0)) not in [TYPE_FLOAT,TYPE_INT]: return false
		if not f.get("name","") is String or not f.get("markets",{}) is Dictionary: return false
		if typeof(f.get("survival",1)) not in [TYPE_INT,TYPE_FLOAT]: return false
		if typeof(f.get("level",1)) not in [TYPE_INT,TYPE_FLOAT]: return false
		for id in f.seen:
			if "," in id and "_" not in id and (typeof(f.seen[id]) not in [TYPE_FLOAT,TYPE_INT] or int(f.seen[id]) not in range(7)): return false
		for b in f.stops.values():
			if typeof(b) not in [TYPE_FLOAT,TYPE_INT] or int(b)<0 or int(b)>6: return false
	var pos = d["player"].get("position")
	if not pos is Array or pos.size() != 3:
		return false
	for c in pos:
		if not (c is float or c is int) or is_nan(float(c)) or absf(float(c)) > 100000.0:
			return false
	return true


static func _read_and_validate(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE_BYTES:
		return {}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	if not validate(json.data):
		return {}
	if json.data.has("frontier"):
		var manifest: Dictionary = json.data.frontier
		var base := path.trim_suffix(".tmp").trim_suffix(".bak")+".regions/"
		var packed := {}
		if not manifest.get("regions",{}) is Dictionary: return {}
		for region in manifest.get("regions",{}):
			var digest: Variant = manifest.regions[region]
			if not digest is String or digest.length()!=64 or not digest.is_valid_hex_number(): return {}
			var part := FileAccess.open(base+digest,FileAccess.READ)
			if not part or part.get_length()>MAX_FILE_BYTES: return {}
			var raw := part.get_as_text()
			if raw.sha256_text()!=digest: return {}
			packed[region] = raw
		manifest["packed"] = packed
	return json.data


# Immutable region files are committed before the slot manifest. A crash cannot
# change any bytes referenced by the old primary or its backup.
static func region_for(id: String) -> String:
	var parts := id.split(",")
	if parts.size()!=2: return "legacy"
	return "%d,%d"%[floori(float(parts[0])/8),floori(float(parts[1])/8)]

static func write_regions(world: Dictionary,slot: String) -> bool:
	var base := path_for(slot)+".regions/"
	if DirAccess.make_dir_recursive_absolute(base)!=OK: return false
	var packed: Dictionary = world.get("packed",{})
	world.erase("packed")
	var updates := {}
	for field in ["changes","caves","markets"]:
		for id in world.get(field,{}):
			var cell: String = id if field!="changes" else id.get_slice("_",1)
			var region := region_for(cell)
			if not updates.has(region): updates[region] = {"changes":{},"caves":{},"markets":{}}
			updates[region][field][id] = world[field][id]
		world[field] = {}
	for region in updates: packed[region] = JSON.stringify(updates[region])
	var refs := {}
	for region in packed:
		var raw: String = packed[region]
		var digest := raw.sha256_text()
		refs[region] = digest
		var path := base+digest
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path)==digest: continue
		var tmp := FileAccess.open(path+".tmp",FileAccess.WRITE)
		if not tmp: return false
		tmp.store_string(raw)
		tmp.close()
		if FileAccess.get_sha256(path+".tmp")!=digest: return false
		if DirAccess.rename_absolute(path+".tmp",path)!=OK: return false
	world["regions"] = refs
	return true

static func prune_regions(slot: String) -> void:
	var base := path_for(slot)+".regions/"
	if not DirAccess.dir_exists_absolute(base): return
	var keep := {}
	for suffix in ["",".bak"]:
		var path: String = path_for(slot)+suffix
		if not FileAccess.file_exists(path): continue
		var meta := _read_and_validate(path)
		if meta.is_empty(): return
		for digest in meta.get("frontier",{}).get("regions",{}).values(): keep[digest] = true
	for file in DirAccess.get_files_at(base):
		if file.length()==64 and file.is_valid_hex_number() and not keep.has(file):
			DirAccess.remove_absolute(base+file)
