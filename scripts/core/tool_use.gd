class_name ToolUse
extends Node
## Contextual hotbar tools: hoe (till / clear soil), watering can (water / refill
## at water), seeds (plant), fishing rod (cast at water), hammer (build mode).
## Every action validates *before* the animation starts (clear feedback) and again
## inside the action callback at the impact frame (the world may have changed).

var player: Player
var farm: FarmManager
var build_mode: BuildMode
var construction: ConstructionManager


func handle(item: ItemDefinition, slot: int) -> void:
	if player == null or player.is_busy() or player.is_dead():
		return
	if item.is_seed():
		_plant(item)
		return
	match item.tool_type:
		&"hoe":
			_hoe(item.tool_tier)
		&"watering_can":
			_water(slot)
		&"fishing_rod":
			_fish(item, slot)
		&"hammer":
			if build_mode:
				if build_mode.is_active():
					build_mode.close()
				else:
					build_mode.open()


func target_point() -> Vector3:
	return player.global_position + player.facing_vector() * 0.9


## Points a tool of this tier reaches: one tile, a line of three (copper) or a
## 3 × 3 patch (iron), starting at the tile in front of the player.
func pattern(tier: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var f := player.facing_vector()
	f.y = 0.0
	# snap to the dominant axis so rows follow the farm grid
	f = Vector3(signf(f.x), 0, 0) if absf(f.x) > absf(f.z) else Vector3(0, 0, signf(f.z))
	var side := Vector3(-f.z, 0, f.x)
	var p0 := target_point()
	var rows := 3 if tier >= 2 else 1
	var cols := [-1, 0, 1] if tier >= 3 else [0]
	var seen := {}
	for k in rows:
		for j in cols:
			var p: Vector3 = p0 + f * float(k) + side * float(j)
			var c := FarmManager.cell_of(p)
			if seen.has(c):
				continue
			seen[c] = true
			out.append(p)
	return out


func _hoe(tier := 1) -> void:
	var p := target_point()
	var c := FarmManager.cell_of(p)
	if farm.plots.has(c):
		var pl := farm.plot_at(c)
		if str(pl.crop) == "":
			_act(&"chop", 0.5, func() -> void:
				var why := farm.untill(c)
				player.notify_text("Cleared the soil" if why == "" else why, why != ""))
		else:
			_fail(farm.describe(c))
		return
	var why := farm.can_till(p)
	if why != "":
		_fail(why)
		return
	var spots: Array[Vector3] = []
	for q in pattern(tier):
		if farm.can_till(q) == "":
			spots.append(q)
	if not player.stats.spend_stamina(6.0 + 2.0 * float(spots.size() - 1)):
		_fail("Too tired")
		return
	_act(&"chop", 0.55, func() -> void:
		var done := 0
		var first := ""
		for q in spots:
			var w := farm.till(q)
			if w == "":
				done += 1
				if done > 1:  # the swing's own puff covers the first tile
					Effects.burst(farm, q + Vector3(0, 0.15, 0), Color(0.45, 0.33, 0.22), 5)
			elif first == "":
				first = w
		if done == 0:
			player.notify_text(first, true)
			return
		player.wear_tool(&"hoe")
		player.dust_puff(6 + 2 * done)
		Sound.play_at(&"footstep_dirt", p, 0.7)
		player.progression.add_repeatable_xp(done, "till", "farm"))


func _water(slot: int) -> void:
	var st := player.inventory.get_slot(slot)
	if st == null:
		return
	var w := FishingZone.water_ahead(player.get_world_3d(), player.global_position + Vector3(0, 0.1, 0),
		player.facing_vector(), 2.4)
	if not w.is_empty():
		_act(&"pickup", 0.5, func() -> void:
			var s2 := player.inventory.get_slot(slot)
			if s2 and s2.item.max_charge > 0:
				s2.charge = s2.item.max_charge
				player.inventory.slot_changed.emit(slot)
				player.notify_text("Filled the watering can (%d)" % s2.charge)
				Sound.play_at(&"splash", w.point))
		return
	var c := FarmManager.cell_of(target_point())
	if not farm.plots.has(c):
		_fail("Water tilled soil, or face water to refill")
		return
	if st.charge == 0:
		_fail("The can is empty - refill it at the river or a pond")
		return
	var tier := st.item.tool_tier
	_act(&"interact", 0.55, func() -> void:
		var s2 := player.inventory.get_slot(slot)
		if s2 == null or s2.charge == 0 or not farm.plots.has(c):
			return
		# The tile in front first, then the rest of the pattern while water lasts.
		var cells: Array[Vector2i] = [c]
		for q in pattern(tier):
			var qc := FarmManager.cell_of(q)
			if qc != c and farm.plots.has(qc):
				cells.append(qc)
		var n := 0
		for qc in cells:
			if s2.charge == 0:
				break
			farm.water(qc)
			n += 1
			if s2.charge > 0:
				s2.charge -= 1
			Effects.burst(farm, farm.plot_center(qc) + Vector3(0, 0.2, 0), Color(0.55, 0.75, 1.0), 10 if n == 1 else 6)
		player.inventory.slot_changed.emit(slot)
		player.wear_tool(&"watering_can")
		Sound.play_at(&"splash", farm.plot_center(c), 1.3 - 0.05 * float(n - 1)))


func _plant(seed_item: ItemDefinition) -> void:
	var c := FarmManager.cell_of(target_point())
	var pl := farm.plot_at(c)
	if pl.is_empty():
		_fail("Till the soil with a hoe first")
		return
	if str(pl.crop) != "":
		_fail("Something is already growing here")
		return
	_act(&"pickup", 0.45, func() -> void:
		var why := farm.plant(c, seed_item, player.inventory)
		if why != "":
			player.notify_text(why, true)
		else:
			var d := Registry.get_crop(seed_item.seed_crop)
			player.notify_text("Planted %s" % (d.display_name if d else seed_item.display_name), false, seed_item.icon)
			Sound.play_at(&"rustle", farm.plot_center(c), 1.2))


func _fish(rod: ItemDefinition, slot: int) -> void:
	var w := FishingZone.water_ahead(player.get_world_3d(), player.global_position + Vector3(0, 0.1, 0),
		player.facing_vector(), 6.0)
	if w.is_empty():
		_fail("Face open water to fish")
		return
	var zone: FishingZone = w.zone
	if zone.def and rod.tool_tier < zone.def.min_rod_tier:
		_fail("You need a better rod for this water")
		return
	player.machine.change(&"fish", {"zone": zone, "rod": rod, "slot": slot})


func _act(anim: StringName, dur: float, action: Callable) -> void:
	player.machine.change(&"tool", {"anim": anim, "duration": dur, "impact": 0.6, "action": action,
		"face": target_point()})


func _fail(msg: String) -> void:
	player.notify_text(msg, true)
	Sound.play(&"ui_error")
