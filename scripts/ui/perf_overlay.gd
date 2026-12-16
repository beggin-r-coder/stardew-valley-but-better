class_name PerfOverlay
extends CanvasLayer
## Lightweight performance readout (F4 or Settings > Graphics).
## Reads Godot's monitors; refreshes 4x per second to stay cheap itself.

var _label: Label
var _accum := 0.0
var _frames := 0
var _worst := 0.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	p.add_theme_stylebox_override("panel", sb)
	p.position = Vector2(8, 120)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.8))
	p.add_child(_label)
	Settings.changed.connect(func() -> void: visible = Settings.show_perf_overlay)
	visible = Settings.show_perf_overlay


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("perf_toggle"):
		Settings.set_value("show_perf_overlay", not Settings.show_perf_overlay)


func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _accum < 0.25:
		return
	var fps := _frames / _accum
	var avg_ms := _accum / _frames * 1000.0
	_label.text = "FPS %d  |  %.1f ms avg  %.1f ms worst\n" % [roundi(fps), avg_ms, _worst * 1000.0] \
		+ "Draw calls %d   Objects %d   Prims %dk\n" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)] \
		+ "Nodes %d   Mem %.0f MB   VRAM %.0f MB\n" % [
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0] \
		+ "Preset %s  scale %.2f  %s" % [Settings.QUALITY_NAMES[Settings.quality], Settings.render_scale,
			RenderingServer.get_current_rendering_method()]
	if get_parent() is Game and get_parent().frontier:
		var f: Frontier = get_parent().frontier
		_label.text += "\nSeed %d  cell %s  live %d  jobs %d  peak %.1f ms" % [
			f.geo.world_seed,f.key(f.last),f.live.size(),f.jobs.size(),f.peak_us/1000.0]
	_accum = 0.0
	_frames = 0
	_worst = 0.0
