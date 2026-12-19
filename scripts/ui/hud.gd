class_name HUD
extends CanvasLayer
## Gameplay HUD: vitals, clock, hotbar, contextual prompt, gather progress,
## resource notifications and the reading dialog. Presentation only - it observes
## the Player / Inventory / WorldTime through signals.

signal dialog_closed
signal respawn_pressed

var player: Player
var world_time: WorldTime
var root: Control
var _health_bar: ProgressBar
var _stamina_bar: ProgressBar
var _wind_meter: ProgressBar
var _wind_label: Label
var _clock: Label
var _region: Label
var _hotbar_box: HBoxContainer
var _hotbar_slots: Array[ItemSlot] = []
var _hotbar_name: Label
var _prompt: PanelContainer
var _prompt_label: Label
var _progress: ProgressBar
var _notes: VBoxContainer
var _dialog: PanelContainer
var _dialog_title: Label
var _dialog_body: Label
var _top_right: HBoxContainer
var _hint: HBoxContainer
var _dialog_open := false
var _level_label: Label
var _xp_bar: ProgressBar
var _vignette: ColorRect
var _title_box: VBoxContainer
var _title_label: Label
var _subtitle_label: Label
var _banner: Label
var _death: Control
var _death_sub: Label
var _stamina_flash := 0.0
var _title_tw: Tween
# ---- Phase 3
var weather: Node
var _hunger_row: Control
var _hunger_bar: ProgressBar
var _fatigue_bar: ProgressBar
var _status_label: Label
var _buff_box: HBoxContainer
var _fish_box: PanelContainer
var _fish_msg: Label
var _fish_tension: ProgressBar
var _fish_progress: ProgressBar
var _fade: ColorRect


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_vitals()
	_build_hotbar()
	_build_prompt()
	_build_notifications()
	_build_dialog()
	_build_top_right()
	_build_phase2()
	_build_phase3()
	get_viewport().size_changed.connect(_layout)
	_layout()


func bind(p: Player, t: WorldTime, region_name: String) -> void:
	player = p
	world_time = t
	_region.text = region_name
	p.stats.health_changed.connect(func(v: float, m: float) -> void: _set_bar(_health_bar, v, m))
	p.stats.stamina_changed.connect(func(v: float, m: float) -> void: _set_bar(_stamina_bar, v, m))
	p.notification_requested.connect(notify)
	p.focus_changed.connect(_on_focus)
	p.gather_progress.connect(_on_progress)
	p.inventory.changed.connect(_refresh_hotbar)
	p.inventory.hotbar_changed.connect(_refresh_hotbar)
	p.inventory.slot_changed.connect(_on_slot_changed)
	for s in _hotbar_slots:
		s.inventory = p.inventory
	_set_bar(_health_bar, p.stats.health, p.stats.max_health)
	_set_bar(_stamina_bar, p.stats.stamina, p.stats.max_stamina)
	_refresh_hotbar()
	p.progression.xp_changed.connect(_on_xp)
	p.progression.leveled_up.connect(_on_level_up)
	p.hit_taken.connect(_on_hit_taken)
	_on_xp(p.progression.xp, p.progression.xp_needed(), p.progression.level)
	p.survival.changed.connect(_on_survival)
	p.buffs.buffs_changed.connect(_refresh_buffs)
	_on_survival(p.survival.hunger, p.survival.fatigue)


# ------------------------------------------------------------------ build
func _bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(170, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.04, 0.75)
	bg.set_corner_radius_all(4)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.3, 0.24, 0.2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(4)
	fg.border_color = color.lightened(.38)
	fg.border_width_top = 2
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


func _meter_text(bar: ProgressBar) -> void:
	var value := UIKit.label("",10,Color("fff4dc"),true)
	value.name = "Amount"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(value)
	value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value.offset_right = -5
	value.offset_top = -2
	value.offset_bottom = 2


