class_name WeaponPalettes
extends RefCounted
## Named 12-colour weapon palettes (see pixel_sprite.gdshader weapon_palette):
## [0-4] head/blade tones dark->light, [5] head outline, [6-10] haft tones, [11] haft outline.

const DEFAULT := [Color("3c3c44"), Color("57575e"), Color("787674"), Color("9c978e"), Color("c4beb2"), Color("1c1c22"),
	Color("3a2418"), Color("5a3a26"), Color("7a5234"), Color("94683e"), Color("ae8250"), Color("1e120c")]


static func make(head: Array, head_outline: String, haft: Array, haft_outline: String) -> PackedColorArray:
	var out := PackedColorArray()
	for h in head:
		out.append(Color(h))
	out.append(Color(head_outline))
	for h in haft:
		out.append(Color(h))
	out.append(Color(haft_outline))
	return out


static func wood_head() -> Array:
	return ["5a3a22", "7a5230", "9c6c3e", "b8884f", "d4a86a"]


static func stone_head() -> Array:
	return ["3c3c44", "57575e", "787674", "9c978e", "c4beb2"]


static func iron_head() -> Array:
	return ["383c44", "5a606a", "868c96", "bcc2ca", "eef2f6"]


static func leather_grip() -> Array:
	return ["2e1c14", "4a2e1e", "66402a", "825636", "9c6c44"]


static func wood_haft() -> Array:
	return ["36211a", "5a3a22", "7a5230", "9c6c3e", "b8884f"]
