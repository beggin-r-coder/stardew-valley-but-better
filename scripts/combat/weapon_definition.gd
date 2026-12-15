class_name WeaponDefinition
extends ItemDefinition
## A wieldable item: swords, axes and pickaxes are all weapons (axes and pickaxes
## additionally keep their gathering tool_type / tool_efficiency from ItemDefinition).
## Everything about how the weapon fights is data: base numbers here, the move list in
## light_combo / heavy_attack (AttackDefinition resources).

enum Visual { SWORD, AXE, PICKAXE }

@export_group("Weapon")
@export var weapon_visual: Visual = Visual.SWORD
@export var damage := 8.0
## Multiplies the speed of every phase (1.2 = 20 % faster swings).
@export_range(0.5, 2.0) var attack_speed := 1.0
## Added to each attack's range.
@export var range_bonus := 0.0
## Multiplies each attack's stamina cost.
@export_range(0.0, 3.0) var stamina_multiplier := 1.0
## Weapon palette: 5 head/blade tones (dark->light), head outline, 5 haft tones, haft outline.
@export var palette: PackedColorArray = PackedColorArray()
@export var light_combo: Array[AttackDefinition] = []
@export var heavy_attack: AttackDefinition


func is_weapon() -> bool:
	return true


func attack_for(step: int) -> AttackDefinition:
	if light_combo.is_empty():
		return null
	return light_combo[clampi(step, 0, light_combo.size() - 1)]


func visual_name() -> StringName:
	return [&"sword", &"axe", &"pick"][weapon_visual]