func _draw_vitals(box: VBoxContainer) -> void:
	# Stepped corners at native UI resolution, with a brass keyline.
	var w := ceilf(box.size.x)
	var h := ceilf(_clock.position.y + _clock.size.y)
	for layer in 3:
		var pad := 10 - layer * 2
		var color: Color = [Color("1a1326"),Color("d49b51"),Color("1b1920f6")][layer]
		box.draw_rect(Rect2(-pad,-pad+4,w+pad*2,h+pad*2-8),color)
		box.draw_rect(Rect2(-pad+4,-pad,w+pad*2-8,4),color)
		box.draw_rect(Rect2(-pad+4,h+pad-4,w+pad*2-8,4),color)
	for x in [-5.,w+1.]:
		for y in [-5.,h+1.]:
			var center := Vector2(x+2,y+2)
			for angle in 4:
				var axis := Vector2.RIGHT.rotated(angle*PI*.5)
				box.draw_line(center+axis*3,center+axis*8,Color("573527"),4)
				box.draw_line(center+axis*3,center+axis*7,Color("fac96f"),2)
			box.draw_rect(Rect2(x,y,4,4),Color("fff0af"))


func _build_vitals() -> void:
	var box := VBoxContainer.new()
	box.name = "Vitals"
	box.position = Vector2(20, 16)
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	_region = UIKit.label("", 15, UIKit.GOLD, true)
	box.add_child(_region)
	for pair in [["HP", UIKit.HEALTH], ["ST", UIKit.STAMINA]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := UIKit.label(pair[0], 12, UIKit.TEXT_DIM, true)
		l.custom_minimum_size.x = 22
		row.add_child(l)
		var bar := _bar(pair[1])
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_meter_text(bar)
		row.add_child(bar)
		box.add_child(row)
		if pair[0] == "HP":
			_health_bar = bar
		else:
			_stamina_bar = bar
	var xrow := HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 8)
	_level_label = UIKit.label("Lv 1", 12, UIKit.GOLD, true)
	_level_label.custom_minimum_size.x = 22
	xrow.add_child(_level_label)
	_xp_bar = _bar(Color(0.55, 0.72, 0.95))
	_xp_bar.custom_minimum_size = Vector2(170, 12)
	_meter_text(_xp_bar)
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xrow.add_child(_xp_bar)
	box.add_child(xrow)
	_clock = UIKit.label("", 13, UIKit.TEXT_DIM, true)
	box.add_child(_clock)
	box.draw.connect(_draw_vitals.bind(box))
	_clock.item_rect_changed.connect(box.queue_redraw)
	_wind_label = UIKit.label("",14,Color("8affdf"),true)
	_wind_meter = _bar(Color("56dfb5"))
	_wind_meter.custom_minimum_size = Vector2(160,7)
	_wind_meter.max_value = 3.35
	box.add_child(_wind_label)
	box.add_child(_wind_meter)
	_wind_label.hide()
	_wind_meter.hide()


func _build_hotbar() -> void:
	var holder := VBoxContainer.new()
	holder.name = "HotbarHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(holder)
	_hotbar_name = UIKit.label("", 14, UIKit.TEXT, true)
	_hotbar_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(_hotbar_name)
	var panel := PanelContainer.new()
	var st := UIKit.panel_style(false, 8, 2)
	st.border_color = Color("dbad60")
	st.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", st)
	holder.add_child(panel)
	_hotbar_box = HBoxContainer.new()
	_hotbar_box.add_theme_constant_override("separation", 6)
	panel.add_child(_hotbar_box)
	for i in 6:
		var s := ItemSlot.new(null, -1)
		s.hotbar_index = i
		s.key_hint = str(i + 1)
		s.clicked.connect(_on_hotbar_clicked)
		s.double_clicked.connect(func(_s: ItemSlot) -> void:
			if player:
				player.use_selected_item())
		s.dropped.connect(func(from_index: int, to_hotbar: int) -> void:
			if player:
				player.inventory.assign_hotbar(to_hotbar, from_index))
		_hotbar_box.add_child(s)
		_hotbar_slots.append(s)


func _build_prompt() -> void:
	_prompt = PanelContainer.new()
	var st := UIKit.panel_style(false, 14, 1)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 5
	st.content_margin_bottom = 5
	_prompt.add_theme_stylebox_override("panel", st)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label = UIKit.label("", 16)
	_prompt.add_child(_prompt_label)
	_prompt.visible = false
	root.add_child(_prompt)
	_progress = _bar(UIKit.GOLD)
	_progress.custom_minimum_size = Vector2(150, 8)
	_progress.visible = false
	root.add_child(_progress)


