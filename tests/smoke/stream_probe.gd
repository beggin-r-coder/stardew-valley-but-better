extends Node
## Streaming profile: what loading new Southreach areas costs the main thread
## while the player walks or sprints, and what a fast-travel arrival costs.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 30 res://tests/smoke/stream_probe.tscn
## Options after `--`: --quality=0..3 (default 2), --cells=N rows to walk
## (default 12), --speed=M/S (default: normal sprint).
## Headless timings measure CPU work only (no GPU, no shader compiles). They
## compare builds on one machine; they are not phone frame times.
## Exits with the number of failed checks.
var game: Game
var failures := 0
var boot_us := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

## Timestamps the edges of the physics and process passes so a frame splits
## into physics, scripts and everything else (navigation sync, rendering,
## message queue).
class Edge extends Node:
	var first := true
	var sink: Callable
	func _init(f: bool, s: Callable) -> void:
		first = f
		sink = s
		process_priority = -100000 if f else 100000
		process_physics_priority = -100000 if f else 100000
	func _process(_d: float) -> void: sink.call(&"proc", first)
	func _physics_process(_d: float) -> void: sink.call(&"phys", first)

var acc := {"phys": 0, "proc": 0}
var _mark := {}

func _edge(kind: StringName, first: bool) -> void:
	var now := Time.get_ticks_usec()
	if first: _mark[kind] = now
	elif _mark.has(kind): acc[kind] += now - _mark[kind]

func take_split() -> Array:
	var r := [acc.phys, acc.proc]
	acc.phys = 0
	acc.proc = 0
	return r

func _ready() -> void:
	add_child(Edge.new(true, _edge))
	add_child(Edge.new(false, _edge))
	var t := Time.get_ticks_usec()
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	boot_us = Time.get_ticks_usec() - t
	run.call_deferred()

