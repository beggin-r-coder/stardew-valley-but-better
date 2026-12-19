class_name CollectionLog
extends RefCounted
## The collection log: every creature defeated, fish caught, place found and
## item held, with milestone rewards at 25, 50, 75 and 100 % of each category.
##
## Pure data. Civilization feeds it facts (GameEvents, inventory changes),
## grants the rewards it reports as due and saves it under world.civ.collection.
## Entries only ever get added; a milestone is granted once.

signal entry_added(cat: String, id: String, label: String)

const CATEGORIES := ["creatures", "fish", "places", "items"]
const TITLES := {"creatures": "Creatures", "fish": "Fish", "places": "Places", "items": "Items"}
const STEPS := [0.25, 0.5, 0.75, 1.0]
## Rewards per category, one per step. Keys follow Civilization.apply_rewards.
const REWARDS := {
	"creatures": [{"gold": 40}, {"gold": 80, "xp": 60}, {"items": [["healing_potion", 3]], "xp": 100},
		{"items": [["spirit_charm", 1]], "gold": 150, "xp": 200}],
	"fish": [{"gold": 30}, {"items": [["roasted_fish", 3]], "xp": 50}, {"gold": 120, "xp": 90},
		{"items": [["iron_ingot", 4]], "gold": 150, "xp": 180}],
	"places": [{"xp": 50}, {"gold": 80, "xp": 80}, {"items": [["spirit_essence", 3]], "xp": 120},
		{"items": [["crystal", 4]], "gold": 200, "xp": 250}],
	"items": [{"gold": 50}, {"gold": 100, "xp": 80}, {"items": [["adventurers_meal", 2]], "xp": 150},
		{"gold": 300, "xp": 300}],
}
## Frontier discoveries arrive as "<kind>_<cell>"; these kinds count once each.
const FRONTIER_KINDS := {"post": "Travel post", "shaft": "Cavern shaft", "lake": "Mirrorwater Tarn"}

## cat -> Array of [id, label], in display order.
var catalog: Dictionary = {}
## cat -> {id: day found}
var found: Dictionary = {}
## "cat:step" -> true once granted
var granted: Dictionary = {}
var _labels: Dictionary = {}   # cat -> {id: label}


func _init() -> void:
	for c in CATEGORIES:
		catalog[c] = []
		found[c] = {}
		_labels[c] = {}


## Builds the catalog from the game's data. `enemies`, `fish_items` and `items`
## are [id, label] pairs; `places` too. Kept separate so tests can feed it.
func build(enemies: Array, fish_items: Array, places: Array, items: Array) -> void:
	for c in CATEGORIES:
		catalog[c] = []
		_labels[c] = {}
	for pair in enemies: _add_entry("creatures", pair)
	for pair in fish_items: _add_entry("fish", pair)
	for pair in places: _add_entry("places", pair)
	for pair in items: _add_entry("items", pair)


func _add_entry(cat: String, pair: Array) -> void:
	var id := str(pair[0])
	if _labels[cat].has(id):
		return
	_labels[cat][id] = str(pair[1])
	catalog[cat].append([id, str(pair[1])])


## The game's own catalog: enemy definitions, fish, every start-area and
## frontier place type, and every other item.
func build_from_game() -> void:
	var enemies: Array = []
	for f in DirAccess.get_files_at("res://data/enemies"):
		var path := "res://data/enemies/" + f.trim_suffix(".remap")
		if not path.ends_with(".tres"):
			continue
		var d := load(path) as EnemyDefinition
		if d:
			enemies.append([String(d.id), d.display_name])
	enemies.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var fish: Array = []
	var fish_ids := {}
	for k in Registry.fish:
		var fd: FishDefinition = Registry.fish[k]
		if fd.item:
			fish.append([String(fd.item.id), fd.item.display_name])
			fish_ids[String(fd.item.id)] = true
	fish.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var items: Array = []
	for k in Registry.items:
		var it: ItemDefinition = Registry.items[k]
		if not fish_ids.has(String(it.id)):
			items.append([String(it.id), it.display_name])
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	build(enemies, fish, game_places(), items)


