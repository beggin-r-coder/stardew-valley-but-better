class_name UseItemState
extends PlayerState
## Consuming an item (food, herbs, potions): a short drink/eat animation; the effect
## and the item removal happen together on the use frame, so being interrupted before
## it costs nothing and the item can never be consumed twice.

var slot := -1
var item: ItemDefinition
var _applied := false


func enter(data: Dictionary) -> void:
	slot = int(data.slot)
	item = data.item
	_applied = false
	player.anim.play(&"use", true)
	player.anim.frame_changed.connect(_on_frame)
	player.anim.animation_finished.connect(_on_finished)


func exit() -> void:
	if player.anim.frame_changed.is_connected(_on_frame):
		player.anim.frame_changed.disconnect(_on_frame)
	if player.anim.animation_finished.is_connected(_on_finished):
		player.anim.animation_finished.disconnect(_on_finished)


func physics_update(delta: float) -> void:
	player.movement.step(delta, player.read_move_input() * 0.35, false)
	player.stats.tick(delta)
	if player.input_buffer.consume(&"dodge"):
		player.try_dodge()


func _on_frame(_a: StringName, frame: int) -> void:
	if frame == 3 and not _applied:
		_applied = true
		player.apply_consumable(slot, item)


func _on_finished(_a: StringName) -> void:
	if not _applied:
		_applied = true
		player.apply_consumable(slot, item)
	if machine.current == self:
		machine.change(&"idle")


func on_interact_pressed() -> bool:
	return true


func allows_ui() -> bool:
	return false
