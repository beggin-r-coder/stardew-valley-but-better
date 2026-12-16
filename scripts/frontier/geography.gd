class_name Geography
extends RefCounted
## Immutable after construction. Workers only read numbers and build packed arrays.
const SIZE := 32
const GATE := 38
const EAST := 144
const VERSION := 1
# Name, ground, canopy, understory, harvest, encounter, merchant, density.
const BIOMES := [
	["Verdant Wilds","699647","tree_oak_round","fern","young_tree","forest_slime","tobias",23],
	["Golden Meadows","c0a749","tree_autumn","flowers_yellow","herb_plant","wild_boar","mira",8],
	["Frostpeak Highlands","9abaca","tree_pine_tall","grass_stones","iron_deposit","corrupted_spirit","garrick",12],
	["Sunscar Desert","db9956","boulder_b","pebbles","copper_deposit","wild_boar","lyra",6],
	["Mistfen Swamp","497867","tree_willow","reeds","berry_bush","forest_slime","elara",17],
	["Silvercoast","b9bf94","tree_cypress","flower_white","stone_node","wild_boar","finn",5],
	["Astral Grove","735b95","corrupted_tree","flowers_purple","crystal_deposit","corrupted_spirit","elara",16]
]
var world_seed: int
var width: int
var edge: PackedFloat32Array
var phase: float

func _init(value: int, extent: int, border := PackedFloat32Array()) -> void:
	world_seed = value
	width = extent
	edge = border
	phase = (value % 10007) * 0.0123

func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x+16)/SIZE), floori((p.z-GATE)/SIZE))

func center(c: Vector2i) -> Vector2:
	return Vector2(c * SIZE) + Vector2(0, GATE+16)

func valid(c: Vector2i) -> bool:
	var p := center(c)
	return p.x < EAST and p.x > EAST-width and p.y > GATE and p.y < GATE+width

func biome(p: Vector2) -> int:
	var z := p.y-GATE
	if z < 27: return 0
	if p.x < EAST-width+56: return 5
	var band := floori((z + 9*sin(p.x*0.055+phase))/88)
	var sector := floori((p.x+48+11*cos(z*0.04+phase))/96)
	return posmod(band + sector*2 + 1, 7)

func river(z: float) -> float:
	return 48 + 8*sin(z*0.043+phase) + 3*cos(z*0.091)

func lane(x: float) -> float:
	return absf(fposmod(x+48,96)-48)

func height(x: float,z: float) -> float:
	var t := z-GATE
	var h := 2.0 + 1.6*sin(x*0.046+phase)*cos(z*0.052)+0.55*sin(z*0.12+phase)
	h += 8.0*smoothstep(66,124,t)*(1-smoothstep(145,199,t))
	var bank := absf(x-river(z))
	h = lerpf(-0.72, h, smoothstep(1,22,bank))
	h = lerpf(h,0.06,(1-smoothstep(4,10,bank))*(1-smoothstep(1,4,lane(t-16))))
	h = lerpf(-0.8,h,smoothstep(8,26,x-EAST+width))
	if t < 12:
		var start := 0.6
		if not edge.is_empty() and x >= -40 and x <= 44:
			start = edge[roundi((x+40)*2)] * 0.5
		h = lerpf(start,h,smoothstep(0,12,t))
	return h

func at(p: Vector2) -> Vector3:
	return Vector3(p.x,height(p.x,p.y),p.y)

func sample_color(p: Vector2) -> Color:
	var tint := Color.BLACK
	for o in [Vector2(-4,-4),Vector2(4,-4),Vector2(-4,4),Vector2(4,4)]:
		tint += Color(BIOMES[biome(p+o)][1])*0.25
	tint.a = 1.0
	return tint

func generate(c: Vector2i) -> Dictionary:
	var verts := PackedVector3Array()
	var weights := PackedVector2Array()
	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var base := center(c)-Vector2(16,16)
	for j in 33:
		for i in 33:
			var p := base+Vector2(i,j)
			verts.append(at(p))
			heights.append(verts[-1].y)
			var dist := minf(lane(p.x),lane(p.y-GATE-16))
			weights.append(Vector2(1-smoothstep(0.5,2.45,dist),absf(p.x-river(p.y))))
			normals.append(Vector3(height(p.x-1,p.y)-height(p.x+1,p.y),2,height(p.x,p.y-1)-height(p.x,p.y+1)).normalized())
			colors.append(sample_color(p))
			if i<32 and j<32:
				var k := j*33+i
				indices.append_array(PackedInt32Array([k,k+1,k+33,k+1,k+34,k+33]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = weights
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed,c.x,c.y,VERSION])
	var points: Array[Vector2] = []
	var b := biome(center(c))
	for i in 580:
		var p := base+Vector2(rng.randf_range(1,31),rng.randf_range(1,31))
		if lane(p.x)<2.6 or lane(p.y-GATE-16)<2.6 or absf(p.x-river(p.y))<4: continue
		if p.x<EAST-width+17 or p.distance_to(center(c))<8 and points.size()<28: continue
		points.append(p)
	return {"heights":heights,"mesh":arrays,"points":points,"biome":b,"roll":rng.randi()%12}