static func game_places() -> Array:
	var out: Array = []
	for d in RegionContent.DISCOVERIES:
		out.append([d[0], d[1]])
	out.append(["willowbrook", "Willowbrook"])
	out.append(["old_mine", "Old Mine"])
	for b in Geography.BIOMES:
		out.append([String(b.id), b.display_name])
	for k in FRONTIER_KINDS:
		out.append([k, FRONTIER_KINDS[k]])
	for e in Geography.LANDMARKS:
		out.append(["landmark_" + String(e.id), e.label])
	out.append(["vault", "Vault hall"])
	return out


## Maps a GameEvents location id to a place entry ("" if it is not one).
func place_key(location_id: String) -> String:
	if _labels.places.has(location_id):
		return location_id
	var kind := location_id.get_slice("_", 0)
	if FRONTIER_KINDS.has(kind):
		return kind
	return ""


func label(cat: String, id: String) -> String:
	return str(_labels.get(cat, {}).get(id, id))


func has(cat: String, id: String) -> bool:
	return found.has(cat) and found[cat].has(id)


## Records an entry. Returns true the first time; unknown ids are ignored.
func record(cat: String, id: String, day := 0) -> bool:
	if not _labels.has(cat) or not _labels[cat].has(id) or found[cat].has(id):
		return false
	found[cat][id] = day
	entry_added.emit(cat, id, label(cat, id))
	return true


func count(cat: String) -> int:
	return found[cat].size() if found.has(cat) else 0


func total(cat: String) -> int:
	return catalog[cat].size() if catalog.has(cat) else 0


func fraction(cat: String) -> float:
	return float(count(cat)) / float(maxi(total(cat), 1))


## Steps reached but not yet granted, as [cat, step index].
func due() -> Array:
	var out: Array = []
	for c in CATEGORIES:
		if total(c) == 0:
			continue
		for i in STEPS.size():
			if count(c) >= ceili(STEPS[i] * total(c)) and not granted.has("%s:%d" % [c, i]):
				out.append([c, i])
	return out


## Marks a step granted and returns its reward ({} if it was already granted).
func grant(cat: String, step: int) -> Dictionary:
	var k := "%s:%d" % [cat, step]
	if granted.has(k) or not REWARDS.has(cat) or step < 0 or step >= STEPS.size():
		return {}
	granted[k] = true
	return REWARDS[cat][step]


## The next reward of a category, for the journal: [needed count, reward] or [].
func next_goal(cat: String) -> Array:
	for i in STEPS.size():
		if not granted.has("%s:%d" % [cat, i]):
			return [ceili(STEPS[i] * total(cat)), REWARDS[cat][i]]
	return []


static func describe_reward(r: Dictionary) -> String:
	var parts := PackedStringArray()
	if r.has("gold"): parts.append("%d gold" % int(r.gold))
	if r.has("xp"): parts.append("%d XP" % int(r.xp))
	for e in r.get("items", []):
		var it := Registry.get_item(StringName(str(e[0])))
		parts.append("%s ×%d" % [it.display_name if it else str(e[0]), int(e[1])])
	return ", ".join(parts)


func to_dict() -> Dictionary:
	return {"found": found.duplicate(true), "granted": granted.keys()}


func load_dict(d: Dictionary) -> void:
	for c in CATEGORIES:
		found[c] = {}
	granted.clear()
	var f: Variant = d.get("found", {})
	if f is Dictionary:
		for c in CATEGORIES:
			if f.get(c) is Dictionary:
				for id in f[c]:
					# Keep entries the catalog no longer lists: data may come back.
					found[c][str(id)] = int(f[c][id])
	if d.get("granted") is Array:
		for k in d.granted:
			granted[str(k)] = true