func _build_notifications() -> void:
	_notes = VBoxContainer.new()
	_notes.name = "Notifications"
	_notes.add_theme_constant_override("separation", 4)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_notes)


func _build_dialog() -> void:
	_dialog = UIKit.panel(true)
	_dialog.custom_minimum_size = Vector2(560, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_dialog.add_child(v)
	_dialog_title = UIKit.label("", 19, UIKit.GOLD)
	v.add_child(_dialog_title)
	_dialog_body = UIKit.label("", 16)
	_dialog_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_body.custom_minimum_size = Vector2(530, 0)
	v.add_child(_dialog_body)
	var close := UIKit.button("Close", 120)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_dialog)
	v.add_child(close)
	_dialog.visible = false
	root.add_child(_dialog)


func _build_top_right() -> void:
	_top_right = HBoxContainer.new()
	_top_right.add_theme_constant_override("separation", 8)
	root.add_child(_top_right)
	_hint = HBoxContainer.new()
	_hint.add_theme_constant_override("separation", 6)
	for pair in [["Space","Dodge"],["Shift","Sprint"],["Tab","Bag"],["M","Map"],["Esc","Menu"]]:
		var key := UIKit.label(pair[0],12,UIKit.TEXT,true)
		var style := UIKit.panel_style(false,4,1)
		style.set_content_margin_all(4)
		style.shadow_size = 1
		key.add_theme_stylebox_override("normal",style)
		_hint.add_child(key)
		_hint.add_child(UIKit.label(pair[1]+" ",12,Color("fff2d4"),true))
	_top_right.add_child(_hint)


func _build_phase2() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	vec2 d = UV - 0.5;
	float v = smoothstep(0.25, 0.75, length(d * vec2(1.3, 1.0)));
	COLOR = vec4(0.55, 0.05, 0.04, v * strength);
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_vignette.material = m
	_vignette.visible = false
	root.add_child(_vignette)
	root.move_child(_vignette, 0)
	_title_box = VBoxContainer.new()
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_label = UIKit.label("", 40, UIKit.GOLD, true)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_constant_override("outline_size", 8)
	_subtitle_label = UIKit.label("", 17, UIKit.TEXT, true)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rule := ColorRect.new()
	rule.color = Color(UIKit.GOLD, 0.7)
	rule.custom_minimum_size = Vector2(260, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_box.add_child(_title_label)
	_title_box.add_child(rule)
	_title_box.add_child(_subtitle_label)
	_title_box.modulate.a = 0.0
	root.add_child(_title_box)
	_banner = UIKit.label("", 26, Color(0.75, 0.9, 1.0), true)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	# death screen
	_death = Control.new()
	_death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.02, 0.02, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death.add_child(dim)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 14)
	var t := UIKit.label("You were defeated", 38, UIKit.BAD, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	_death_sub = UIKit.label("", 16, UIKit.TEXT, true)
	_death_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_death_sub)
	var b := UIKit.button("Rise again", 220)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		Sound.play(&"ui_click")
		respawn_pressed.emit())
	col.add_child(b)
	_death.add_child(col)
	root.add_child(_death)


