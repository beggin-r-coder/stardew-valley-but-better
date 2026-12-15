class_name WorldSimulation
extends Node
## The one place persistent world state moves forward in time.
##
## Systems (farm plots, production stations, resource regrowth, survival, weather)
## register here with an interval in game hours and implement
##     simulate(from_hours: float, to_hours: float) -> void
## They are handed the whole elapsed span at once, so every system must be
## analytic over time (no per-frame accumulation, no per-object timers). This gives:
##  * no work at all for idle objects (one loop per interval, not per frame)
##  * sleeping = advance_hours(): the same code path, just a longer span
##  * pause: the node is PAUSABLE, so a paused tree freezes the world
##  * region unload: systems keep data in plain records, not in nodes, so state
##    continues to exist (and can be simulated) without instantiated scenes
##
## Absolute game time = (day - 1) * 24 + hour, from WorldTime (the single clock).
## Offline progress (time passing while the game is closed) is a policy switch,
## off by default: on load, systems resume from the saved clock.

signal advanced(from_hours: float, to_hours: float)

## Real seconds between checks for due systems (cheap: compares a few floats).
const POLL_SECONDS := 0.25
## Longest offline catch-up, if the policy is enabled.
const MAX_OFFLINE_HOURS := 72.0

@export var world_time: WorldTime
## When true, real time spent with the game closed is simulated on load.
var offline_progress := false

var _systems: Array[Dictionary] = []  # {obj, interval, last, name}
var _poll := 0.0


func _ready() -> void:
	add_to_group(&"world_simulation")


## Absolute game hours since day 1, 00:00.
func now() -> float:
	if world_time == null:
		return 0.0
	return (world_time.day - 1) * 24.0 + world_time.hour


## Real seconds per game hour (the clock's speed).
func seconds_per_hour() -> float:
	return (world_time.day_length_minutes * 60.0 / 24.0) if world_time else 40.0


func register(system: Object, interval_hours: float, label := "") -> void:
	for s in _systems:
		if s.obj == system:
			return
	_systems.append({"obj": system, "interval": maxf(interval_hours, 0.0), "last": now(),
		"name": label if label != "" else str(system)})


func unregister(system: Object) -> void:
	for i in range(_systems.size() - 1, -1, -1):
		if _systems[i].obj == system:
			_systems.remove_at(i)


func system_names() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _systems:
		out.append("%s (every %.2f h)" % [s.name, s.interval])
	return out


func _process(delta: float) -> void:
	_poll += delta
	if _poll < POLL_SECONDS:
		return
	_poll = 0.0
	tick()


## Runs every system whose interval has elapsed.
func tick() -> void:
	var t := now()
	for s in _systems:
		var last: float = s.last
		if t < last:  # clock moved backwards (load / new game): resync, never rewind state
			s.last = t
			continue
		if t - last >= s.interval and is_instance_valid(s.obj):
			s.last = t
			s.obj.call(&"simulate", last, t)


## Brings every system up to the current clock immediately (before saving,
## after sleeping, before reading state in tests).
func flush() -> void:
	var t := now()
	for s in _systems:
		if is_instance_valid(s.obj) and t > float(s.last):
			var last: float = s.last
			s.last = t
			s.obj.call(&"simulate", last, t)
		elif t < float(s.last):
			s.last = t


## The only way game time jumps: sleeping, debug "advance time". Moves the clock and
## simulates the whole span in one pass per system.
func advance_hours(hours: float) -> void:
	if hours <= 0.0 or world_time == null:
		return
	flush()
	var from := now()
	world_time.advance(hours)
	flush()
	advanced.emit(from, now())


## After loading a save: systems continue from the loaded clock (no catch-up for
## the time the save sat on disk unless offline_progress is enabled).
func resync(saved_unix := 0.0) -> void:
	var t := now()
	for s in _systems:
		s.last = t
	if offline_progress and saved_unix > 0.0:
		var real := Time.get_unix_time_from_system() - saved_unix
		if real > 0.0:
			advance_hours(minf(real / seconds_per_hour(), MAX_OFFLINE_HOURS))
