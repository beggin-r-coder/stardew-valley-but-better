class_name ProductionState
extends RefCounted
## Persistent state of one processing station (furnace, cooking pot, sawmill...).
## Pure data + rules, no nodes: WorldSimulation advances it by whole spans of game
## hours, so a furnace keeps smelting while the player is in the mine or asleep and
## an idle station costs nothing.
##
## Jobs take their ingredients when queued (atomically) and remember exactly what
## was taken, so cancelling refunds precisely that. A job completes exactly once: it
## leaves the queue only after its output fits into the output inventory; otherwise
## the station stalls with "Output full" until there is room.

const MAX_QUEUE := 6
const OUTPUT_SLOTS := 6
const FUEL_SLOTS := 2

var id := ""
var station_id: StringName = &""
var queue: Array = []  # {r: recipe id, p: progress hours, taken: [[item, qty]]}
var fuel := Inventory.new(FUEL_SLOTS, 0)
var output := Inventory.new(OUTPUT_SLOTS, 0)
var burn_left := 0.0
var status := "Idle"


func _init(p_id := "", p_station: StringName = &"") -> void:
	id = p_id
	station_id = p_station
	fuel.accept_filter = func(it: ItemDefinition) -> bool: return it.fuel_hours > 0.0


static func uses_fuel(station: StringName) -> bool:
	return station in [&"furnace", &"campfire", &"cooking_pot", &"stove"]


func is_empty() -> bool:
	return queue.is_empty() and output.used_slots() == 0 and fuel.used_slots() == 0


func is_working() -> bool:
	return not queue.is_empty() and status == "Working"


## Queues one job, taking its ingredients from `inv`. Returns "" or a reason.
func enqueue(recipe: CraftingRecipe, inv: Inventory) -> String:
	if recipe == null or not recipe.is_processing():
		return "Can't make that here"
	if not recipe.can_use_station(station_id):
		return "Wrong station"
	if queue.size() >= MAX_QUEUE:
		return "Queue is full"
	var taken := CraftingService.take_ingredients(recipe, inv)
	if taken.is_empty():
		return "Missing ingredients"
	queue.append({"r": String(recipe.id), "p": 0.0, "taken": taken})
	if status == "Idle":
		status = "Working"
	return ""


## Cancels a queued job and returns its ingredients to `inv` (all or nothing).
func cancel(index: int, inv: Inventory) -> String:
	if index < 0 or index >= queue.size():
		return "Nothing to cancel"
	var sim := inv.snapshot()
	for e in queue[index].taken:
		var it := Registry.get_item(StringName(str(e[0])))
		if it and not sim.add_item_atomic(it, int(e[1])):
			return "Your bag is full"
	inv.commit_from(sim)
	queue.remove_at(index)
	if queue.is_empty():
		status = "Idle"
	return ""


## Takes everything from the output inventory that fits into `inv`.
func collect(inv: Inventory) -> int:
	var moved := 0
	for i in output.capacity:
		var st := output.get_slot(i)
		if st == null:
			continue
		var left := inv.add_item(st.item, st.quantity)
		var n := st.quantity - left
		if n > 0:
			output.remove_from_slot(i, n)
			moved += n
	if moved > 0 and status == "Output full":
		status = "Working"
	return moved


func add_fuel(inv: Inventory, slot: int) -> String:
	var st := inv.get_slot(slot)
	if st == null or st.item.fuel_hours <= 0.0:
		return "That doesn't burn"
	var left := fuel.add_item(st.item, st.quantity)
	var n := st.quantity - left
	if n <= 0:
		return "Fuel slots are full"
	inv.remove_from_slot(slot, n)
	return ""


