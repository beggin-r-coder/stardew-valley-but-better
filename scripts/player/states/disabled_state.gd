class_name DisabledState
extends PlayerState
## Player control suspended (menus, crafting UI, cutscenes). Body still settles.


func enter(_data: Dictionary) -> void:
	player.anim.play(&"idle")


func physics_update(delta: float) -> void:
	player.movement.step(delta, Vector2.ZERO, false)
	player.stats.tick(delta)


func on_interact_pressed() -> bool:
	return true
