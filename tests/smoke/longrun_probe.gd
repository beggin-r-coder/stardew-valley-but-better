extends Node
## Long runs on the large world sizes: sprint the trade roads around a
## 1024 m or 2048 m Southreach (down the central road, along the far row, up
## the far west road, back along the first row), sampling memory, node and
## object counts, loaded cells and enemies every 2 km; then save and reload
## far from the start.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 30 res://tests/smoke/longrun_probe.tscn -- --width=2048
## Options: --width=512|1024|2048 (default 1024), --speed=M/S (default 18),
## --laps=N (default 1; from 2 on, the last lap must add little memory).
## Exits with the number of failed checks.
var game: Game
var failures := 0
var nudges := []
var samples := []
var crossings := 0
var travelled := 0.0
var frame_us := []

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: failures += 1

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func arg(name: String, fallback: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return float(a.get_slice("=", 1))
	return fallback

func _ready() -> void:
	game = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	run.call_deferred()

func sample(label: String) -> Dictionary:
	var f := game.frontier
	var s := {
		"label": label,
		"km": travelled / 1000.0,
		"static_mb": OS.get_static_memory_usage() / 1048576.0,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"live": f.live.size(),
		"jobs": f.jobs.size(),
		"enemies": get_tree().get_nodes_in_group(&"enemies").size(),
		"groves": PropBatch.Grove.library.size(),
	}
	print("  %-14s %5.1f km  mem %6.1f MB  nodes %5d  objects %6d  res %5d  orphans %3d  live %2d  enemies %3d  tree meshes %d" % [
		label, s.km, s.static_mb, s.nodes, s.objects, s.resources, s.orphans, s.live, s.enemies, s.groves])
	samples.append(s)
	return s

## Sprint along one axis to `target` (x or z), nudging past blockages.
func leg(axis: int, target: float) -> void:
	var p := game.player
	var f := game.frontier
	var g := f.geo
	var start := p.position
	var lane := start.z if axis == 0 else start.x
	var forward := target > (p.position.x if axis == 0 else p.position.z)
	var action := ("move_right" if forward else "move_left") if axis == 0 else ("move_down" if forward else "move_up")
	Input.action_press(action)
	Input.action_press("sprint")
	var last_cell := g.cell(p.position)
	var best := absf(target - (p.position.x if axis == 0 else p.position.z))
	var still := 0
	var next_sample := floorf(travelled / 2000.0) * 2000.0 + 2000.0
	var prev := p.position
	var tick := Time.get_ticks_usec()
	for i in 200000:
		await get_tree().physics_frame
		var now := Time.get_ticks_usec()
		frame_us.append(now - tick)
		tick = now
		var here := p.position
		travelled += Vector2(here.x - prev.x, here.z - prev.z).length()
		prev = here
		var c := g.cell(here)
		if c != last_cell:
			if f.distance(last_cell, c) != 1 or not g.valid(c):
				check(false, "continuous crossing %s -> %s" % [last_cell, c])
			crossings += 1
			last_cell = c
		var left := absf(target - (here.x if axis == 0 else here.z))
		if left < 1.5: break
		if left < best - 0.5:
			best = left
			still = 0
		else:
			still += 1
		# Off the road sideways, under the world, or stuck: note it and step on.
		var drift := absf((here.z if axis == 0 else here.x) - lane)
		if still > 90 or here.y < -3.0 or drift > 6.0 or p.is_dead():
			nudges.append("%s at (%.0f, %.1f, %.0f)%s" % ["stuck" if still > 90 else ("fell" if here.y < -3.0 else ("drift" if drift > 6.0 else "died")),
				here.x, here.y, here.z, "" if not p.is_dead() else " dead"])
			if p.is_dead():
				p.stats.health = p.stats.max_health
			var step := 8.0 * (1.0 if forward else -1.0)
			var to := Vector2(here.x + step, lane) if axis == 0 else Vector2(lane, here.z + step)
			game.systems._teleport(g.at(to) + Vector3.UP * 0.5)
			prev = p.position
			still = 0
			best = absf(target - (p.position.x if axis == 0 else p.position.z))
		if travelled >= next_sample:
			sample("road")
			next_sample += 2000.0
	Input.action_release(action)
	Input.action_release("sprint")

func run() -> void:
	await frames(6)
	var width := int(arg("width", 1024))
	var speed := arg("speed", 18.0)
	game.main_menu.seed_entry.text = "4242"
	var idx := [512, 1024, 2048].find(width)
	game.main_menu.extent.select(maxi(0, idx))
	game._on_new_game()
	await frames(10)
	var f := game.frontier
	var g := f.geo
	check(g.width == width, "world is %d m wide" % g.width)
	Settings.set_quality(Settings.Quality.MEDIUM)
	f.quality()
	var p := game.player
	p.movement.run_speed = speed
	p.movement.walk_speed = speed
	p.stats.max_health = 99999.0
	p.stats.health = 99999.0
	# road grid: columns at x = 96k, rows at z = 54 + 96m (see Geography.lane)
	var far_z := 54.0 + 96.0 * floorf((Geography.GATE + width - 40.0 - 54.0) / 96.0)
	var far_x := -96.0 * floorf((width - 144.0 - 40.0) / 96.0)
	print("== long run: %d m world, seed 4242, %.0f m/s, roads to z %.0f and x %.0f" % [width, speed, far_z, far_x])
	game.systems._teleport(g.at(Vector2(-1.0, 54.0)) + Vector3.UP * 0.5)
	await frames(60)
	var first := sample("start")
	var t0 := Time.get_ticks_msec()
	var laps := int(arg("laps", 1))
	var homes := []
	for lap in laps:
		await leg(1, far_z)          # south on the central road
		sample("far row")
		await leg(0, far_x)          # west along the far row
		sample("far corner")
		if lap == 0:
			var saved_at := p.position
			check(game.save_game() == "Game saved", "save at the far corner")
			# Reload at once: discovering the next post autosaves over this slot.
			var msg := game.load_game()
			check(msg != "No save found", "far-corner save loads (%s)" % msg)
			await frames(30)
			check(p.position.distance_to(saved_at) < 3.0, "player restored at the far corner (%.1f m off)" % p.position.distance_to(saved_at))
			check(f.live.has(g.cell(p.position)), "the far cell streams back in after loading")
			p.stats.max_health = 99999.0
			p.stats.health = 99999.0
			sample("reloaded")
		await leg(1, 54.0)           # north up the western road
		sample("west gate row")
		await leg(0, -1.0)           # east along the first row home
		homes.append(sample("home, lap %d" % (lap + 1)))
	var last: Dictionary = homes[-1]
	if laps > 1:
		var d: float = last.static_mb - homes[-2].static_mb
		check(d < 6.0, "a repeated lap adds little memory (%+.1f MB)" % d)
		check(last.nodes - homes[-2].nodes < 300, "or nodes (%+d)" % (last.nodes - homes[-2].nodes))
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("travelled %.1f km, %d cell crossings, %.0f s wall time" % [travelled / 1000.0, crossings, secs])
	frame_us.sort()
	print("frame us median %d p99 %d peak %d" % [frame_us[frame_us.size() / 2], frame_us[int(frame_us.size() * 0.99)], frame_us[-1]])
	check(travelled > width * 1.5, "covered %.1f km" % (travelled / 1000.0))
	for s in samples:
		if s.live > (2 * f.radius + 1) ** 2 or s.jobs > 2:
			check(false, "streaming limits at %.1f km" % s.km)
	var peak_enemies := 0
	for s in samples: peak_enemies = maxi(peak_enemies, s.enemies)
	check(peak_enemies <= 80, "enemy population stays bounded (peak %d)" % peak_enemies)
	# Growth between the first loaded state and coming home. Cells, enemies
	# and tree meshes churn; what remains should be small.
	var mid: Dictionary = samples[mini(2, samples.size() - 1)]
	print("growth from %s: mem %+.1f MB  nodes %+d  objects %+d  resources %+d" % [mid.label,
		last.static_mb - mid.static_mb, last.nodes - mid.nodes, last.objects - mid.objects, last.resources - mid.resources])
	check(last.static_mb - first.static_mb < 64.0, "memory after the run within 64 MB of the start (%+.1f MB)" % (last.static_mb - first.static_mb))
	check(last.nodes - first.nodes < 1500, "node count back near the start (%+d)" % (last.nodes - first.nodes))
	check(last.orphans < 50, "few orphan nodes (%d)" % last.orphans)
	print("road blockages nudged past: %d" % nudges.size())
	for n in nudges.slice(0, 20): print("    ", n)
	check(nudges.size() <= 6, "the roads are passable (%d nudges)" % nudges.size())
	print("LONGRUN width %d failures %d" % [width, failures])
	game.queue_free()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	get_tree().quit(failures)
