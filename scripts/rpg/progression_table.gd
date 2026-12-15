class_name ProgressionTable
extends Resource
## Data-driven level curve and per-level stat growth (levels 1..max_level).

## xp_to_next[i] = XP needed to go from level i+1 to level i+2.
@export var xp_to_next: PackedInt32Array = PackedInt32Array([60, 110, 170, 240, 330, 440, 570, 720, 900])
## Bonus per level gained above 1 (CharacterStats keys).
@export var growth_per_level: Dictionary = {"max_health": 10.0, "max_stamina": 6.0, "attack": 1.0, "defense": 0.5}
## XP rewards by source kind.
@export var xp_rewards: Dictionary = {
	"discovery": 40, "first_craft": 15, "gather": 2, "chop": 4, "mine": 4,
}


func max_level() -> int:
	return xp_to_next.size() + 1


func xp_needed(level: int) -> int:
	if level < 1 or level >= max_level():
		return 0
	return xp_to_next[level - 1]


func bonuses_for(level: int) -> Dictionary:
	var out := {}
	var n := clampi(level, 1, max_level()) - 1
	for k in growth_per_level:
		out[k] = float(growth_per_level[k]) * n
	return out
