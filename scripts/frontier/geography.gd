class_name Geography
extends RefCounted
## Immutable after construction. Workers only read numbers and build packed arrays.
const SIZE := 32
const GATE := 38
const EAST := 144
const VERSION := 4
## Generator 3 raises the gate rows to meet the clearing's backdrop hills
## (see `rim`). Earlier journeys keep their original terrain.
const RIM_X0 := -78
const RIM_REACH := 16.0
const CONFIG := preload("res://data/biomes/southreach.json")
var rules: Dictionary
var version := VERSION
const BIOMES := [
	preload("res://data/biomes/verdant_pass.tres"),
	preload("res://data/biomes/golden_meadows.tres"),
	preload("res://data/biomes/frostpeak.tres"),
	preload("res://data/biomes/sunscar.tres"),
	preload("res://data/biomes/mistfen.tres"),
	preload("res://data/biomes/silvercoast.tres"),
	preload("res://data/biomes/astral_grove.tres")
]
const LANDMARKS := [
	preload("res://data/landmarks/shrine.tres"),
	preload("res://data/landmarks/camp.tres"),
	preload("res://data/landmarks/ruin.tres"),
	preload("res://data/landmarks/watch.tres"),
	preload("res://data/landmarks/hoard.tres"),
	preload("res://data/landmarks/monument.tres"),
	preload("res://data/landmarks/vista.tres"),
	preload("res://data/landmarks/grove.tres"),
	preload("res://data/landmarks/pilgrim.tres"),
	preload("res://data/landmarks/seal.tres"),
	preload("res://data/landmarks/courier.tres")
]
var world_seed: int
var width: int
var edge: PackedFloat32Array
var phase: float
var relief := FastNoiseLite.new()
var wetness := FastNoiseLite.new()
var warmth := FastNoiseLite.new()
var magic := FastNoiseLite.new()
var refuges := {}
var palette := PackedColorArray()
## Ground height along z=GATE at 1 m steps from RIM_X0: the authored clearing
## inside x -40..44 and the decorative backdrop hills either side of it.
var rim := PackedFloat32Array()

func _init(value: int, extent: int, border := PackedFloat32Array(), revision := VERSION) -> void:
	version = revision
	rules = CONFIG.data.duplicate()
	assert(int(rules.version)>=2 and int(rules.chunk_size)==SIZE)
	rules.make_read_only()
	world_seed = value
	for entry in BIOMES: palette.append(entry.ground)
	var layers := [relief,wetness,warmth,magic]
	for i in layers.size():
		var layer: FastNoiseLite = layers[i]
		layer.seed = hash([value,i])
		layer.frequency = [rules.relief_frequency,rules.wet_frequency,rules.heat_frequency,rules.magic_frequency][i]
		layer.fractal_octaves = 3
	width = extent
	edge = border
	phase = (value % 10007) * 0.0123
	if version in [2,3]: guarantee_regions()

# If noise omits a rare climate, give it a pocket centred on a western
# crossroads. The first two rows and the southern story road never move.
func guarantee_regions() -> void:
	var found := {}
	var candidates := []
	for y in range(0,width/SIZE,3):
		for x in range(0,5-width/SIZE-1,-3):
			var c := Vector2i(x,y)
			var point := center(c)
			var b := biome(point)
			if found.has(b) and x<0 and y>0 and point.x>EAST-width+56: candidates.append(c)
			found[b] = true
	for i in BIOMES.size():
		if found.has(i) or candidates.is_empty(): continue
		var fallback: Vector2i = candidates.pop_back()
		refuges[fallback] = i

func cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x+16)/SIZE), floori((p.z-GATE)/SIZE))

func center(c: Vector2i) -> Vector2:
	return Vector2(c * SIZE) + Vector2(0, GATE+16)

func valid(c: Vector2i) -> bool:
	var p := center(c)
	return p.x < EAST and p.x > EAST-width and p.y > GATE and p.y < GATE+width

# Six chunks per climate interval. Warp the coordinates, never the terrain
# height or the trade routes. The first four inland centres are guaranteed
# on every preset, with the rest chosen from the world seed.
func province(p: Vector2) -> int:
	var z := p.y - GATE
	var x := p.x + 34.0 * wetness.get_noise_2d(p.x*.42,z*.42)
	var y := z + 29.0 * warmth.get_noise_2d(p.x*.47,z*.47)
	# Keep coastal markets on dry land. The last post can be 80 m inland.
	if p.x < EAST-width+96.0+clampf(x-p.x,-13.,13.): return 5
	if z < 9.0: return 0
	if z + clampf((y-z)*.6,-10.,10.) < 31.0 and x < 60.0: return 0
	if z + clampf(y-z,-14.,14.) < 88.0 and x > -96.0: return 1
	var col := mini(0,roundi(x/192.))
	var row := maxi(0,roundi((y-112.)/192.))
	if row==0 and col==0: return 2
	if row==0 and col== -1: return 4
	if row==1 and col==0: return 6
	if row==1 and col== -1: return 3
	return [0,1,2,3,4,6][posmod(hash([world_seed,col,row,"province"]),6)]

