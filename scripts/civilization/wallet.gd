class_name Wallet
extends RefCounted
## The player's gold. Integer only, never negative, capped (no overflow), changed
## only through add()/spend() so every source and sink is accounted for
## (`ledger` totals by reason feed the economy balance report and the debug panel).

signal changed(gold: int, delta: int, reason: String)

const DEFAULT_MAX := 9999999

var gold := 0
var max_gold := DEFAULT_MAX
## reason -> net total this session/save (positive = source, negative = sink)
var ledger: Dictionary = {}


func can_afford(amount: int) -> bool:
	return amount >= 0 and gold >= amount


## Adds gold (clamped at max_gold). Returns the amount actually added.
func add(amount: int, reason := "") -> int:
	if amount <= 0:
		return 0
	var room := max_gold - gold
	var added := mini(amount, room)
	if added <= 0:
		return 0
	gold += added
	_log(reason, added)
	changed.emit(gold, added, reason)
	return added


## Removes gold if the whole amount is available (atomic: all or nothing).
func spend(amount: int, reason := "") -> bool:
	if amount < 0 or amount > gold:
		return false
	if amount == 0:
		return true
	gold -= amount
	_log(reason, -amount)
	changed.emit(gold, -amount, reason)
	return true


func _log(reason: String, delta: int) -> void:
	var k := reason.get_slice(":", 0) if reason != "" else "other"
	ledger[k] = int(ledger.get(k, 0)) + delta


func to_dict() -> Dictionary:
	return {"gold": gold, "ledger": ledger.duplicate()}


func load_dict(d: Dictionary, default_gold := 0) -> void:
	gold = clampi(int(d.get("gold", default_gold)), 0, max_gold)
	ledger = d.get("ledger", {}).duplicate() if d.get("ledger") is Dictionary else {}
	changed.emit(gold, 0, "load")