func _build_phase3() -> void:
	var vit := root.get_node("Vitals") as VBoxContainer
	_hunger_row = HBoxContainer.new()
	(_hunger_row as HBoxContainer).add_theme_constant_override("separation", 6)
	var hl := UIKit.label("FD", 11, UIKit.TEXT_DIM, true)
	hl.custom_minimum_size.x = 22
	_hunger_row.add_child(hl)
	_hunger_bar = _bar(Color(0.88, 0.62, 0.3))
	_hunger_bar.custom_minimum_size = Vector2(80, 6)
	_hunger_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hunger_row.add_child(_hunger_bar)
	_fatigue_bar = _bar(Color(0.55, 0.6, 0.9))
	_fatigue_bar.custom_minimum_size = Vector2(80, 6)
	_fatigue_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hunger_row.add_child(_fatigue_bar)
	vit.add_child(_hunger_row)
	vit.move_child(_hunger_row, 4)
	_status_label = UIKit.label("", 12, UIKit.BAD, true)
	vit.add_child(_status_label)
	_buff_box = HBoxContainer.new()
	_buff_box.add_theme_constant_override("separation", 6)
	vit.add_child(_buff_box)
	_fish_box = UIKit.panel()
	_fish_box.name = "FishMeter"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	_fish_box.add_child(v)
	_fish_msg = UIKit.label("", 15, UIKit.TEXT, true)
	_fish_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_fish_msg)
	var r1 := HBoxContainer.new()
	r1.add_child(UIKit.label("Tension", 12, UIKit.TEXT_DIM))
	_fish_tension = _bar(UIKit.BAD)
	_fish_tension.custom_minimum_size = Vector2(220, 10)
	_fish_tension.max_value = 1.0
	r1.add_child(_fish_tension)
	v.add_child(r1)
	var r2 := HBoxContainer.new()
	r2.add_child(UIKit.label("Catch  ", 12, UIKit.TEXT_DIM))
	_fish_progress = _bar(UIKit.GOOD)
	_fish_progress.custom_minimum_size = Vector2(220, 10)
	_fish_progress.max_value = 1.0
	r2.add_child(_fish_progress)
	v.add_child(r2)
	_fish_box.visible = false
	root.add_child(_fish_box)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.04, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


func _on_survival(hunger: float, fatigue: float) -> void:
	_hunger_row.visible = player != null and player.survival.enabled()
	_hunger_bar.max_value = 100.0
	_hunger_bar.value = hunger
	_fatigue_bar.max_value = 100.0
	_fatigue_bar.value = 100.0 - fatigue
	_status_label.text = player.survival.status_text() if player else ""
	_status_label.visible = _status_label.text != ""


func _refresh_buffs() -> void:
	for c in _buff_box.get_children():
		c.queue_free()
	if player == null:
		return
	for e in player.buffs.active:
		var d: BuffDefinition = e.def
		var l := UIKit.label("%s %ds" % [d.display_name, int(e.left)], 11, d.color, true)
		l.set_meta(&"buff", e)
		_buff_box.add_child(l)


## Full-screen fade (sleep, mine transitions). Returns the tween to await.
func fade(to_black: bool, seconds := 0.45) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0 if to_black else 0.0, seconds)
	return tw


func _update_phase3() -> void:
	if player == null:
		return
	var wind := player.windstep
	_wind_meter.visible = wind.remaining > 0.
	_wind_label.visible = _wind_meter.visible
	if _wind_meter.visible:
		_wind_meter.value = wind.remaining
		_wind_label.text = "Windstep  ×%d" % wind.chain if wind.chain else "Windstep"
	for c in _buff_box.get_children():
		var e: Dictionary = c.get_meta(&"buff", {})
		if not e.is_empty():
			(c as Label).text = "%s %ds" % [(e.def as BuffDefinition).display_name, maxi(int(e.left), 0)]
	var fs := player.machine.current as FishingState
	_fish_box.visible = fs != null and fs.message != ""
	if fs:
		_fish_msg.text = fs.message
		var reeling := fs.phase == FishingState.Phase.REELING
		_fish_tension.get_parent().visible = reeling
		_fish_progress.get_parent().visible = reeling
		_fish_tension.value = fs.tension
		_fish_progress.value = fs.progress
		var vs := root.get_viewport_rect().size
		_fish_box.size = _fish_box.get_combined_minimum_size()
		_fish_box.position = Vector2(vs.x * 0.5 - _fish_box.size.x * 0.5, vs.y * 0.18)


func _on_xp(xp: int, needed: int, level: int) -> void:
	_level_label.text = "Lv %d" % level
	_xp_bar.max_value = maxi(needed, 1)
	_xp_bar.value = xp if needed > 0 else needed
	_xp_bar.get_node("Amount").text = "%d / %d" % [xp,needed] if needed>0 else "MAX"


