class_name Player
extends CharacterBody3D
## Player root. The physics body (this node) is fully separate from the visual
## representation (VisualRoot): gameplay never reads sprite state.
## Desktop, controller and touch input all arrive through the InputMap, so there is
## exactly one movement code path for every platform.

signal gather_progress(value: float, visible: bool)
signal notification_requested(text: String, icon: Texture2D, warning: bool)
signal focus_changed(target: Interactable)
signal place_requested(item: ItemDefinition, at: Vector3)

@export var inventory_capacity := 24
@export var hotbar_size := 6

@onready var visual_root: Node3D = $VisualRoot
@onready var body_sprite: Sprite3D = $VisualRoot/Body
@onready var anim: AnimationController = $AnimationController
@onready var movement: MovementController = $MovementController
@onready var stats: PlayerStats = $Stats
@onready var detector: InteractionDetector = $InteractionDetector
@onready var machine: PlayerStateMachine = $StateMachine
@onready var camera_target: Marker3D = $CameraTarget

var inventory: Inventory
var camera: Camera3D
var input_enabled := true


func _init() -> void:
	inventory = Inventory.new(inventory_capacity, hotbar_size)


func _ready() -> void:
	if inventory.capacity != inventory_capacity:
		inventory = Inventory.new(inventory_capacity, hotbar_size)
	movement.setup(self)
	machine.register(&"idle", IdleState.new(), self)
	machine.register(&"walk", WalkState.new(), self)
	machine.register(&"run", RunState.new(), self)
	machine.register(&"gather", GatherState.new(), self)
	machine.register(&"interact", InteractState.new(), self)
	machine.register(&"disabled", DisabledState.new(), self)
	machine.change(&"idle")
	detector.focus_changed.connect(func(t: Interactable) -> void: focus_changed.emit(t))
	var grass := GrassTrail.new()
	grass.name = "GrassTrail"
	add_child(grass)
	var ground := GroundFX.new()
	ground.name = "GroundFX"
	add_child(ground)


func _physics_process(delta: float) -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera:
		var yaw := camera.global_basis.get_euler().y
		movement.camera_basis = Basis(Vector3.UP, yaw)
		visual_root.rotation.y = yaw  # card faces the fixed camera direction
	machine.physics_update(delta)
	detector.facing = facing_vector()



func _process(_delta: float) -> void:
	# grass push / occlusion follow the rendered (interpolated) body, every frame
	RenderingServer.global_shader_parameter_set(&"player_position", get_global_transform_interpolated().origin)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event.is_action_pressed("interact"):
		if machine.current:
			machine.current.on_interact_pressed()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("use_item"):
		use_selected_item()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hotbar_next"):
		inventory.select_hotbar(inventory.selected_hotbar + 1)
	elif event.is_action_pressed("hotbar_prev"):
		inventory.select_hotbar(inventory.selected_hotbar - 1)
	else:
		for i in inventory.hotbar_size:
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				inventory.select_hotbar(i)
				get_viewport().set_input_as_handled()


func read_move_input() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Programmatic interaction entry point (touch button, tests, input).
func request_interact() -> void:
	if input_enabled and machine.current:
		machine.current.on_interact_pressed()


func try_begin_interaction() -> bool:
	var target := detector.focus
	if target == null:
		detector.refresh()
		target = detector.focus
	if target == null:
		return false
	if not target.can_interact(self):
		var reason := target.get_block_reason(self)
		if reason != "":
			notify_text(reason, true)
			Sound.play(&"ui_error")
		return true
	if not target.begin(self):
		return true
	if target.kind == Interactable.Kind.TIMED:
		machine.change(&"gather", {"target": target, "duration": target.get_duration(self)})
	else:
		machine.change(&"interact", {"target": target})
	return true


func face_point(p: Vector3) -> void:
	var to := p - global_position
	to.y = 0.0
	anim.face_screen(movement.to_screen(to))


func facing_vector() -> Vector3:
	var a := deg_to_rad(anim.direction * 45.0)
	var s := Vector2(cos(a), sin(a))
	var right := movement.camera_basis.x
	var fwd := -movement.camera_basis.z
	return (right * s.x - fwd * s.y).normalized()


func set_controls_enabled(on: bool) -> void:
	input_enabled = on
	if not on:
		if machine.current_name == &"gather" or machine.current_name == &"interact":
			return
		machine.change(&"disabled")
	elif machine.current_name == &"disabled":
		machine.change(&"idle")


func is_busy() -> bool:
	return machine.current_name in [&"gather", &"interact"]


func use_selected_item() -> void:
	var stack := inventory.selected_stack()
	if stack == null or is_busy():
		return
	var item := stack.item
	if item.is_consumable():
		if item.restores_health > 0.0 and stats.health >= stats.max_health and item.restores_stamina <= 0.0:
			notify_text("Already at full health", true)
			return
		stats.heal(item.restores_health)
		stats.restore_stamina(item.restores_stamina)
		inventory.remove_from_slot(inventory.hotbar[inventory.selected_hotbar], 1)
		notify_text("Used %s" % item.display_name)
		Sound.play(&"pickup", 0.8)
	elif item.is_placeable():
		place_requested.emit(item, global_position + facing_vector() * 1.3)
	elif item.tool_type != &"":
		notify_text("%s is used automatically when gathering" % item.display_name)


func notify_text(text: String, warning := false, icon: Texture2D = null) -> void:
	notification_requested.emit(text, icon, warning)


# ---------------------------------------------------------------- persistence
func to_dict() -> Dictionary:
	var p := global_position
	return {"position": [p.x, p.y, p.z], "facing": anim.direction, "stats": stats.to_dict()}


func load_dict(d: Dictionary) -> void:
	var p: Array = d.get("position", [0, 0, 0])
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	anim.direction = clampi(int(d.get("facing", 2)), 0, 7)
	anim.play(&"idle", true)
	stats.load_dict(d.get("stats", {}))
	machine.change(&"idle")
