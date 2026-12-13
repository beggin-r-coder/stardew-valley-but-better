class_name NightLight
extends OmniLight3D
## Lantern / window light that fades in at dusk.

@export var max_energy := 1.6


func _ready() -> void:
	add_to_group(&"night_listeners")
	light_energy = 0.0
	shadow_enabled = false


func set_night(f: float) -> void:
	light_energy = max_energy * smoothstep(0.15, 0.8, f)
	visible = light_energy > 0.01 and Settings.lighting_effects