func biome(p: Vector2) -> int:
	if version>=4: return province(p)
	var z := p.y-GATE
	if z < 27: return 0
	if p.x < EAST-width+56: return 5
	if version>=2:
		# The central trade trail guarantees the story's meadow and mountain.
		var h := relief.get_noise_2d(p.x,z)
		if not refuges.is_empty():
			var nearest := Vector2i(roundi(p.x/96),roundi((z-16)/96))*3
			if refuges.has(nearest) and p.distance_to(center(nearest))<39+h*10: return refuges[nearest]
		var corridor := absf(p.x)<38+h*20
		if corridor and z<182: return 1 if z<86+h*12 else 2
		var wet := wetness.get_noise_2d(p.x,z)
		var heat := warmth.get_noise_2d(p.x,z)-0.38*h
		if h>0.35 or heat< -0.43: return 2
		if magic.get_noise_2d(p.x,z)>0.43: return 6
		if heat>0.16 and wet<0.04: return 3
		if wet>0.25 and h<0.15: return 4
		if wet< -0.09: return 1
		return 0
	var band := floori((z + 9*sin(p.x*0.055+phase))/88)
	var sector := floori((p.x+48+11*cos(z*0.04+phase))/96)
	return posmod(band + sector*2 + 1, BIOMES.size())

func river(z: float) -> float:
	if version==1: return 48 + 8*sin(z*0.043+phase) + 3*cos(z*0.091)
	return 48 + rules.river_amplitude*sin(z*rules.river_frequency+phase)+3*cos(z*0.091)

func lane(x: float) -> float:
	return absf(fposmod(x+48,96)-48)

# Seeded lake basins fit wholly inside open cells between the trade roads.
func basin(c: Vector2i) -> bool:
	return version>=2 and c.x < -1 and c.y>0 and c.x%3!=0 and c.y%3!=0 and center(c).x>EAST-width+40 and (c==Vector2i(-2,2) or posmod(hash([world_seed,c,81]),int(rules.lake_interval))==0)

func lake_distance(p: Vector2,c: Vector2i) -> float:
	var q := p-center(c)
	return Vector2(q.x*0.86,q.y*1.12).length()+0.6*sin(q.x*0.61+phase)*sin(q.y*0.52)

func height(x: float,z: float) -> float:
	var t := z-GATE
	var h := 2.0 + 1.6*sin(x*0.046+phase)*cos(z*0.052)+0.55*sin(z*0.12+phase)
	h += 8.0*smoothstep(66,124,t)*(1-smoothstep(145,199,t))
	if version>=2:
		var c := cell(Vector3(x,0,z))
		var ridge := relief.get_noise_2d(x,t)
		h += smoothstep(0,40,t)*(1.2*ridge+float(rules.ridge_height)*smoothstep(0.21,0.7,ridge))
		h = maxf(0.27,h)
		if basin(c):
			h = lerpf(-0.9,h,smoothstep(6,12,lake_distance(Vector2(x,z),c)))
		elif c.x%3==0 and c.y%3==0:
			var m := center(c)
			var level := 2.0+1.6*sin(m.x*0.046+phase)*cos(m.y*0.052)+0.55*sin(m.y*0.12+phase)
			var noise := relief.get_noise_2d(m.x,m.y-GATE)
			level+=smoothstep(0,40,m.y-GATE)*(1.2*noise+float(rules.ridge_height)*smoothstep(0.21,0.7,noise))
			level += 8.0*smoothstep(66,124,m.y-GATE)*(1-smoothstep(145,199,m.y-GATE))
			h = lerpf(maxf(0.45,level),h,smoothstep(8,15,Vector2(x,z).distance_to(m)))
	var bank := absf(x-river(z))
	h = lerpf(-0.72, h, smoothstep(1,22,bank))
	h = lerpf(h,0.06,(1-smoothstep(4,10,bank))*(1-smoothstep(1,4,lane(t-16))))
	var shore := x-EAST+width
	if version>=2 and width==1024:
		# A road and mine entrances line the westernmost cell of this preset.
		# Keep a dry shelf around the trading row and the cave ladders.
		shore *= 3.0
	h = lerpf(-0.8,h,smoothstep(8,26,shore))
	if version>=3 and rim.size()>1 and t < RIM_REACH*2.5:
		# Meet the clearing and its hills along the whole gate row. Taller rims
		# get a longer, gentler skirt so the slope stays walkable.
		var r := rim_at(x)
		h = lerpf(r,h,smoothstep(0,RIM_REACH*clampf(0.75+absf(r-h)*0.16,0.75,2.5),t))
	elif t < 12:
		var start := 0.6
		if not edge.is_empty() and x >= -40 and x <= 44:
			start = edge[roundi((x+40)*2)] * 0.5
		h = lerpf(start,h,smoothstep(0,12,t))
	return h

