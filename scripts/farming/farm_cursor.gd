class_name FarmCursor
extends Interactable
## One shared Interactable for all farm plots (instead of an Area3D per crop):
## FarmManager moves it onto the plot in front of the player. Mature crop:
## "Harvest" (short timed pick-up). Otherwise: "Inspect" shows the plot status.

var farm: FarmManager
var cell := Vector2i(1 << 20, 0)
var _poll := 0.0


func _ready() -> void:
	kind = Kind.INSTANT
	focus_priority = 1
	player_animation = &"pickup"
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.45
	cs.shape = sh
	cs.position.y = 0.3
	add_child(cs)
	monitorable = false


func _physics_process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0 or farm == null or farm.player == null:
		return
	_poll = 0.1
	var p := farm.player
	if p.is_busy() and p.machine.current_name != &"gather":
		return
	var best := Vector2i(1 << 20, 0)
	var best_d := 1.5
	var ahead := p.global_position + p.facing_vector() * 0.8
	for c in [FarmManager.cell_of(ahead), FarmManager.cell_of(p.global_position),
			FarmManager.cell_of(p.global_position + p.facing_vector() * 1.4)]:
		if farm.plots.has(c):
			var d := farm.plot_center(c).distance_to(ahead)
			if d < best_d:
				best_d = d
				best = c
	if best.x == 1 << 20:
		if monitorable:
			monitorable = false
			cell = best
		return
	cell = best
	global_position = farm.plot_center(best)
	monitorable = true


func _target() -> Dictionary:
	return farm.plot_at(cell) if farm else {}


func get_prompt(_player: Node) -> String:
	var pl := _target()
	if pl.is_empty():
		return ""
	var d := farm.crop_def(pl)
	if d and farm.is_mature(pl):
		return "Harvest %s" % d.display_name
	return "Inspect  (%s)" % farm.describe(cell)


func get_duration(_player: Node) -> float:
	return 0.45


func begin(player: Node) -> bool:
	var pl := _target()
	kind = Kind.TIMED if not pl.is_empty() and farm.is_mature(pl) else Kind.INSTANT
	return super.begin(player)


func _on_completed(player: Node) -> void:
	var p := player as Player
	if p == null:
		return
	var pl := _target()
	if pl.is_empty():
		return
	if not farm.is_mature(pl):
		p.notify_text(farm.describe(cell))
		return
	var r := farm.harvest(cell, p.inventory)
	if not r.ok:
		p.notify_text(r.reason, true)
		Sound.play(&"ui_error")
		return
	for g in r.items:
		var it: ItemDefinition = g[0]
		p.notify_text("+%d %s" % [g[1], it.display_name], false, it.icon)
	p.progression.add_repeatable_xp(int(r.xp), "harvest_%s" % (r.crop as CropDefinition).id, "harvest")
	Sound.play(&"pickup")
	Effects.burst(farm, farm.plot_center(cell) + Vector3(0, 0.3, 0), Color(0.6, 0.75, 0.3), 10)
