extends Node
## Debug: lists flat, obstacle-free sites (pond / mine entrance candidates).
## godot --headless --path . res://tools/debug/site_probe.tscn

func _ready() -> void:
	var game: Node = load("res://scenes/core/game.tscn").instantiate()
	add_child(game)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sf: SurfaceFeatures = game.systems.surface
	var out: Array = []
	for x in range(-36, 42, 3):
		for z in range(-34, 36, 3):
			var h := sf._flat_site(Vector2(x, z), 2.6, WorldSystems.PROTECTED)
			if h != INF:
				out.append("(%d, %d) h=%.2f" % [x, z, h])
	print("flat sites r2.6: ", out.size())
	var reasons := {}
	for x in range(-36, 42, 3):
		for z in range(-34, 36, 3):
			var c := Vector2(x, z)
			var why := "ok"
			var hs: Array = []
			for k in 9:
				var off := Vector2.ZERO if k == 0 else Vector2.from_angle(k * TAU / 8.0) * 3.2
				var g: Dictionary = sf._terrain_only(c.x + off.x, c.y + off.y)
				if g.is_empty():
					why = "not terrain"
					break
				hs.append((g.position as Vector3).y)
			if why == "ok":
				if hs.max() - hs.min() > 0.5:
					why = "slope"
			if why == "ok":
				var sq := PhysicsShapeQueryParameters3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 2.4
				cyl.height = 2.0
				sq.shape = cyl
				sq.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, hs.max() + 1.1, c.y))
				sq.collision_mask = 1
				var names := []
				for h in get_viewport().get_world_3d().direct_space_state.intersect_shape(sq, 6):
					if (h.collider as Node).name != "Terrain":
						names.append((h.collider as Node).name)
				print("ok site ", c, " h=", hs.max(), " blockers=", names)
			reasons[why] = reasons.get(why, 0) + 1
	print(reasons)
	for c in [Vector2(-8, 22), Vector2(-24, 4), Vector2(5, 10)]:
		var hits := []
		for k in 9:
			var off := Vector2.ZERO if k == 0 else Vector2.from_angle(k * TAU / 8.0) * 3.2
			var g: Dictionary = sf._ground(c.x + off.x, c.y + off.y)
			hits.append("%s@%.2f" % [(g.collider as Node).name if not g.is_empty() else "none", (g.position as Vector3).y if not g.is_empty() else 0.0])
		print(c, " ", hits)
	for o in out:
		print(o)
	get_tree().quit()
