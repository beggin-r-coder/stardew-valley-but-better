class_name WorldTime
extends Node
## In-game clock (hours 0-24). Designed as the single time source for future NPC
## schedules and enemy spawning: listen to `time_changed` / `phase_changed`.

signal time_changed(hour: float)
signal phase_changed(phase: StringName)
## A new day began (also on load). Seasons follow from the day (see Seasons).
signal day_changed(day: int)

const PHASES := [[5.0, &"night"], [7.0, &"dawn"], [11.0, &"morning"], [16.5, &"afternoon"], [19.5, &"sunset"], [21.0, &"dusk"], [24.0, &"night"]]

## Real-time minutes for a full 24h cycle.
@export_range(1.0, 120.0) var day_length_minutes := 16.0
@export_range(0.0, 24.0) var hour := 8.5
@export var paused := false
@export var day := 1

var phase: StringName = &""


func _ready() -> void:
	add_to_group(&"world_time")


## Night for gameplay purposes (spawns, loot conditions): dusk to dawn.
func is_night() -> bool:
	return hour >= 20.5 or hour < 5.5


func _process(delta: float) -> void:
	# The clock always runs (crops, stations and survival depend on it). With static
	# lighting (Low preset) DayNightController just updates the light less often.
	if paused:
		return
	advance(delta * 24.0 / (day_length_minutes * 60.0))


func advance(hours: float) -> void:
	hour += hours
	var d0 := day
	while hour >= 24.0:
		hour -= 24.0
		day += 1
	_emit()
	if day != d0:
		day_changed.emit(day)


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_emit()


func _emit() -> void:
	time_changed.emit(hour)
	var p := phase_for(hour)
	if p != phase:
		phase = p
		phase_changed.emit(phase)


static func phase_for(h: float) -> StringName:
	for e in PHASES:
		if h < e[0]:
			return e[1]
	return &"night"


func time_text() -> String:
	var hh := int(hour)
	return "%02d:%02d" % [hh, int((hour - hh) * 60.0)]


func clock_text() -> String:
	var hh := int(hour)
	var mm := int((hour - hh) * 60.0)
	return "Day %d  %02d:%02d" % [day, hh, mm]


func to_dict() -> Dictionary:
	return {"hour": hour, "day": day, "paused": paused}


func load_dict(d: Dictionary) -> void:
	hour = clampf(float(d.get("hour", 8.5)), 0.0, 23.999)
	day = maxi(1, int(d.get("day", 1)))
	paused = bool(d.get("paused", false))
	_emit()
	day_changed.emit(day)
