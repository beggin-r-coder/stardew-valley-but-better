class_name TrailMap
extends Control

var frontier: Frontier
var mini := false
var timer := 0.0

func _process(dt: float) -> void:
	if not mini: return
	visible = frontier.current>=0 and not frontier.game.systems.underground and frontier.game.systems.civ.area==""
	timer += dt
	if visible and timer>0.12:
		timer = 0
		queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if mini: return
	if e is InputEventMouseButton and e.pressed:
		var g := frontier.geo
		var p: Vector2 = e.position/size*g.width+Vector2(144-g.width,38)
		var c := g.cell(Vector3(p.x,0,p.y))
		frontier.pin = c if c!=frontier.pin else Frontier.NONE
		queue_redraw()

func _draw() -> void:
	var g := frontier.geo
	var pos := frontier.game.player.position
	var player := Vector2(pos.x,pos.z)
	var span := 128.0 if mini else float(g.width)
	var origin := player-Vector2.ONE*64 if mini else Vector2(144-g.width,38)
	var scale_m := size.x/span
	var rect := Rect2(Vector2.ZERO,size)
	draw_rect(rect,Color("172132"))
	for id in frontier.seen:
		var c := frontier.parse(id)
		if not g.valid(c): continue
		var center := (g.center(c)-origin)*scale_m
		var tile := Rect2(center-Vector2.ONE*16*scale_m,Vector2.ONE*32*scale_m)
		if not rect.intersects(tile): continue
		var b := int(frontier.seen[id])
		draw_rect(rect.intersection(tile),Color(Geography.BIOMES[b][1]).darkened(0.2))
		if c.x%3==0: draw_line(Vector2(center.x,maxf(0,tile.position.y)),Vector2(center.x,minf(size.y,tile.end.y)),Color.BISQUE,1)
		if c.y%3==0: draw_line(Vector2(maxf(0,tile.position.x),center.y),Vector2(minf(size.x,tile.end.x),center.y),Color.BISQUE,1)
		if rect.has_point(center):
			if frontier.stops.has(id):
				draw_colored_polygon([center+Vector2.UP*6,center+Vector2.RIGHT*5,center+Vector2.DOWN*6,center+Vector2.LEFT*5],Color.GOLD)
			elif frontier.is_shaft(c): draw_circle(center,4,Color.BLACK)
	var here := ((player-origin)*scale_m).clamp(Vector2.ONE*4,size-Vector2.ONE*4)
	if frontier.pin!=Frontier.NONE:
		var target := g.center(frontier.pin)
		var mark := (target-origin)*scale_m
		if mini: mark = here+(mark-here).limit_length(51)
		draw_line(here,mark,Color.CYAN,1.5)
		draw_circle(mark,4,Color.CYAN)
		if mini: draw_string(ThemeDB.fallback_font,Vector2(5,114),"%d m"%target.distance_to(player),0,-1,13)
	draw_circle(here,5,Color("be3546"))
	draw_circle(here,2,Color.WHITE)
	draw_rect(rect,UIKit.GOLD,false,2)