func arg(name: String, fallback: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return float(a.get_slice("=", 1))
	return fallback

static func pct(sorted: Array, q: float) -> int:
	if sorted.is_empty(): return 0
	return sorted[mini(sorted.size() - 1, int(sorted.size() * q))]

func report(label: String, samples: Array) -> Dictionary:
	var s := samples.duplicate()
	s.sort()
	var over16 := s.filter(func(v: int) -> bool: return v > 16000).size()
	var over8 := s.filter(func(v: int) -> bool: return v > 8000).size()
	print("%-22s frames %5d  median %6d us  p95 %6d  p99 %6d  peak %6d  >8ms %d  >16ms %d" % [
		label, s.size(), pct(s, .5), pct(s, .95), pct(s, .99), pct(s, 1.0), over8, over16])
	return {"p99": pct(s, .99), "peak": pct(s, 1.0), "over16": over16}

func print_prof(f: Frontier) -> void:
	var names := f.prof.keys()
	names.sort()
	for k in names:
		var e: Array = f.prof[k]
		print("  %-14s n %4d  mean %6d us  peak %6d us" % [k, e[0], e[1] / maxi(1, e[0]), e[2]])

func run() -> void:
	await frames(6)
	game.main_menu.seed_entry.text = "47"
	var tn := Time.get_ticks_usec()
	game._on_new_game()
	print("== loading: game scene %d ms, new game %d ms" % [boot_us / 1000, (Time.get_ticks_usec() - tn) / 1000])
	await frames(10)
	var f := game.frontier
	var g := f.geo
	var quality := int(arg("quality", 2))
	Settings.set_quality(quality)
	f.quality()
	print("== stream profile: quality %d, radius %d, budget %d us" % [quality, f.radius, f.budget_us])
	var p := game.player
	var speed := arg("speed", 0.0)
	if speed > 0.0:
		p.movement.run_speed = speed
		p.movement.walk_speed = speed
	# start on the southern road just past the gate, fully loaded
	game.systems._teleport(g.at(g.center(Vector2i.ZERO)) + Vector3.UP * 0.3)
	var ring := 0
	for i in 600:
		await frames(1)
		ring = 0
		for x in range(-f.radius, f.radius + 1):
			for y in range(-f.radius, f.radius + 1):
				var k := Vector2i(x, y)
				if not g.valid(k) or (f.live.has(k) and not f.pending.has(k)): ring += 1
		if ring == (2 * f.radius + 1) ** 2 and f.jobs.is_empty(): break
	print("start ring settled: %d cells" % ring)
	f.prof.clear()
	var rows := int(arg("cells", 12))
	var walk_frontier := []
	var walk_process := []
	var start_c := g.cell(p.position)
	var crossed := 0
	var last := start_c
	Input.action_press("move_down")
	Input.action_press("sprint")
	var t := 0
	var tick := Time.get_ticks_usec()
	var w_phys := []
	var w_proc := []
	var w_other := []
	take_split()
	var ab := "--ab" in OS.get_cmdline_user_args()
	var conds := ["none", "Enemy", "EncounterZone", "road_wisp.gd", "fauna.gd", "AnimationController"]
	var by_cond := {}
	var syncs := 0
	var paused := []
	while crossed < rows and t < rows * 900:
		if ab and t % 30 == 0:
			for n in paused:
				if is_instance_valid(n): n.process_mode = Node.PROCESS_MODE_INHERIT
			paused.clear()
			var cond: String = conds[(t / 30) % conds.size()]
			if cond != "none":
				for n in get_tree().root.find_children("*", "", true, false):
					if kind_of(n) == cond or (cond == "Enemy" and n is Enemy):
						n.process_mode = Node.PROCESS_MODE_DISABLED
						paused.append(n)
		await get_tree().process_frame
		t += 1
		var now := Time.get_ticks_usec()
		walk_frontier.append(f.frame_us)
		walk_process.append(now - tick)
		var sp := take_split()
		w_phys.append(sp[0])
		w_proc.append(sp[1])
		w_other.append(now - tick - sp[0] - sp[1])
		if ab and t % 30 > 2:
			var key: String = conds[((t - 1) / 30) % conds.size()]
			if not by_cond.has(key): by_cond[key] = []
			by_cond[key].append(now - tick)
		tick = now
		var c := g.cell(p.position)
		if c != last:
			crossed += 1
			last = c
			if crossed == rows / 2: tally()
		var sy: int = f.prof.get("sync_ensure", [0])[0]
		if sy > syncs:
			syncs = sy
			print("  catch-up load at crossing %d, cell %s, %d us" % [crossed, c, f.prof.sync_ensure[2]])
		if p.position.y < -3 or p.is_dead(): break
	Input.action_release("move_down")
	Input.action_release("sprint")
	for n in paused:
		if is_instance_valid(n): n.process_mode = Node.PROCESS_MODE_INHERIT
	for key in by_cond:
		var xs: Array = by_cond[key]
		xs.sort()
		print("  A/B paused %-20s frames %4d  median %6d us  p95 %6d" % [key, xs.size(), xs[xs.size() / 2], pct(xs, .95)])
	var dist := p.position.distance_to(g.at(g.center(start_c)))
	print("walked %d cells (%.0f m) in %d frames, %.1f m/s" % [crossed, dist, t, dist / maxf(1.0, t / 30.0)])
	check(crossed >= mini(rows, 8), "walked south through %d cells" % crossed)
	var fr := report("frontier per frame", walk_frontier)
	var wf := report("whole frame (wall)", walk_process)
	report("  physics pass", w_phys)
	report("  process pass", w_proc)
	report("  engine/other", w_other)
	print_prof(f)
	var sync: Array = f.prof.get("sync_ensure", [0, 0, 0])
	print("sync catch-up loads while walking: %d" % sync[0])
	check(sync[0] == 0, "streaming kept ahead of the player (no blocking catch-up loads)")
	# fast travel: arrival cost, frames until the 5x5 ring is settled
	f.prof.clear()
	var arrive := []
	var target := Vector2i(-3, 6) if g.valid(Vector2i(-3, 6)) else Vector2i(0, 6)
	var t0 := Time.get_ticks_usec()
	f.ensure(target)
	game.systems._teleport(g.at(g.center(target)) + Vector3.UP * 0.3)
	var first := Time.get_ticks_usec() - t0
	var settle := 0
	for i in 240:
		await get_tree().process_frame
		arrive.append(f.frame_us)
		settle = i + 1
		if f.pending.is_empty() and f.jobs.is_empty() and f.live.size() >= mini(9, (2 * f.radius + 1) ** 2): break
	print("fast travel: blocking arrival %d us, ring settled after %d frames" % [first, settle])
	report("after arrival", arrive)
	print_prof(f)
	# the same sprinting inside an already loaded area: movement without streaming
	await frames(150)
	var local := []
	var tick2 := Time.get_ticks_usec()
	for i in 240:
		if i % 60 == 0:
			Input.action_release("move_left" if (i / 60) % 2 else "move_right")
			Input.action_press("move_right" if (i / 60) % 2 else "move_left")
			Input.action_press("sprint")
		await get_tree().process_frame
		var now2 := Time.get_ticks_usec()
		local.append(now2 - tick2)
		tick2 = now2
	for a in ["move_left", "move_right", "sprint"]: Input.action_release(a)
	print("loaded cells during local sprint: %d, pending %d" % [f.prof.get("integrate", [0])[0], f.pending.size()])
	report("sprint, no streaming", local)
	await transitions(f)
	if "--attribute" in OS.get_cmdline_user_args():
		await attribute()
	print("STREAM walk_p99 %d walk_peak %d over16 %d frame_p99 %d frame_over16 %d arrival %d failures %d" % [fr.p99, fr.peak, fr.over16, wf.p99, wf.over16, first, failures])
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit(failures)


var sprinting := false
var _flip := 0

func median_frame(n: int) -> int:
	var xs := []
	var tick := Time.get_ticks_usec()
	for i in n:
		if sprinting:
			_flip += 1
			if _flip % 40 == 0:
				var right := (_flip / 40) % 2 == 0
				Input.action_release("move_left" if right else "move_right")
				Input.action_press("move_right" if right else "move_left")
				Input.action_press("sprint")
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		xs.append(now - tick)
		tick = now
	xs.sort()
	return xs[xs.size() / 2]

## Standing still, pause one subtree at a time and compare with a baseline
## measured right before it. Rough by nature (paused nodes still render), but
## it ranks the costs.
func attribute() -> void:
	print("== attribution (sprinting in a loaded area, median frame us)")
	await frames(150)
	sprinting = true
	var subjects := []
	for n in game.get_children(): subjects.append(n)
	if game.world:
		for n in game.world.get_children(): subjects.append(n)
	for n in game.player.get_children(): subjects.append(n)
	subjects.erase(game.world)
	subjects.erase(game.player)
	var parts := get_tree().root.find_children("*", "CPUParticles3D", true, false)
	var rows := []
	for n in subjects:
		if not is_instance_valid(n): continue
		var base := await median_frame(40)
		var mode: Node.ProcessMode = n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		var m := await median_frame(40)
		n.process_mode = mode
		rows.append([base - m, base, str(n.name), n.get_class(), n.get_child_count()])
	# inside the frontier: pause every descendant of one kind at a time
	var kinds := {}
	for n in game.frontier.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		var kind: String = sc.get_global_name() if sc and sc.get_global_name() != "" else (sc.resource_path.get_file() if sc else n.get_class())
		if not kinds.has(kind): kinds[kind] = []
		kinds[kind].append(n)
	var krows := []
	for kind in kinds:
		var list: Array = kinds[kind]
		var base := await median_frame(30)
		for n in list: n.process_mode = Node.PROCESS_MODE_DISABLED
		var m := await median_frame(30)
		for n in list: n.process_mode = Node.PROCESS_MODE_INHERIT
		krows.append([base - m, base, kind, list.size()])
	krows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r in krows.slice(0, 10):
		print("  frontier kind saves %6d of %6d us  %s x%d" % r)
	var b2 := await median_frame(40)
	for p in parts: p.process_mode = Node.PROCESS_MODE_DISABLED
	var m2 := await median_frame(40)
	for p in parts: p.process_mode = Node.PROCESS_MODE_INHERIT
	rows.append([b2 - m2, b2, "all CPUParticles3D (%d)" % parts.size(), "", 0])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r in rows.slice(0, 12):
		print("  saves %6d of %6d us  %s (%s, %d children)" % r)


func kind_of(n: Node) -> String:
	var sc: Script = n.get_script()
	if sc == null: return n.get_class()
	return sc.get_global_name() if sc.get_global_name() != "" else sc.resource_path.get_file()

func tally() -> void:
	var phys := {}
	var proc := {}
	for n in get_tree().root.find_children("*", "", true, false):
		if n.is_physics_processing(): phys[kind_of(n)] = phys.get(kind_of(n), 0) + 1
		if n.is_processing(): proc[kind_of(n)] = proc.get(kind_of(n), 0) + 1
	print("  physics-processing nodes: ", phys)
	print("  processing nodes: ", proc)


func timed(label: String, work: Callable) -> int:
	var t := Time.get_ticks_usec()
	work.call()
	var us := Time.get_ticks_usec() - t
	await frames(2)
	var after := []
	var tick := Time.get_ticks_usec()
	for i in 20:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		after.append(now - tick)
		tick = now
	after.sort()
	print("  %-26s blocking %6d us, next 20 frames peak %6d us" % [label, us, after[-1]])
	return us

## Area changes that build synchronously behind the screen fade.
func transitions(f: Frontier) -> void:
	print("== area transitions")
	var shaft := Frontier.NONE
	for x in range(0, -12, -1):
		for y in range(0, 14):
			if f.geo.valid(Vector2i(x, y)) and f.is_shaft(Vector2i(x, y)):
				shaft = Vector2i(x, y)
				break
		if shaft != Frontier.NONE: break
	if shaft != Frontier.NONE:
		f.ensure(shaft)
		game.systems._teleport(f.geo.at(f.geo.center(shaft)) + Vector3.UP * 0.3)
		await frames(30)
		await timed("cavern enter", func() -> void: f.enter(shaft))
		await timed("cavern leave", func() -> void: f.leave())
	await timed("save game", func() -> void: game.save_game())
	await timed("load game", func() -> void: game.load_game())
	var civ := game.systems.civ
	await timed("village enter", func() -> void: civ.enter_village(true))
	await timed("village leave", func() -> void: civ.leave_village(true))
