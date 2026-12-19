class_name Progression
extends Node
## Player level and experience (levels 1-10, curve from ProgressionTable).
##
## Anti-farming: repeatable sources (gathering, killing the same enemy type) pay full
## XP only for the first few events inside a rolling window, then decay towards zero,
## and recover over time. One-time sources (discoveries, first craft of a recipe) are
## keyed and can only ever pay once.

signal xp_changed(xp: int, needed: int, level: int)
signal leveled_up(level: int)
signal xp_gained(amount: int, source: String)

## Events per source key that pay full XP inside the window.
const FARM_FREE_EVENTS := 6
## Seconds for one "use" of a source key to be forgotten.
const FARM_RECOVER_SECONDS := 45.0

@export var table: ProgressionTable

var level := 1
var xp := 0
var stats: CharacterStats
var _once: Dictionary = {}      # one-time keys already rewarded
var _farm: Dictionary = {}      # repeatable key -> recent event count (float, decays)


func _ready() -> void:
	if table == null:
		table = ProgressionTable.new()


func setup(p_stats: CharacterStats) -> void:
	stats = p_stats
	_apply_level_bonuses()


func _process(delta: float) -> void:
	if _farm.is_empty():
		return
	for k in _farm.keys():
		_farm[k] = float(_farm[k]) - delta / FARM_RECOVER_SECONDS
		if _farm[k] <= 0.0:
			_farm.erase(k)


func xp_needed() -> int:
	return table.xp_needed(level)


func is_max_level() -> bool:
	return level >= table.max_level()


## Multiplier for a repeatable source: 1.0 for the first events, then decays to 0.
func farm_factor(key: String) -> float:
	var n := float(_farm.get(key, 0.0))
	if n < FARM_FREE_EVENTS:
		return 1.0
	return clampf(1.0 - (n - FARM_FREE_EVENTS + 1.0) * 0.25, 0.0, 1.0)


## Repeatable XP (enemy kills, gathering). Returns XP actually granted.
func add_repeatable_xp(amount: int, key: String, source := "") -> int:
	var f := farm_factor(key)
	_farm[key] = float(_farm.get(key, 0.0)) + 1.0
	var granted := int(floor(amount * f))
	return add_xp(granted, source if source != "" else key)


## One-time XP (discoveries, first craft). Returns XP granted (0 if already claimed).
func add_once_xp(amount: int, key: String, source := "") -> int:
	if _once.has(key):
		return 0
	_once[key] = true
	return add_xp(amount, source if source != "" else key)


func claimed_keys() -> Array:
	return _once.keys()


func has_claimed(key: String) -> bool:
	return _once.has(key)


func add_xp(amount: int, source := "") -> int:
	if amount <= 0 or is_max_level():
		return 0
	xp += amount
	xp_gained.emit(amount, source)
	while not is_max_level() and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		_apply_level_bonuses()
		leveled_up.emit(level)
	if is_max_level():
		xp = 0
	xp_changed.emit(xp, xp_needed(), level)
	return amount


func _apply_level_bonuses() -> void:
	if stats:
		stats.set_modifier(&"level", table.bonuses_for(level))


func to_dict() -> Dictionary:
	return {"level": level, "xp": xp, "once": _once.keys()}


func load_dict(d: Dictionary) -> void:
	level = clampi(int(d.get("level", 1)), 1, table.max_level())
	xp = clampi(int(d.get("xp", 0)), 0, maxi(table.xp_needed(level) - 1, 0))
	_once.clear()
	for k in d.get("once", []):
		_once[str(k)] = true
	_farm.clear()
	_apply_level_bonuses()
	xp_changed.emit(xp, xp_needed(), level)
