class_name BuildableDefinition
extends Resource
## Everything the construction system needs to know about one buildable piece.
## Create a .tres in res://data/buildables/ to add one (tools/build/build_data.gd
## generates the shipped set). Geometry is data too: `parts` lists boxes/quads
## with pixel materials, so most new pieces need no new scene or script.
##
## parts: Array of Dictionary
##   {"box": [sx, sy, sz], "at": [x, y, z], "mat": "planks", "rot": deg_y (opt),
##    "collide": true (default), "door": true (opt: the swinging leaf),
##    "light": [r, g, b, energy, range] (opt: an OmniLight at "at")}
##   {"quad": [sx, sz], "at": [...], "mat": "rug"}   flat decal on the floor
##   {"prop": "storage_chest"}                         an existing pixel sprite prop
## Coordinates are local metres, y up from the piece's base, before rotation.

enum Category { STRUCTURE, FURNITURE, STATION, STORAGE, DECOR }
## How the piece attaches. CELL/EDGE kinds snap to the 2 m building grid.
enum Placement {
	GROUND,      ## free (0.5 m grid) on terrain
	FLOOR,       ## free, only on a building floor (interior)
	ANY,         ## free, terrain or floor
	FOUNDATION,  ## grid cell on terrain, sets the floor level
	CELL_UPPER,  ## grid cell at wall-top level (roof, upper floor): needs a wall or a supported neighbour
	EDGE,        ## grid edge on a floor level (walls, fences on foundations)
	DOOR,        ## into a doorway edge
	STAIRS,      ## grid cell on a floor level
	WATER,       ## free, over water (hook: docks)
	FARMLAND,    ## free, only on tilled soil (hook: scarecrows)
}
enum Behaviour { NONE, DOOR, BED, CONTAINER, STATION, PRODUCTION, SEAT, LIGHT }

@export var id: StringName = &""
@export var display_name := ""
@export_multiline var description := ""
@export var icon: Texture2D
@export var category: Category = Category.STRUCTURE
@export var materials: Array[RecipeIngredient] = []
## Placeable item that places this piece instead of materials (campfire kit, chest).
@export var from_item: ItemDefinition
@export var placement: Placement = Placement.GROUND
## Bounding size in metres (x width, y height, z depth) used for validation.
@export var footprint := Vector3(1, 1, 1)
## Free placement grid step (metres).
@export var grid_step := 0.5
## Rotation step in degrees (90 for structures, 15 for decorations).
@export var rotation_step := 90.0
@export var max_health := 100
## Fraction of the original cost refunded on demolition (cost paid is recorded per
## piece, so refunds can never exceed what was spent).
@export_range(0.0, 1.0) var refund_fraction := 0.5
@export var required_level := 1
## Progression flags needed (empty = always available).
@export var unlocks := PackedStringArray()
@export var behaviour: Behaviour = Behaviour.NONE
## CONTAINER: slots; PRODUCTION/STATION: station id.
@export var container_slots := 0
## Container accepts: &"" any, &"materials", &"food".
@export var container_filter: StringName = &""
@export var station_id: StringName = &""
## Interior support: pieces standing on this piece's top (foundations, platforms).
@export var provides_floor := false
## Height of the walkable top above the base (foundations, platforms).
@export var floor_height := 0.0
## Doorway edges accept a door.
@export var is_doorway := false
## Blocks enemies/regrowth etc. (occupancy). Rugs do not.
@export var occupies := true
@export var parts: Array = []
@export var sort_order := 0
@export var xp := 2


func is_grid_piece() -> bool:
	return placement in [Placement.FOUNDATION, Placement.CELL_UPPER, Placement.EDGE, Placement.DOOR, Placement.STAIRS]


func is_edge_piece() -> bool:
	return placement in [Placement.EDGE, Placement.DOOR]


func cost_text(inv: Inventory = null) -> String:
	var parts_txt: PackedStringArray = []
	if from_item:
		parts_txt.append("1 %s" % from_item.display_name)
	for ing in materials:
		var have := ing.count_in(inv) if inv else -1
		parts_txt.append("%s %d%s" % [ing.label(), ing.quantity, "" if have < 0 else " (%d)" % have])
	return ", ".join(parts_txt)