## Output + fuel + every queued job's ingredients into `inv`. With dry_run only
## checks that it all fits. Used before a station is demolished (nothing is lost).
func refund_into(inv: Inventory, dry_run: bool) -> bool:
	var sim := inv.snapshot()
	for src in [output, fuel]:
		for i in (src as Inventory).capacity:
			var st := (src as Inventory).get_slot(i)
			if st and not sim.add_stack(st):
				return false
	for job in queue:
		for e in job.taken:
			var it := Registry.get_item(StringName(str(e[0])))
			if it and not sim.add_item_atomic(it, int(e[1])):
				return false
	if not dry_run:
		inv.commit_from(sim)
		queue.clear()
		output.clear()
		fuel.clear()
		status = "Idle"
	return true


## True when the job at the head of the queue burns fuel.
func requires_fuel_now() -> bool:
	var r := head_recipe()
	return r != null and r.requires_fuel


func head_recipe() -> CraftingRecipe:
	return Registry.get_recipe(StringName(str(queue[0].r))) if not queue.is_empty() else null


func head_fraction() -> float:
	var r := head_recipe()
	if r == null:
		return 0.0
	return clampf(float(queue[0].p) / maxf(r.processing_hours, 0.001), 0.0, 1.0)


func fuel_hours_left() -> float:
	var h := burn_left
	for i in fuel.capacity:
		var st := fuel.get_slot(i)
		if st:
			h += st.item.fuel_hours * st.quantity
	return h


func _burn_next() -> bool:
	for i in range(fuel.capacity - 1, -1, -1):
		var st := fuel.get_slot(i)
		if st:
			burn_left += st.item.fuel_hours
			fuel.remove_from_slot(i, 1)
			return true
	return false


## Advances by `hours` of game time. Returns the recipes completed (in order).
func simulate(hours: float) -> Array:
	var done: Array = []
	var t := hours
	var guard := 0
	while not queue.is_empty() and guard < 1000:
		guard += 1
		var job: Dictionary = queue[0]
		var r := Registry.get_recipe(StringName(str(job.r)))
		if r == null:
			# content removed in an update: give the ingredients back via the output
			for e in job.taken:
				var it := Registry.get_item(StringName(str(e[0])))
				if it:
					output.add_item(it, int(e[1]))
			queue.pop_front()
			continue
		if float(job.p) >= r.processing_hours - 0.0001:
			if output.add_item_atomic(r.output_item, r.output_quantity):
				queue.pop_front()
				done.append(r)
				continue
			status = "Output full"
			return done
		if t <= 0.000001:
			break
		var step := minf(t, r.processing_hours - float(job.p))
		if r.requires_fuel:
			if burn_left <= 0.000001 and not _burn_next():
				status = "Needs fuel"
				return done
			step = minf(step, burn_left)
			burn_left = maxf(burn_left - step, 0.0)
		job.p = float(job.p) + step
		t -= step
	status = "Working" if not queue.is_empty() else "Idle"
	return done


func to_dict() -> Dictionary:
	return {"station": String(station_id), "queue": queue.duplicate(true), "fuel": fuel.to_dict(),
		"out": output.to_dict(), "burn": burn_left, "status": status}


func load_dict(d: Dictionary) -> void:
	station_id = StringName(str(d.get("station", station_id)))
	queue.clear()
	for j in d.get("queue", []):
		if j is Dictionary and str(j.get("r", "")) != "":
			var taken: Array = []
			for e in j.get("taken", []):
				if e is Array and e.size() == 2:
					taken.append([str(e[0]), maxi(int(e[1]), 0)])
			queue.append({"r": str(j.r), "p": maxf(float(j.get("p", 0.0)), 0.0), "taken": taken})
		if queue.size() >= MAX_QUEUE:
			break
	fuel.load_dict(d.get("fuel", {}) if d.get("fuel") is Dictionary else {}, Registry.item_resolver())
	output.load_dict(d.get("out", {}) if d.get("out") is Dictionary else {}, Registry.item_resolver())
	burn_left = clampf(float(d.get("burn", 0.0)), 0.0, 100.0)
	status = str(d.get("status", "Idle"))