func rim_at(x: float) -> float:
	var f := clampf(x-RIM_X0,0,rim.size()-1)
	var i := mini(floori(f),rim.size()-2)
	return lerpf(rim[i],rim[i+1],f-i)

func at(p: Vector2) -> Vector3:
	return Vector3(p.x,height(p.x,p.y),p.y)

# Convolve a four-metre climate grid with a separable tent kernel.
# The halo comes from global coordinates, including across stream boundaries.
func ground_colors(base: Vector2) -> PackedColorArray:
	var rows := PackedColorArray()
	var result := PackedColorArray()
	const WEIGHTS := [1.,2.,3.,4.,3.,2.,1.]
	for j in range(-3,12):
		var line := PackedColorArray()
		for i in range(-3,12):
			line.append(palette[biome(base+Vector2(i*4,j*4))])
		for i in 9:
			var tint := Color(0,0,0,0)
			for k in 7: tint += line[i+k]*float(WEIGHTS[k])
			rows.append(tint/16.)
	for j in 9:
		for i in 9:
			var tint := Color(0,0,0,0)
			for k in 7: tint += rows[(j+k)*9+i]*float(WEIGHTS[k])
			result.append(tint/16.)
	return result

func sample_color(p: Vector2) -> Color:
	# Single-point queries use the same tent as the chunk builder.
	var tint := Color(0,0,0,0)
	for y in range(-3,4):
		for x in range(-3,4):
			tint += palette[biome(p+Vector2(x,y)*4.)]*float((4-absi(x))*(4-absi(y)))
	return tint/256.

func landmark(c: Vector2i) -> int:
	if c==Vector2i(-1,1): return LANDMARKS.size()-1
	if c.x%3==0 and c.y%3==0 or basin(c): return -1
	var b := biome(center(c))
	var roll := posmod(hash([world_seed,version,c,"relic"]),12)
	if roll>=BIOMES[b].relic_rolls: return -1
	var pos := center(c)+Vector2(5,-5)
	var h := height(pos.x,pos.y)
	if h<0 or absf(pos.x-river(pos.y))<6: return -1
	var choices := []
	for i in LANDMARKS.size():
		var entry: Resource = LANDMARKS[i]
		if entry.unique or not entry.allowed.is_empty() and b not in entry.allowed: continue
		if absf(height(pos.x,pos.y+2)-h)>entry.max_slope*2: continue
		for j in entry.weight: choices.append(i)
	if choices.is_empty(): return -1
	return choices[posmod(hash([world_seed,c,"template"]),choices.size())]

