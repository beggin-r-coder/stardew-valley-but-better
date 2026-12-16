class_name TrailMap
extends Control

var frontier: Frontier
var mini := false
var timer := 0.0

func _process(dt: float) -> void:
	if not mini: return
	visible = Settings.show_minimap and frontier.current>=0 and not frontier.game.systems.underground and frontier.game.systems.civ.area==""
	timer += dt
	if visible and timer>0.12:
		timer = 0
		queue_redraw()

var zoom := 1.0
var pan := Vector2.ZERO
var drag := Vector2.ZERO
var pressed := false
var moved := false
var info: Label
var surveys := {}

func _ready() -> void:
	clip_contents = true
	if mini or not frontier.game.systems.civ.show_markers: return
	for contract in frontier.game.systems.civ.guild.active():
		if contract.type!="reach": continue
		var target := Frontier.IDS.find(contract.target)
		if target<0: continue
		var found := nearest(target)
		if found!=Frontier.NONE: surveys[found]=contract.label

func nearest(b: int) -> Vector2i:
	var g := frontier.geo
	var best := Frontier.NONE
	var distance := INF
	var player := frontier.game.player.position
	for x in range(5-g.width/32,5):
		for y in g.width/32:
			var cell := Vector2i(x,y)
			var p := g.center(cell)
			if g.biome(p)!=b: continue
			var d := p.distance_squared_to(Vector2(player.x,player.z))
			if d<distance:
				distance = d
				best = cell
	return best

func center_player() -> void:
	var p := frontier.game.player.position
	pan = Vector2(p.x,p.z)-Vector2(144-frontier.geo.width,38)-Vector2.ONE*frontier.geo.width/(2*zoom)
	limit()

func limit() -> void:
	pan = pan.clamp(Vector2.ZERO,Vector2.ONE*frontier.geo.width*(1-1/zoom))
	queue_redraw()

func magnify(factor: float,focus := Vector2(0.5,0.5)) -> void:
	var before := zoom
	zoom = clampf(zoom*factor,1,8)
	pan += focus*frontier.geo.width*(1/before-1/zoom)
	limit()

func _gui_input(e: InputEvent) -> void:
	if mini: return
	var g := frontier.geo
	if e is InputEventMagnifyGesture: magnify(e.factor,e.position/size)
	if e is InputEventMouseMotion and pressed:
		if e.position.distance_to(drag)>5: moved = true
		if moved:
			pan -= e.relative/size*g.width/zoom
			limit()
	if not e is InputEventMouseButton: return
	if e.button_index==MOUSE_BUTTON_WHEEL_UP or e.button_index==MOUSE_BUTTON_WHEEL_DOWN:
		if e.pressed: magnify(1.5 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.5,e.position/size)
		return
	if e.button_index!=MOUSE_BUTTON_LEFT: return
	if e.pressed:
		pressed = true
		drag = e.position
		moved = false
		return
	if not pressed: return
	pressed = false
	if moved: return
	var p: Vector2 = e.position/size*g.width/zoom+Vector2(144-g.width,38)+pan
	var c := g.cell(Vector3(p.x,0,p.y))
	if not g.valid(c): return
	frontier.pin = c if c!=frontier.pin else Frontier.NONE
	var id := frontier.key(c)
	var name_here := "Uncharted"
	if frontier.seen.has(id):
		name_here = Geography.BIOMES[int(frontier.seen[id])].display_name
		for prefix in ["post_","shaft_","lake_","relic_"]:
			if frontier.seen.has(prefix+id): name_here += " • "+str(frontier.seen[prefix+id])
	if info: info.text = "%s  (%s)"%[name_here,id]
	queue_redraw()

func _draw() -> void:
	var g := frontier.geo
	var pos := frontier.game.player.position
	var player := Vector2(pos.x,pos.z)
	var span := 128.0 if mini else float(g.width)/zoom
	var origin := player-Vector2.ONE*64 if mini else Vector2(144-g.width,38)+pan
	var scale_m := size.x/span
	var rect := Rect2(Vector2.ZERO,size)
	draw_rect(rect,Color("172132"))
	for id in frontier.seen:
		if "_" in id: continue
		var c := frontier.parse(id)
		if not g.valid(c): continue
		var center := (g.center(c)-origin)*scale_m
		var tile := Rect2(center-Vector2.ONE*16*scale_m,Vector2.ONE*32*scale_m)
		if not rect.intersects(tile): continue
		var b := int(frontier.seen[id])
		draw_rect(rect.intersection(tile),Geography.BIOMES[b].ground.darkened(0.2))
		if c.x==1:
			for j in range(-16,16,4):
				var z := g.center(c).y+j
				draw_line((Vector2(g.river(z),z)-origin)*scale_m,(Vector2(g.river(z+4),z+4)-origin)*scale_m,Color("55badb"),maxf(2,6*scale_m))
		if g.center(c).x==160-g.width: draw_rect(Rect2(tile.position,Vector2(13*scale_m,tile.size.y)),Color("55badb"))
		if g.basin(c): draw_circle(center,7*scale_m,Color("55badb"))
		if c.x%3==0: draw_line(Vector2(center.x,maxf(0,tile.position.y)),Vector2(center.x,minf(size.y,tile.end.y)),Color.BISQUE,1)
		if c.y%3==0: draw_line(Vector2(maxf(0,tile.position.x),center.y),Vector2(minf(size.x,tile.end.x),center.y),Color.BISQUE,1)
		if rect.has_point(center):
			if frontier.stops.has(id):
				draw_colored_polygon([center+Vector2.UP*6,center+Vector2.RIGHT*5,center+Vector2.DOWN*6,center+Vector2.LEFT*5],Color.GOLD)
			elif frontier.is_shaft(c): draw_circle(center,4,Color.BLACK)
		if frontier.seen.has("relic_"+id): draw_circle(center+Vector2(5,-3)*scale_m,3,Color.PINK)
	if not mini:
		for c in surveys:
			var flag := (g.center(c)-origin)*scale_m
			draw_string(ThemeDB.fallback_font,flag,"! "+str(surveys[c]),0,-1,15,Color.YELLOW)
		var home := (Vector2(0,38)-origin)*scale_m
		draw_string(ThemeDB.fallback_font,home+Vector2(-22,15),"Home",0,-1,13,Color.WHITE)
	var here := ((player-origin)*scale_m).clamp(Vector2.ONE*4,size-Vector2.ONE*4)
	if frontier.pin!=Frontier.NONE:
		var target := g.center(frontier.pin)
		var mark := (target-origin)*scale_m
		if mini:
			mark = here+(mark-here).limit_length(51)
			var dir := here.direction_to(mark)
			var side := dir.orthogonal()*4
			if dir.length()>0: draw_colored_polygon([mark+dir*6,mark-dir*3+side,mark-dir*3-side],Color.CYAN)
		draw_line(here,mark,Color.CYAN,1.5)
		draw_circle(mark,4,Color.CYAN)
		if mini: draw_string(ThemeDB.fallback_font,Vector2(5,114),"%d m"%target.distance_to(player),0,-1,13)
	if mini or rect.has_point((player-origin)*scale_m): draw_circle(here,5,Color("be3546"))
	if mini or rect.has_point((player-origin)*scale_m): draw_circle(here,2,Color.WHITE)
	draw_rect(rect,UIKit.GOLD,false,2)
