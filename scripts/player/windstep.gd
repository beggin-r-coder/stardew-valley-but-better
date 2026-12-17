extends Node3D
## Short, steerable tailwind after a roll. Road wisps sustain it without
## overriding the player's input or moving through collision.
# G, A, B, D, E. A chain resolves on the same pitch after the fifth wisp.
const NOTES := [1., 1.122462, 1.259921, 1.498307, 1.681793]
const DURATION := 3.35
const MINT := Color("65f6cd")
const GOLD := Color("ffcf65")
var remaining := 0.0
var pickup_radius := 1.15
var chain := 0
var trail: CPUParticles3D

func _ready() -> void:
	trail = CPUParticles3D.new()
	trail.emitting = false
	trail.amount = 32
	trail.lifetime = .42
	trail.local_coords = false
	trail.mesh = Effects.quad(.115,1.45)
	trail.material_override = Effects.material("chip",.7,.9)
	trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	trail.emission_sphere_radius = .28
	trail.position.y = .37
	trail.gravity = Vector3(0,1.4,0)
	trail.direction = Vector3.UP
	trail.spread = 75
	trail.initial_velocity_max = 1.25
	trail.color_ramp = Effects.ramp([Color.WHITE,GOLD,MINT,Color(MINT,0.)])
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)

func clear() -> void:
	remaining = 0.
	chain = 0
	if trail: trail.emitting = false

func collect() -> void:
	chain = mini(chain+1,5)
	remaining = DURATION
	var hero := get_parent() as Player
	hero.stats.restore_stamina(12. + chain*2.)
	Sound.play(&"dew",NOTES[chain-1])
	if Settings.particle_quality > 0:
		Effects.burst(hero,global_position+Vector3.UP*.65,GOLD,12)

func tick(delta: float, state: StringName, moving: bool) -> void:
	if state not in [&"walk",&"run",&"idle",&"dodge"]:
		clear()
		return
	remaining = maxf(0.,remaining-delta)
	if remaining == 0.: chain = 0
	trail.emitting = Settings.particle_quality > 0 and (state == &"dodge" or (remaining>0 and moving))

func bonus() -> float:
	if remaining <= 0: return 0.
	# Additive boost so walking, analog steering and sprint stay distinct.
	return (1.65 + .28*chain) * smoothstep(0.,.36,remaining)
