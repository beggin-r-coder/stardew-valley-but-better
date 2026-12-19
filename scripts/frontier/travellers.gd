class_name Travellers
extends Node
## Travellers on the Southreach trade roads. Each day a few strangers set out
## from trading posts the player has found and walk the road to a neighbouring
## post. Where they are is a function of the day and the hour (as for the
## supply caravan), so nothing ticks while they are out of sight and the save
## needs only the day's roster and what the player did with it.
##
## Talking to one shares a rumour that points at something real nearby (an
## unvisited landmark, an undiscovered post, the turning season) and, for most,
## a small request: hand over a few items for gold and Willowbrook reputation.

const PER_DAY := 3
## Game hours per 96 m of road (the caravan's pace).
const HOURS_PER_LEG := 4.5
const HIDE_HOUR := 21.0
const NEAR := 30.0

## Appearance comes from a Willowbrook villager's palette with its clothes
## rows re-dyed, so travellers read as strangers but share the house style.
const KINDS := [
	{"id": "pilgrim", "title": "Pilgrim", "base": &"elara", "body": "villager", "hue": 0.55,
		"names": ["Odile", "Brother Ansel", "Maren"],
		"hello": "Peace on your road.",
		"asks": [["berries", 6, 30], ["herbal_tea", 1, 45], ["bread", 2, 40]]},
	{"id": "peddler", "title": "Peddler", "base": &"mira", "body": "worker", "hue": 0.18,
		"names": ["Tamsin", "Corwin", "Bettany"],
		"hello": "Pots, pins and gossip, all half price!",
		"asks": [["rope", 2, 40], ["planks", 6, 45], ["copper_ingot", 2, 60]]},
	{"id": "herbalist", "title": "Herbalist", "base": &"lyra", "body": "villager", "hue": 0.33,
		"names": ["Wren", "Isolde", "Fennick"],
		"hello": "Mind the moss, it bruises.",
		"asks": [["medicinal_herb", 3, 50], ["herb", 5, 35], ["fiber", 10, 30]]},
	{"id": "prospector", "title": "Prospector", "base": &"garrick", "body": "worker", "hue": 0.05,
		"names": ["Dunstan", "Greta", "Hollis"],
		"hello": "Seen any good rock lately?",
		"asks": [["copper_ore", 5, 45], ["iron_ore", 3, 65], ["coal", 4, 40]]},
	{"id": "minstrel", "title": "Minstrel", "base": &"finn", "body": "villager", "hue": 0.85,
		"names": ["Lark", "Piers", "Sabine"],
		"hello": "A song for a coin? No? A rumour, then.",
		"asks": []},
	{"id": "ranger", "title": "Ranger", "base": &"kael", "body": "guard", "hue": 0.42,
		"names": ["Ashe", "Rowe", "Tilda"],
		"hello": "Roads are quiet. Too quiet, some days.",
		"asks": [["cooked_meat", 2, 40], ["boar_hide", 2, 55], ["wood", 15, 35]]},
]
const COMPASS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

var frontier: Frontier
var day := -1
var roster: Array = []
var met := {}
var done := {}
var actors := {}


func setup(owner_frontier: Frontier) -> void:
	frontier = owner_frontier


# ------------------------------------------------------------------ roster

## Discovered posts plus the first one, sorted so a roster only depends on
## the world, the day and what the player has found.
func known_posts() -> Array:
	var posts := {"0,0": true}
	for k in frontier.stops.keys():
		posts[str(k)] = true
	var out := posts.keys()
	out.sort()
	return out


static func make_roster(geo: Geography, posts: Array, d: int) -> Array:
	var out := []
	var used := {}
	for i in PER_DAY:
		var h := hash([geo.world_seed, d, i, "traveller"])
		var origin := _parse(str(posts[posmod(h, posts.size())]))
		var dirs := [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]
		var dest := Frontier.NONE
		for j in 4:
			var c: Vector2i = origin + dirs[posmod(h >> 3 + j, 4)]
			if geo.valid(c) and not used.has([origin, c]):
				dest = c
				break
		if dest == Frontier.NONE:
			continue
		used[[origin, dest]] = true
		var kind := posmod(h >> 7, KINDS.size())
		var k: Dictionary = KINDS[kind]
		var ask := -1
		if not k.asks.is_empty() and posmod(h >> 11, 5) != 0:
			ask = posmod(h >> 13, k.asks.size())
		var depart := 6.0 + float(posmod(h >> 17, 9)) * 0.5
		out.append({
			"id": "d%d_%d" % [d, i],
			"kind": kind,
			"name": k.names[posmod(h >> 19, k.names.size())],
			"from": "%d,%d" % [origin.x, origin.y],
			"to": "%d,%d" % [dest.x, dest.y],
			"depart": depart,
			"hours": HOURS_PER_LEG,
			"side": [0.9, -0.9, 0.2][i % 3],
			"ask": ask,
		})
	return out


