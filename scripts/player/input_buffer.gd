class_name InputBuffer
extends RefCounted
## Remembers the last combat command for a short window so a press made slightly
## early (during a swing or a roll) still happens. Uses real time: hit-stop slows the
## game clock but must not expire buffered presses.

const WINDOW_MS := 320

var _action: StringName = &""
var _at := 0


func push(action: StringName) -> void:
	_action = action
	_at = Time.get_ticks_msec()


func peek(action: StringName) -> bool:
	return _action == action and Time.get_ticks_msec() - _at <= WINDOW_MS


func consume(action: StringName) -> bool:
	if peek(action):
		_action = &""
		return true
	return false


func clear() -> void:
	_action = &""