func generate(c: Vector2i) -> Dictionary:
	var lowest := INF
	var verts := PackedVector3Array()
	var weights := PackedVector2Array()
	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var base := center(c)-Vector2(16,16)
	# One extra sample around the cell supplies identical border normals.
	var swatches := ground_colors(base)
	var grid := PackedFloat32Array()
	for z in range(-1,34):
		for x in range(-1,34): grid.append(height(base.x+x,base.y+z))
	for j in 33:
		for i in 33:
			var p := base+Vector2(i,j)
			var ix := (j+1)*35+i+1
			verts.append(Vector3(p.x,grid[ix],p.y))
			heights.append(verts[-1].y)
			lowest = minf(lowest,grid[ix])
			var dist := minf(lane(p.x),lane(p.y-GATE-16))
			weights.append(Vector2(1-smoothstep(0.5,2.45,dist),absf(p.x-river(p.y))))
			normals.append(Vector3(grid[ix-1]-grid[ix+1],2,grid[ix-35]-grid[ix+35]).normalized())
			var col := mini(i/4,7)
			var row := mini(j/4,7)
			var a := row*9+col
			var u := (i-col*4)*0.25
			var v := (j-row*4)*0.25
			colors.append(swatches[a].lerp(swatches[a+1],u).lerp(swatches[a+9].lerp(swatches[a+10],u),v))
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
	rng.seed = hash([world_seed,c.x,c.y,version])
	var points: Array[Vector2] = []
	var b := biome(center(c))
	var pond := basin(c)
	var plants := RandomNumberGenerator.new()
	plants.seed = hash([world_seed,c,version,"cover"])
	var cover := PackedByteArray()
	var count := 580 if version==1 else int(rules.vegetation_candidates)+64
	for i in count:
		if version>=2 and i==64: rng = plants
		var p := base+Vector2(rng.randf_range(1,31),rng.randf_range(1,31))
		if lane(p.x)<2.6 or lane(p.y-GATE-16)<2.6 or absf(p.x-river(p.y))<4: continue
		if p.x<EAST-width+17 or p.distance_to(center(c))<8 and points.size()<28: continue
		if pond and lake_distance(p,c)<10: continue
		if version>=2 and (p.distance_to(center(c))<8 and (c.x%3==0 or p.distance_to(center(c)+Vector2(5,-5))<3.5)): continue
		points.append(p)
		# Stable seed dispersal softens the tree line without advancing the
		# generator for resource positions or encounters.
		var offset := Vector2(sin(p.y*1.73+p.x),cos(p.x*1.39-p.y))*7.
		cover.append(biome(p+offset))
	var ground := PackedVector3Array()
	for pt in points:
		# Interpolate on the exact triangle used by the height mesh.
		var local := pt-base
		var index := floori(local.y)*33+floori(local.x)
		var u := local.x-floorf(local.x)
		var v := local.y-floorf(local.y)
		var h := heights[index]*(1-u-v)+heights[index+1]*u+heights[index+33]*v
		if u+v>1: h = heights[index+34]*(u+v-1)+heights[index+1]*(1-v)+heights[index+33]*(1-u)
		ground.append(Vector3(pt.x,h,pt.y))
	var roll := rng.randi()%12 if version==1 else posmod(hash([world_seed,c,"resources"]),12)
	var poi := landmark(c) if version>=2 else (int(roll%3) if roll<3 or c==Vector2i(-1,1) else -1)
	var hostile: bool = roll%2==0 if version==1 else posmod(hash([world_seed,c,"encounter"]),100)<rules.encounter_percent
	var water := water_grid(verts,float(rules.sea_level)) if lowest < rules.sea_level else {}
	return {"cover":cover,"water":water,"poi":poi,"hostile":hostile,"ground":ground,"heights":heights,"mesh":arrays,"points":points,"biome":b,"roll":roll}

# Clip water to wet terrain quads, including sections of a meander that cross
# chunk boundaries. Use identical diagonals and heights for depth and land.
static func water_grid(ground: PackedVector3Array, level: float) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var strips: Array[Vector3] = []
	var mapped := PackedInt32Array()
	mapped.resize(ground.size())
	mapped.fill(-1)
	for j in SIZE:
		var start := -1
		for i in SIZE + 1:
			var k := j * 33 + i
			if i < SIZE and minf(minf(ground[k].y,ground[k+1].y),minf(ground[k+33].y,ground[k+34].y)) < level:
				for index in [k,k+1,k+33,k+1,k+34,k+33]:
					if mapped[index] < 0:
						mapped[index] = vertices.size()
						var p := ground[index]
						# Signed depth keeps the foam line at the terrain intersection.
						colors.append(Color(0,clampf(.5+(level-p.y)*.5,0,1),0))
						normals.append(Vector3.UP)
						vertices.append(Vector3(p.x,level,p.z))
					indices.append(mapped[index])
			# Sample the diagonal at the centre of each square for fishing.
			if i < SIZE and (ground[k+1].y+ground[k+33].y)*.5 < level:
				if start < 0: start = i
			elif start >= 0:
				strips.append(Vector3(ground[0].x+(start+i)*.5,ground[k].z+.5,i-start))
				start = -1
	if indices.is_empty(): return {}
	var mesh := []
	mesh.resize(Mesh.ARRAY_MAX)
	mesh[Mesh.ARRAY_VERTEX] = vertices
	mesh[Mesh.ARRAY_NORMAL] = normals
	mesh[Mesh.ARRAY_COLOR] = colors
	mesh[Mesh.ARRAY_INDEX] = indices
	return {"mesh":mesh,"strips":strips}

