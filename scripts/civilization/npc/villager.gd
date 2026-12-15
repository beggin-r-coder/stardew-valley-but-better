class_name Villager
extends Node3D
## The visible body of one NPC: sprite (shared body atlas + own palette), blob
## shadow, a small kinematic collider the player bumps into, the talk interactable
## and a speech bubble. Has no logic of its own - NPCManager moves it, picks its
## animation and decides when it is visible. Exactly one Villager exists per NPC id
## (NPCManager registry), whichever area the NPC is in.

const SPRITE_SHADER := preload("res://assets/shaders/pixel_sprite.gdshader")
const MANIFEST_DIR := "res://assets/characters/npcs/"

var def: NPCDefinition
var sprite: Sprite3D
var anim: AnimationController
var body: AnimatableBody3D
var talk: VillagerTalk
var bubble: Label3D
var marker: Label3D
var visual: Node3D
var _mat: ShaderMaterial
var _bubble_t := 0.0
var _shape: CollisionShape3D


func setup(p_def: NPCDefinition) -> void:
	def = p_def
	name = "NPC_%s" % def.id


func _ready() -> void:
	add_to_group(&"villagers")
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	sprite = Sprite3D.new()
	_mat = ShaderMaterial.new()
	_mat.shader = SPRITE_SHADER
	_mat.set_shader_parameter(&"alpha_cut", 0.5)
	_mat.set_shader_parameter(&"light_wrap", 0.65)
	_mat.set_shader_parameter(&"ambient_boost", 0.22)
	_mat.set_shader_parameter(&"use_npc_palette", true)
	var pal := PackedColorArray()
	for r in def.palette:
		for c in r:
			pal.append(Color(str(c)))
	while pal.size() < 25:
		pal.append(Color.MAGENTA)
	_mat.set_shader_parameter(&"npc_palette", pal)
	_mat.set_shader_parameter(&"use_weapon_palette", true)
	_mat.set_shader_parameter(&"weapon_palette", WeaponPalettes.make(WeaponPalettes.iron_head(), "1c1c22",
		WeaponPalettes.wood_haft(), "1e120c"))
	sprite.material_override = _mat
	sprite.scale = Vector3.ONE * def.sprite_scale
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(sprite)
	var shadow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.5)
	q.orientation = PlaneMesh.FACE_Y
	shadow.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = Enemy.SHADOW_SHADER
	sm.render_priority = -1
	shadow.material_override = sm
	shadow.position.y = 0.03
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	anim = AnimationController.new()
	anim.name = "Anim"
	anim.sprite = sprite
	anim.manifest_path = MANIFEST_DIR + "%s_animations.json" % def.body
	add_child(anim)
	body = AnimatableBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = false
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.4
	_shape.shape = cap
	_shape.position.y = 0.7
	body.add_child(_shape)
	add_child(body)
	talk = VillagerTalk.new()
	talk.villager = self
	talk.name = "Talk"
	add_child(talk)
	bubble = Label3D.new()
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.fixed_size = false
	bubble.pixel_size = 0.0055
	bubble.font_size = 30
	bubble.outline_size = 8
	bubble.modulate = Color(1, 0.97, 0.88)
	bubble.outline_modulate = Color(0.16, 0.1, 0.06, 0.9)
	bubble.width = 360
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.position.y = 2.15
	bubble.visible = false
	add_child(bubble)
	marker = Label3D.new()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.pixel_size = 0.009
	marker.font_size = 44
	marker.outline_size = 12
	marker.modulate = Color(1.0, 0.82, 0.3)
	marker.outline_modulate = Color(0.2, 0.12, 0.04, 1.0)
	marker.position.y = 2.0
	marker.visible = false
	add_child(marker)


func set_anim(a: StringName, speed := 1.0) -> void:
	if anim and anim.library and anim.library.has_animation(a):
		anim.play(a, false, speed)


func face(dir: Vector3) -> void:
	if anim and dir.length_squared() > 0.0001:
		anim.set_facing_screen(Vector2(dir.x, dir.z))


func face_now(dir: Vector3) -> void:
	if anim and dir.length_squared() > 0.0001:
		anim.face_screen(Vector2(dir.x, dir.z))


## Speech bubble: a bark line or an icon ("...", "!", "?", "♪").
func say(text: String, seconds := 3.0) -> void:
	bubble.text = text
	bubble.visible = true
	if marker:
		marker.visible = false
	_bubble_t = seconds


## Solid only while visible and not "ghosting" past a blocking player.
## Optional quest marker: "!" work offered, "?" a quest ready to hand in, "" none.
func set_marker(text: String) -> void:
	if marker:
		marker.text = text
		marker.visible = text != "" and not bubble.visible


func set_solid(on: bool) -> void:
	if _shape:
		_shape.disabled = not on


func set_shown(on: bool) -> void:
	visible = on
	talk.monitorable = on
	set_solid(on)
	if not on:
		bubble.visible = false


func tick_visual(delta: float) -> void:
	if _bubble_t > 0.0:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			bubble.visible = false
			if marker:
				marker.visible = marker.text != ""
