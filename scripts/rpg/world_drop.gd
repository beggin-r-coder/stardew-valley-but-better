class_name WorldDrop
extends Node3D
## An item lying in the world (enemy loot, reward caches).
##
## * pops out of its source on an arc, lands, then bobs gently
## * collectable after a short delay; inside pickup_radius it is pulled to the player
## * pickup is capacity-checked: whatever fits goes in, the rest stays on the ground
##   (no loss, and a _collected latch makes duplication impossible)
## * despawns after `lifetime` seconds. Drops are transient and not saved.

const PICKUP_RADIUS := 1.5
const COLLECT_RADIUS := 0.45
const ARM_DELAY := 0.45
const LIFETIME := 240.0

var item: ItemDefinition
var quantity := 1
var _age := 0.0
var _landed := false
var _collected := false
var _sprite: Sprite3D
var _full_warned_t := -10.0
var _base_y := 0.0
static var _player: Node3D


static func spawn(parent: Node, p_item: ItemDefinition, qty: int, from: Vector3, rng: RandomNumberGenerator) -> WorldDrop:
	var d := WorldDrop.new()
	d.item = p_item
	d.quantity = qty
	parent.add_child(d)
	d.global_position = from + Vector3(0, 0.4, 0)
	var ang := rng.randf() * TAU
	var land := from + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.5, 1.1)
	d._pop_to(land)
	return d


func _ready() -> void:
	add_to_group(&"world_drops")
	_sprite = Sprite3D.new()
	_sprite.texture = item.icon if item else null
	_sprite.pixel_size = 1.0 / 64.0
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.position.y = 0.25
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_sprite)
	if quantity > 1:
		var l := Label3D.new()
		l.text = "x%d" % quantity
		l.pixel_size = 0.008
		l.font_size = 26
		l.outline_size = 8
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(0.18, 0.12, 0)
		l.no_depth_test = true
		l.name = "Qty"
		add_child(l)


func _pop_to(land: Vector3) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(land + Vector3.UP * 2.0, land + Vector3.DOWN * 4.0, 1))
		if hit:
			land = hit.position
	var start := global_position
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		var p := start.lerp(land, t)
		p.y += sin(t * PI) * 0.9
		global_position = p, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_LINEAR)
	tw.tween_callback(func() -> void:
		_landed = true
		_base_y = global_position.y
		Sound.play_at(&"item_drop", global_position))


func _physics_process(delta: float) -> void:
	if _collected:
		return
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	if not _landed:
		return
	if _sprite:
		_sprite.position.y = 0.25 + sin(_age * 3.0) * 0.05
	if _age < ARM_DELAY:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var p := _player as Player
	if p == null or p.stats.is_dead():
		return
	var to := p.global_position + Vector3(0, 0.3, 0) - global_position
	var d := to.length()
	if d > PICKUP_RADIUS:
		return
	if p.inventory.space_for(item) <= 0:
		if _age - _full_warned_t > 4.0:
			_full_warned_t = _age
			p.notify_text("Inventory full: %s left on the ground" % item.display_name, true)
		return
	if d > COLLECT_RADIUS:
		global_position += to.normalized() * minf(d, delta * (4.0 + (PICKUP_RADIUS - d) * 8.0))
		return
	try_collect(p)


## Moves as much as fits into the player's inventory. Returns quantity collected.
func try_collect(p: Player) -> int:
	if _collected or item == null:
		return 0
	var fit := mini(p.inventory.space_for(item), quantity)
	if fit <= 0:
		return 0
	var left := p.inventory.add_item(item, fit)
	var got := fit - left
	quantity -= got
	if got > 0:
		p.notify_text("+%d %s" % [got, item.display_name], false, item.icon)
		Sound.play(&"pickup", 1.05)
		p.on_item_picked_up(item, got)
	if quantity <= 0:
		_collected = true
		queue_free()
	elif has_node("Qty"):
		(get_node("Qty") as Label3D).text = "x%d" % quantity
	return got
