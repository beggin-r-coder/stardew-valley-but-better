class_name StorageChest
extends Interactable
## Storage container. Opening it shows the transfer panel. Phase 3: every container
## is a construction piece; its Inventory is owned by ConstructionManager (keyed by
## the piece's stable id) and only referenced here, so contents persist independently
## of this node and can never be duplicated by re-instancing it.

signal opened(chest: StorageChest)

const CAPACITY := 12

var storage := Inventory.new(CAPACITY, 0)
var sprite: Sprite3D
## false when the owner builds its own 3D geometry and collision (large chest, crate).
var use_sprite := true
var container_id := ""


## Call before adding to the tree.
func configure(inv: Inventory, title: String, with_sprite: bool, id: String) -> void:
	storage = inv
	display_name = title
	use_sprite = with_sprite
	container_id = id


func _init() -> void:
	super._init()
	kind = Kind.INSTANT
	prompt_verb = "Open"
	display_name = "Storage Chest"


func _ready() -> void:
	add_to_group(&"storage_chests")
	add_to_group(&"billboards")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.7
	cs.shape = sh
	cs.position.y = 0.3
	add_child(cs)
	if not use_sprite:
		return
	sprite = Sprite3D.new()
	PixelProps.configure(sprite, "storage_chest")
	add_child(sprite)
	var body := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.5, 0.45)
	bcs.shape = box
	bcs.position.y = 0.25
	body.add_child(bcs)
	add_child(body)


func face_camera_yaw(yaw: float) -> void:
	if sprite:
		sprite.global_rotation.y = yaw


func begin(_player: Node) -> bool:
	return true


func complete(_player: Node) -> void:
	Sound.play_at(&"ui_open", global_position)
	opened.emit(self)


func get_save_state() -> Dictionary:
	return storage.to_dict()


func apply_save_state(d: Dictionary) -> void:
	storage.load_dict(d, Registry.item_resolver())