func _on_level_up(level: int) -> void:
	Sound.play(&"level_up")
	if player:
		if Settings.particle_quality > 0:
			Effects.burst(player,player.global_position+Vector3.UP*.2,UIKit.GOLD,20)
	show_banner("Level up!  Lv %d" % level)


func show_banner(text: String) -> void:
	_banner.text = text
	_layout()
	var tw := _banner.create_tween()
	_banner.modulate.a = 0.0
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.6)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.6)


## Cinematic location title (discoveries).
func show_title(title: String, subtitle: String) -> void:
	_title_label.text = title
	_subtitle_label.text = subtitle
	_layout()
	if _title_tw and _title_tw.is_valid():
		_title_tw.kill()
	_title_tw = _title_box.create_tween()
	_title_box.modulate.a = 0.0
	_title_box.scale = Vector2(0.96, 0.96)
	_title_tw.set_parallel(true)
	_title_tw.tween_property(_title_box, "modulate:a", 1.0, 0.8)
	_title_tw.tween_property(_title_box, "scale", Vector2.ONE, 1.2).set_ease(Tween.EASE_OUT)
	_title_tw.chain().tween_interval(2.4)
	_title_tw.chain().tween_property(_title_box, "modulate:a", 0.0, 1.0)


func _on_hit_taken(_amount: float) -> void:
	_vignette.visible = true
	var m := _vignette.material as ShaderMaterial
	var low := player != null and player.stats.health < player.stats.max_health * 0.3
	var tw := _vignette.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("strength", v), 0.85, 0.35 if low else 0.0, 0.5)
	if not low:
		tw.tween_callback(func() -> void: _vignette.visible = false)


func show_death(penalty_text: String) -> void:
	_death_sub.text = penalty_text
	_death.visible = true
	_death.modulate.a = 0.0
	_death.create_tween().tween_property(_death, "modulate:a", 1.0, 0.8)


func hide_death() -> void:
	_death.visible = false
	_vignette.visible = false


func is_death_open() -> bool:
	return _death.visible


func _layout() -> void:
	var vs := root.get_viewport_rect().size
	var safe := _safe_rect(vs)
	var vit := root.get_node("Vitals") as Control
	vit.position = safe.position + Vector2(24, 22)
	var hb := root.get_node("HotbarHolder") as Control
	hb.size = hb.get_combined_minimum_size()
	hb.position = Vector2(vs.x * 0.5 - hb.size.x * 0.5, safe.end.y - hb.size.y - 12)
	_notes.position = safe.position + Vector2(18, maxf(204., vs.y * 0.34))
	_top_right.size = _top_right.get_combined_minimum_size()
	_top_right.position = Vector2(safe.end.x - _top_right.size.x - 18, safe.position.y + 14)
	_hint.visible = not Settings.uses_touch_controls() and safe.size.x > 755
	_position_prompt()
	if _title_box:
		_title_box.size = _title_box.get_combined_minimum_size()
		_title_box.pivot_offset = _title_box.size * 0.5
		_title_box.position = Vector2(vs.x * 0.5 - _title_box.size.x * 0.5, vs.y * 0.135)
		_banner.size = _banner.get_combined_minimum_size()
		_banner.position = Vector2(vs.x * 0.5 - _banner.size.x * 0.5, vs.y * 0.285)
	_dialog.size = _dialog.get_combined_minimum_size()
	_dialog.position = Vector2(vs.x * 0.5 - _dialog.size.x * 0.5, vs.y - _dialog.size.y - 150)


func _safe_rect(vs: Vector2) -> Rect2:
	var safe := Rect2(Vector2.ZERO, vs)
	if Settings.is_mobile():
		var sa := DisplayServer.get_display_safe_area()
		var ws := DisplayServer.window_get_size()
		if sa.size.x > 0 and ws.x > 0:
			var k := vs / Vector2(ws)
			safe = Rect2(Vector2(sa.position) * k, Vector2(sa.size) * k)
	return safe


func _position_prompt() -> void:
	var vs := root.get_viewport_rect().size
	var hb := root.get_node("HotbarHolder") as Control
	_prompt.size = _prompt.get_combined_minimum_size()
	_prompt.position = Vector2(vs.x * 0.5 - _prompt.size.x * 0.5, hb.position.y - _prompt.size.y - 10)
	_progress.position = Vector2(vs.x * 0.5 - 75, _prompt.position.y - 16)


