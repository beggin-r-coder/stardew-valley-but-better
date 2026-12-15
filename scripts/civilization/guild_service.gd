class_name GuildService
extends RefCounted
## Adventurers' Guild: registration, rank points (Bronze .. Mythril) and the
## procedural contract board.
##
## Contracts are generated from ContractGenerationDefinitions with a deterministic
## seed (board seed = hash(save seed, board index)), so the same board is rebuilt
## identically after a reload and a reload cannot reroll it. Only targets the
## player's rank allows, with counts and rewards inside the authored bounds (and a
## global reward cap). Each contract's reward is granted exactly once.

signal changed
signal rank_up(rank: int)

enum CState { BOARD, ACTIVE, READY, CLAIMED, EXPIRED }

var registered := false
var points := 0
var board_index := 0       # how many boards have been generated (seed input)
var next_refresh_h := 0.0
var contracts: Array = []  # [{id, kind, title, type, target, label, count, progress, gold, points, combat, expires_h, state}]
var seed_value := 1
var cfg: Dictionary = {}
var _next_id := 1


func setup(p_cfg: Dictionary) -> void:
	cfg = p_cfg


func ranks() -> Array:
	return cfg.get("ranks", ["Bronze"])


func rank() -> int:
	var th: Array = cfg.get("rank_points", [0])
	var r := 0
	for i in th.size():
		if points >= int(th[i]):
			r = i
	return r


func rank_name(r := -1) -> String:
	var n := ranks()
	return str(n[clampi(rank() if r < 0 else r, 0, n.size() - 1)])


func points_to_next() -> int:
	var th: Array = cfg.get("rank_points", [0])
	var r := rank()
	return int(th[r + 1]) - points if r + 1 < th.size() else 0


func add_points(n: int) -> void:
	if n <= 0:
		return
	var before := rank()
	points = mini(points + n, 1000000)
	if rank() > before:
		rank_up.emit(rank())
	changed.emit()


func board() -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return int(c.state) == CState.BOARD)


func active() -> Array:
	return contracts.filter(func(c: Dictionary) -> bool: return int(c.state) in [CState.ACTIVE, CState.READY])


func find(cid: String) -> Dictionary:
	for c in contracts:
		if str(c.id) == cid:
			return c
	return {}


# ------------------------------------------------------------------ generation
func board_size() -> int:
	return clampi(int(cfg.get("board_min", 3)) + rank(), int(cfg.get("board_min", 3)), int(cfg.get("board_max", 6)))


## Builds a fresh board for this board index. Deterministic for (seed, index, rank).
func generate_board(now_h: float) -> void:
	board_index += 1
	contracts = contracts.filter(func(c: Dictionary) -> bool: return int(c.state) in [CState.ACTIVE, CState.READY])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d" % [seed_value, board_index])
	var fams := CivData.contracts.filter(func(f: ContractGenerationDefinition) -> bool:
		return not f.targets_for_rank(rank()).is_empty())
	var used := {}
	var tries := 0
	while board().size() < board_size() and tries < 40 and not fams.is_empty():
		tries += 1
		var fam: ContractGenerationDefinition = _weighted(fams, rng)
		var opts := fam.targets_for_rank(rank())
		var t: Dictionary = opts[rng.randi_range(0, opts.size() - 1)]
		var key := "%s/%s" % [fam.kind, t.get("target", "")]
		if used.has(key):
			continue
		used[key] = true
		contracts.append(make_contract(fam, t, rng, now_h))
	next_refresh_h = (floor(now_h / 24.0) + 1.0) * 24.0 + float(cfg.get("refresh_hour", 6.0))
	changed.emit()


func _weighted(fams: Array, rng: RandomNumberGenerator) -> ContractGenerationDefinition:
	var total := 0.0
	for f: ContractGenerationDefinition in fams:
		total += f.weight
	var x := rng.randf() * total
	for f: ContractGenerationDefinition in fams:
		x -= f.weight
		if x <= 0.0:
			return f
	return fams[-1]


func make_contract(fam: ContractGenerationDefinition, t: Dictionary, rng: RandomNumberGenerator, now_h: float) -> Dictionary:
	var c: Array = t.get("count", [1, 1])
	var g: Array = t.get("gold_each", [1, 1])
	var count := rng.randi_range(int(c[0]), int(c[1]))
	var gold := 0
	for i in count:
		gold += rng.randi_range(int(g[0]), int(g[1]))
	gold = clampi(gold, 1, int(cfg.get("reward_cap", 400)))
	var cid := "c%d" % _next_id
	_next_id += 1
	return {"id": cid, "kind": String(fam.kind), "title": fam.title_format % str(t.get("label", t.get("target", ""))),
		"type": fam.objective_type, "target": str(t.get("target", "")), "label": str(t.get("label", "")),
		"count": count, "progress": 0, "gold": gold, "points": int(t.get("points", 10)) + count,
		"combat": fam.combat, "expires_h": now_h + fam.expiry_hours, "state": CState.BOARD}