# Every second vertex in the interior. Split the outer triangles at the
# original edge samples, so a coarse cell always meets a fine neighbour.
static func coarse() -> PackedInt32Array:
	var result := PackedInt32Array()
	for z in range(0,32,2):
		for x in range(0,32,2):
			var k := z*33+x
			if x>0 and z>0 and x<30 and z<30:
				result.append_array(PackedInt32Array([k,k+2,k+66,k+2,k+68,k+66]))
				continue
			var ring := [k]
			if z==0: ring.append(k+1)
			ring.append(k+2)
			if x==30: ring.append(k+35)
			ring.append(k+68)
			if z==30: ring.append(k+67)
			ring.append(k+66)
			if x==0: ring.append(k+33)
			for i in ring.size():
				result.append_array(PackedInt32Array([k+34,ring[i-1],ring[i]]))
	return result

# Six rooms with a guaranteed connected spine and seeded side branches.
func cavern(c: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed,c,version,923])
	var rows := []
	for y in 17: rows.append("#".repeat(27))
	var ore: String = ["C","c","I","C","c","s","K"][biome(center(c))]
	for j in 2:
		for i in 3:
			var x := 4+i*9
			var z := 4+j*8
			var radius := rng.randi_range(2,3)
			for y in range(z-radius,z+radius+1):
				for a in range(x-3,x+4): rows[y][a]="."
			if i<2:
				var lane_z := z+rng.randi_range(-1,1)
				for a in range(x,x+10):
					rows[lane_z][a]="."
					rows[lane_z+1][a]="."
			rows[z-2][x-2]="T"
			rows[z-2][x+2]=ore if i!=2 else "I"
			if i+j>0: rows[z][x]="e"
	var connection := rng.randi_range(0,2)
	for i in 3:
		if i!=connection and rng.randf()<0.6: continue
		for y in range(4,13):
			rows[y][4+9*i]="."
			rows[y][5+9*i]="."
	rows[4][4]="S"
	rows[13][24]="K"
	rows[13][11]="w"
	rows[13][12]="w"
	if version>=3: return dress_cavern(rows,biome(center(c)),rng)
	return rows

## Generator 3 gives each climate's caverns their own character. Features go
## only on open floor away from the ladder, and are dropped again if they would
## cut any part of the cavern off.
const CAVE_FEATURES := [
	{"s":3,"R":2},            # Verdant: stone and fallen rock
	{"s":2,"C":2,"R":1},      # Golden Meadows: copper seams
	{"I":3,"K":1,"R":2},      # Frostpeak: iron, the odd crystal
	{"R":6,"C":2},            # Sunscar: collapsed, sandy rubble
	{"w":10,"c":1},           # Mistfen: flooded pools
	{"w":6,"s":2},            # Silvercoast: tide pools
	{"K":4,"T":2}             # Astral Grove: crystal light
]

func dress_cavern(rows: Array,b: int,rng: RandomNumberGenerator) -> Array:
	var plain := rows.duplicate()
	var dressed := rows.duplicate()
	var spec: Dictionary = CAVE_FEATURES[clampi(b,0,CAVE_FEATURES.size()-1)]
	for ch in spec:
		var placed := 0
		var tries := 0
		while placed < int(spec[ch]) and tries < 200:
			tries += 1
			var y := rng.randi_range(1,dressed.size()-2)
			var x := rng.randi_range(1,(dressed[0] as String).length()-2)
			var row: String = dressed[y]
			if row[x] != "." or Vector2i(x,y).distance_to(Vector2i(4,4)) < 4: continue
			if ch == "w":
				# Pools grow in pairs so they read as water, not puddles.
				if row[x+1] != ".": continue
				row[x+1] = "w"
			row[x] = ch
			dressed[y] = row
			if not connected(dressed):
				dressed[y] = plain[y]
				continue
			plain = dressed.duplicate()
			placed += 1
	return dressed

static func connected(rows: Array) -> bool:
	var visited := {}
	var todo := []
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x]=="S": todo.append(Vector2i(x,y))
	if todo.size()!=1: return false
	while not todo.is_empty():
		var at: Vector2i = todo.pop_back()
		if visited.has(at): continue
		visited[at]=true
		for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var p: Vector2i = at+dir
			if p.y<0 or p.x<0 or p.y>=rows.size() or p.x>=rows[p.y].length(): return false
			if rows[p.y][p.x] not in ["#","w","R"]: todo.append(p)
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] not in ["#","w","R"] and not visited.has(Vector2i(x,y)): return false
	return true