static func _parse(s: String) -> Vector2i:
	var p := s.split(",")
	return Vector2i(int(p[0]), int(p[1])) if p.size() == 2 else Vector2i.ZERO


## Where traveller t stands at hour h, and whether they are walking.
static func position_at(geo: Geography, t: Dictionary, h: float) -> Dictionary:
	var a := geo.center(_parse(t.from))
	var b := geo.center(_parse(t.to))
	var along := (b - a).normalized()
	var side := Vector2(-along.y, along.x) * float(t.side)
	var k := clampf((h - float(t.depart)) / float(t.hours), 0.0, 1.0)
	# Start and finish a few metres off the post's centre, by its campfire.
	var p := a.lerp(b, k) + side + along * lerpf(5.0, -5.0, k)
	return {"p": p, "walking": k > 0.0 and k < 1.0, "dir": along,
		"shown": h >= float(t.depart) - 1.5 and h < HIDE_HOUR}


func ensure_day(d: int) -> void:
	if d == day:
		return
	day = d
	roster = make_roster(frontier.geo, known_posts(), d)
	met.clear()
	done.clear()
	_clear_actors()


# ------------------------------------------------------------------ rumours

static func compass(v: Vector2) -> String:
	if v.length() < 1.0:
		return "nearby"
	return COMPASS[posmod(roundi(atan2(v.y, v.x) / (PI / 4.0)), 8)]


## A line that points at something real and still undone near this road.
func rumour(t: Dictionary) -> String:
	var geo := frontier.geo
	var from := _parse(t.from)
	var here := geo.center(from)
	var h := hash([t.id, "rumour"])
	var options := []
	var best := Frontier.NONE
	var best_d := 1 << 30
	var post := Frontier.NONE
	var post_d := 1 << 30
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var c := from + Vector2i(dx, dy)
			if not geo.valid(c):
				continue
			var dist := absi(dx) + absi(dy)
			if dist == 0:
				continue
			var ck := frontier.key(c)
			if geo.landmark(c) >= 0 and not frontier.seen.has("relic_" + ck) and dist < best_d:
				best = c
				best_d = dist
			if frontier.is_stop(c) and not frontier.stops.has(ck) and dist < post_d:
				post = c
				post_d = dist
	if best != Frontier.NONE:
		var entry: Resource = Geography.LANDMARKS[geo.landmark(best)]
		options.append("There's a %s %s of the %s post. Worth a look." % [
			entry.label.to_lower(), compass(geo.center(best) - here), Frontier.NAMES[geo.biome(here)]])
	if post != Frontier.NONE:
		options.append("Keep %s and you'll reach the %s post. Good prices there." % [
			compass(geo.center(post) - here), Frontier.NAMES[geo.biome(geo.center(post))]])
	var left := Seasons.days_left(day)
	var next := (Seasons.index(day) + 1) % 4
	if left <= 2:
		options.append("%s turns in %d day%s. Sow what the new season likes." % [
			Seasons.NAMES[next], left, "" if left == 1 else "s"])
	else:
		options.append(_season_line(Seasons.index(day)))
	return options[posmod(h, options.size())]


static func _season_line(s: int) -> String:
	match s:
		Seasons.SPRING: return "Spring rain swells the rivers. The fish bite early."
		Seasons.SUMMER: return "Tomatoes only take in summer heat. Plant them while you can."
		Seasons.AUTUMN: return "Autumn fog rolls in off the fens. Keep a lantern lit."
		_: return "Frost slows every crop by half. Turnips and carrots don't mind."


func request_text(t: Dictionary) -> String:
	if int(t.ask) < 0:
		return ""
	var a: Array = KINDS[t.kind].asks[t.ask]
	var item := Registry.get_item(StringName(a[0]))
	var label: String = item.display_name if item else str(a[0])
	return "Could you spare %d %s? I'll pay %d gold." % [a[1], label, a[2]]


# ------------------------------------------------------------------ talking

