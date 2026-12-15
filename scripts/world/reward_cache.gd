class_name RewardCache
extends Interactable
## A one-time treasure cache (the ruin reward). Opening it pops its loot as world
## drops and grants XP exactly once; the opened state is saved (persistent group).

@export var persistent_id := "reward_cache"
@export var loot: LootTable
@export var xp := 60
@export var title := "Ancient Cache"

var opened := false
var sprite: Sprite3D
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	super._init()
	kind = Kind.INSTANT
	prompt_verb = "Open"


func _ready() -> void:
	display_name = title
	add_to_group(&"persistent")
	add_to_group(&"billboards")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.8
	cs.shape = sh
	cs.position.y = 0.3
	add_child(cs)
	sprite = Sprite3D.new()
	PixelProps.configure(sprite, "reward_cache")
	add_child(sprite)
	_refresh()


func face_camera_yaw(yaw: float) -> void:
	if sprite:
		sprite.global_rotation.y = yaw


func can_interact(player: Node) -> bool:
	return not opened and super.can_interact(player)


func get_block_reason(_player: Node) -> String:
	return "It's empty" if opened else ""


func _on_completed(player: Node) -> void:
	if opened:
		return
	opened = true
	_rng.randomize()
	if loot:
		for e in loot.roll(_rng, {}):
			WorldDrop.spawn(get_tree().current_scene, e[0], e[1], global_position, _rng)
	if player is Player:
		var p := player as Player
		var got := p.progression.add_once_xp(xp, "cache_%s" % persistent_id, "treasure")
		if got > 0:
			CombatFeel.text_popup(global_position + Vector3(0, 1.0, 0), "+%d XP" % got, Color(0.7, 0.9, 1.0))
		p.notify_text("You found the %s!" % title)
	Sound.play_at(&"discovery", global_position)
	CombatFeel.ring(global_position + Vector3(0, 0.4, 0))
	_refresh()


func _refresh() -> void:
	if sprite:
		# plundered: the brass-bound cache becomes a plain, emptied chest
		PixelProps.configure(sprite, "storage_chest" if opened else "reward_cache")
	monitorable = not opened


func get_save_state() -> Dictionary:
	return {"opened": opened}


func apply_save_state(d: Dictionary) -> void:
	opened = bool(d.get("opened", false))
	_refresh()


func reset_state() -> void:
	opened = false
	_refresh()