# ------------------------------------------------------------------ player actions
func register(wallet: Wallet) -> String:
	if registered:
		return "Already registered"
	if not wallet.spend(int(cfg.get("registration_fee", 20)), "service:guild_registration"):
		return "Not enough gold"
	registered = true
	changed.emit()
	return ""


func accept(cid: String) -> String:
	if not registered:
		return "Register with the guild first"
	var c := find(cid)
	if c.is_empty() or int(c.state) != CState.BOARD:
		return "That contract is no longer on the board"
	if active().size() >= int(cfg.get("max_active", 3)):
		return "You already hold %d contracts" % int(cfg.get("max_active", 3))
	c.state = CState.ACTIVE
	changed.emit()
	return ""


func abandon(cid: String) -> bool:
	var c := find(cid)
	if c.is_empty() or not int(c.state) in [CState.ACTIVE, CState.READY]:
		return false
	c.state = CState.EXPIRED
	points = maxi(points - int(cfg.get("abandon_penalty_points", 5)), 0)
	changed.emit()
	return true


## Progress from a gameplay fact (same kinds as QuestService.on_event).
func on_event(kind: String, target: StringName, qty: int) -> void:
	var touched := false
	for c in contracts:
		if int(c.state) != CState.ACTIVE or str(c.type) == "deliver":
			continue
		if not QuestService.OBJECTIVE_EVENTS.get(str(c.type), []).has(kind):
			continue
		if str(c.target) != "" and StringName(str(c.target)) != target:
			continue
		c.progress = mini(int(c.progress) + maxi(qty, 1), int(c.count))
		if int(c.progress) >= int(c.count):
			c.state = CState.READY
		touched = true
	if touched:
		changed.emit()


func is_ready(c: Dictionary, inv: Inventory) -> bool:
	if str(c.type) == "deliver":
		return int(c.state) == CState.ACTIVE and inv.count_item(StringName(str(c.target))) >= int(c.count)
	return int(c.state) == CState.READY


## Claims a finished contract: returns {"gold", "points"} once, {} otherwise.
func claim(cid: String, inv: Inventory) -> Dictionary:
	var c := find(cid)
	if c.is_empty() or not is_ready(c, inv):
		return {}
	if str(c.type) == "deliver":
		if not inv.remove_item(StringName(str(c.target)), int(c.count)):
			return {}
		GameEvents.note("delivered")
		GameEvents.item_delivered.emit(StringName(str(c.target)), int(c.count), &"kael")
	c.state = CState.CLAIMED
	var out := {"gold": int(c.gold), "points": int(c.points)}
	add_points(int(c.points))
	changed.emit()
	return out


# ------------------------------------------------------------------ time
## WorldSimulation hook: expire old contracts and refresh the board each morning.
func simulate(_from_h: float, to_h: float) -> void:
	var touched := false
	for c in contracts:
		if int(c.state) in [CState.BOARD, CState.ACTIVE] and to_h >= float(c.expires_h):
			c.state = CState.EXPIRED
			touched = true
	# finished history is not needed beyond the last few (bounded save size)
	var keep: Array = []
	for c in contracts:
		if not int(c.state) in [CState.CLAIMED, CState.EXPIRED]:
			keep.append(c)
	contracts = keep
	if to_h >= next_refresh_h:
		generate_board(to_h)
		touched = true
	if touched:
		changed.emit()


func to_dict() -> Dictionary:
	return {"registered": registered, "points": points, "board": board_index, "next": next_refresh_h,
		"seed": seed_value, "contracts": contracts.duplicate(true), "next_id": _next_id}


func load_dict(d: Dictionary) -> void:
	registered = bool(d.get("registered", false))
	points = maxi(int(d.get("points", 0)), 0)
	board_index = maxi(int(d.get("board", 0)), 0)
	next_refresh_h = float(d.get("next", 0.0))
	seed_value = int(d.get("seed", seed_value))
	_next_id = maxi(int(d.get("next_id", 1)), 1)
	contracts.clear()
	if d.get("contracts") is Array:
		for c in d["contracts"]:
			if c is Dictionary and c.has("id") and c.has("type"):
				var cc: Dictionary = c.duplicate()
				cc.count = maxi(int(cc.get("count", 1)), 1)
				cc.progress = clampi(int(cc.get("progress", 0)), 0, int(cc.count))
				cc.gold = clampi(int(cc.get("gold", 0)), 0, int(cfg.get("reward_cap", 400)))
				cc.state = clampi(int(cc.get("state", 0)), 0, CState.EXPIRED)
				contracts.append(cc)
	changed.emit()
