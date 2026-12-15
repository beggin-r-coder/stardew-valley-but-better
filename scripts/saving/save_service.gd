class_name SaveService
extends RefCounted
## Versioned JSON save files in user://saves/.
##
## * Plain JSON only - no Object/Resource deserialisation (no code-injection risk).
## * Safe replacement: write to <file>.tmp, verify it parses, keep the previous
##   save as <file>.bak, then rename into place.
## * Validation + migration hooks; corrupted primary saves fall back to the backup.

const SAVE_VERSION := 2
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
	if FileAccess.file_exists(final_path):
		if FileAccess.file_exists(final_path + ".bak"):
			dir.remove(final_path + ".bak")
		dir.rename(final_path, final_path + ".bak")
	var err := dir.rename(tmp_path, final_path)
	if err != OK:
		push_error("SaveService: rename failed (%s)" % err)
		return Status.WRITE_FAILED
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
	data["save_version"] = maxi(v, SAVE_VERSION)
	_sanitize(data)
	return data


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
	return json.data