# ------------------------------------------------------------------ updates
func _process(_d: float) -> void:
	if world_time:
		var w := ""
		if weather and weather.has_method(&"display_name") and not bool(weather.get(&"underground")):
			w = "  ·  %s" % weather.call(&"display_name")
		_clock.text = "%s  ·  %s%s" % [Seasons.label(world_time.day), world_time.time_text(), w]
	_update_phase3()


func _set_bar(b: ProgressBar, v: float, m: float) -> void:
	b.max_value = m
	b.value = v
	b.get_node("Amount").text = "%d / %d" % [ceili(v),ceili(m)]


func _refresh_hotbar() -> void:
	if player == null:
		return
	for i in _hotbar_slots.size():
		var s := _hotbar_slots[i]
		s.selected = i == player.inventory.selected_hotbar
		s.refresh()
	var st := player.inventory.selected_stack()
	_hotbar_name.text = st.item.display_name if st else ""


func _on_slot_changed(i: int) -> void:
	for s in _hotbar_slots:
		if player and player.inventory.hotbar[s.hotbar_index] == i:
			s.pulse()


func _on_hotbar_clicked(s: ItemSlot) -> void:
	if player == null:
		return
	if player.inventory.selected_hotbar == s.hotbar_index and Settings.uses_touch_controls():
		player.use_selected_item()
	player.inventory.select_hotbar(s.hotbar_index)
	Sound.play(&"ui_click")


func _on_focus(t: Interactable) -> void:
	if t == null or player == null:
		_prompt.visible = false
		return
	var key := "" if Settings.uses_touch_controls() else "[E]  "
	_prompt_label.text = key + t.get_prompt(player)
	var ok := t.can_interact(player)
	_prompt_label.add_theme_color_override("font_color", UIKit.TEXT if ok else UIKit.TEXT_DIM)
	_prompt.visible = true
	_position_prompt()


func _on_progress(v: float, vis: bool) -> void:
	_progress.visible = vis
	_progress.value = v * 100.0
	if vis:
		_prompt.visible = false


## Compact toast ("+2 Wood"). Repeated identical text bumps the existing toast.
func notify(text: String, icon: Texture2D = null, warning := false) -> void:
	var row := PanelContainer.new()
	var st := UIKit.panel_style(false, 6, 1)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	st.content_margin_left = 8
	st.content_margin_right = 12
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	st.shadow_size = 0
	if warning:
		st.border_color = UIKit.BAD
	row.add_theme_stylebox_override("panel", st)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)
	if icon:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.custom_minimum_size = Vector2(26, 26)
		h.add_child(tr)
	var message := UIKit.label(text, 14, UIKit.BAD if warning else UIKit.TEXT)
	if message.get_combined_minimum_size().x > 260:
		message.custom_minimum_size.x = 260
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(message)
	_notes.add_child(row)
	while _notes.get_child_count() > 3:
		_notes.get_child(0).free()
	row.modulate.a = 0.0
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.4)
	tw.tween_property(row, "modulate:a", 0.0, 0.5)
	tw.tween_callback(row.queue_free)


func show_dialog(title: String, body: String) -> void:
	_dialog_title.text = title
	_dialog_body.text = body
	_dialog.reset_size()
	_layout()
	UIKit.show_animated(_dialog)
	_dialog_open = true
	Sound.play(&"ui_open")


func close_dialog() -> void:
	if _dialog_open:
		_dialog_open = false
		UIKit.hide_animated(_dialog)
		Sound.play(&"ui_close")
		dialog_closed.emit()


## Used by TouchControls so a finger on the hotbar doesn't spawn the joystick.
func blocks_touch(pos: Vector2) -> bool:
	if not root.visible:
		return false
	if _hotbar_box.get_global_rect().grow(6).has_point(pos):
		return true
	return _dialog_open and _dialog.get_global_rect().has_point(pos)


func is_dialog_open() -> bool:
	return _dialog_open


func set_gameplay_visible(on: bool) -> void:
	root.visible = on
