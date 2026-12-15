extends Node
## Debug: writes a top-down occupancy map of the region (2 px per metre).
##   godot --headless --path . res://tools/debug/region_map.tscn -- --out=/tmp/map.png
## dark = solid colliders, blue = below water line, green shades = terrain height,
## red = resource nodes, yellow = interactables, white = spawn.

var out := "user://region_map.png"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var g: Node = load("res://scenes/core/game.tscn").instantiate()
	add_child(g)
	_run.call_deferred(g)


func _run(g: Node) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_viewport().get_world_3d().direct_space_state
	const PPM := 4
	var x0 := -40.0
	var z0 := -38.0
	var w := 84 * PPM
	var h := 76 * PPM
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for iy in h:
		for ix in w:
			var x := x0 + (ix + 0.5) / PPM
			var z := z0 + (iy + 0.5) / PPM
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -10, z), 1)
			var hit := space.intersect_ray(q)
			var c := Color.BLACK
			if hit:
				var y: float = hit.position.y
				var col: Object = hit.collider
				var is_terrain := col is StaticBody3D and String(col.name).to_lower().contains("terrain")
				if y < -0.5:
					c = Color(0.2, 0.35, 0.7)
				elif is_terrain:
					var t := clampf((y + 1.0) / 6.0, 0.0, 1.0)
					c = Color(0.25, 0.45, 0.2).lerp(Color(0.75, 0.8, 0.55), t)
				else:
					c = Color(0.12, 0.1, 0.08)
			img.set_pixel(ix, iy, c)
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		_dot(img, (n as Node3D).global_position, Color.RED, PPM, x0, z0)
	for n in get_tree().get_nodes_in_group(&"stations"):
		_dot(img, (n as Node3D).global_position, Color.YELLOW, PPM, x0, z0, 3)
	for n in get_tree().get_nodes_in_group(&"readables"):
		_dot(img, (n as Node3D).global_position, Color.ORANGE, PPM, x0, z0, 2)
	_dot(img, g.region.get_spawn_transform().origin, Color.WHITE, PPM, x0, z0, 3)
	for xi in range(-40, 45, 10):
		for iy in h:
			if iy % 4 == 0:
				img.set_pixel(int((xi - x0) * PPM), iy, Color(1, 1, 1, 1))
	for zi in range(-30, 40, 10):
		for ix in w:
			if ix % 4 == 0:
				img.set_pixel(ix, int((zi - z0) * PPM), Color(1, 1, 1, 1))
	img.save_png(out)
	print("map written ", out)
	get_tree().quit()


func _dot(img: Image, p: Vector3, c: Color, ppm: int, x0: float, z0: float, r := 2) -> void:
	var cx := int((p.x - x0) * ppm)
	var cy := int((p.z - z0) * ppm)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if cx + dx >= 0 and cy + dy >= 0 and cx + dx < img.get_width() and cy + dy < img.get_height():
				img.set_pixel(cx + dx, cy + dy, c)