## Returns the line spoken: greeting and rumour first, then the request, then
## the hand-over once the player carries what was asked for.
func talk(i: int) -> String:
	var t: Dictionary = roster[i]
	var k: Dictionary = KINDS[t.kind]
	var game := frontier.game
	var civ := game.systems.civ
	var line := ""
	var open := int(t.ask) >= 0 and not done.has(t.id)
	if open and met.has(t.id):
		var a: Array = k.asks[t.ask]
		var inv := game.player.inventory
		if inv.has_item(StringName(a[0]), int(a[1])):
			inv.remove_item(StringName(a[0]), int(a[1]))
			done[t.id] = true
			var lines := civ.apply_rewards({"gold": int(a[2]), "reputation": 2}, "traveller_" + t.id)
			game.hud.notify("%s: %s" % [t.name, ", ".join(lines)])
			line = "Bless you. Safe roads, friend."
		else:
			line = request_text(t)
	elif not met.has(t.id):
		met[t.id] = true
		game.player.progression.add_once_xp(6, "traveller_" + t.id, "exploration")
		line = "%s %s" % [k.hello, rumour(t)]
		if open:
			line += " " + request_text(t)
	else:
		line = rumour(t) if not done.has(t.id) else "Thanks again for the help."
	if actors.has(i) and is_instance_valid(actors[i]):
		(actors[i] as Villager).say(line, 6.0)
	game.hud.notify("%s the %s: %s" % [t.name, String(k.title).to_lower(), line])
	return line


# ------------------------------------------------------------------ actors

func update(delta: float) -> void:
	var game := frontier.game
	ensure_day(game.world_time.day)
	var h := game.world_time.hour
	var player_p := game.player.position
	for i in roster.size():
		var t: Dictionary = roster[i]
		var at := position_at(frontier.geo, t, h)
		var p3 := frontier.geo.at(at.p)
		var near: bool = at.shown and p3.distance_to(player_p) < NEAR and frontier.live.has(frontier.geo.cell(p3))
		if not near:
			if actors.has(i):
				if is_instance_valid(actors[i]):
					actors[i].queue_free()
				actors.erase(i)
			continue
		var v: Villager = actors.get(i)
		if v == null or not is_instance_valid(v):
			v = _spawn(i)
		v.position = p3
		var dir: Vector2 = at.dir
		if at.walking:
			v.face_now(Vector3(dir.x, 0, dir.y))
		v.set_anim(&"walk" if at.walking else &"idle", 0.6)
		var wants := int(t.ask) >= 0 and not done.has(t.id)
		v.set_marker("!" if wants and met.has(t.id) else ("" if met.has(t.id) else t.name))
		v.tick_visual(delta)


func _spawn(i: int) -> Villager:
	var t: Dictionary = roster[i]
	var v := Villager.new()
	v.setup(definition(t))
	add_child(v)
	v.add_to_group(&"travellers")
	v.set_meta(&"traveller", i)
	v.set_shown(true)
	v.set_solid(false)
	v.marker.font_size = 17
	v.talk.display_name = "%s • %s" % [t.name, KINDS[t.kind].title]
	v.talk.talk_requested.connect(func(_v: Villager) -> void: talk(i))
	actors[i] = v
	return v


static func definition(t: Dictionary) -> NPCDefinition:
	var k: Dictionary = KINDS[t.kind]
	var base: NPCDefinition = CivData.npcs.get(k.base)
	var def := NPCDefinition.new()
	def.id = StringName("traveller_" + t.id)
	def.display_name = t.name
	def.title = k.title
	def.occupation = &"traveller"
	def.settlement = &""
	def.body = k.body
	def.faction = &"travellers"
	var pal := []
	if base:
		def.body = base.body
		for r in base.palette.size():
			var row: Array = []
			for c in base.palette[r]:
				var col := Color(str(c))
				if r in [1, 4]:
					col = Color.from_hsv(fposmod(col.h + float(k.hue), 1.0), col.s, col.v)
				row.append("#" + col.to_html(false))
			pal.append(row)
	def.palette = pal
	return def


func _clear_actors() -> void:
	for v in actors.values():
		if is_instance_valid(v):
			v.queue_free()
	actors.clear()


# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	return {"day": day, "roster": roster.duplicate(true), "met": met.keys(), "done": done.keys()}


func load_dict(d: Dictionary) -> void:
	_clear_actors()
	day = int(d.get("day", -1))
	roster = d.get("roster", []).duplicate(true)
	met.clear()
	done.clear()
	for id in d.get("met", []):
		met[str(id)] = true
	for id in d.get("done", []):
		done[str(id)] = true
	# Older or damaged saves: rebuild the day's roster on the next update.
	for t in roster:
		if not (t is Dictionary and t.has_all(["id", "kind", "from", "to", "depart", "hours", "side", "ask", "name"])):
			day = -1
			break
	for t in roster:
		if t is Dictionary and t.has("kind"):
			t.kind = int(t.kind)
			t.ask = int(t.ask)
