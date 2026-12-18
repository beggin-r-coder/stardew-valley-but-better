extends Node
## Autoload: lightweight audio service. Named sound events map to one or more
## streams (random variation + pitch jitter). Gameplay code only knows event names,
## so final audio can be swapped by editing EVENTS or replacing the wav files.

const EVENTS := {
	&"dew": {"files": ["sfx/dew"], "bus": "SFX", "db": -14., "pitch": 0.},
	&"petals": {"files": ["sfx/petals"], "bus": "SFX", "db": -13., "pitch": 0.},
	&"footstep": {"files": ["sfx/meadow_step_1", "sfx/meadow_step_2", "sfx/meadow_step_3", "sfx/meadow_step_4"], "bus": "SFX", "db": -14.0, "pitch": 0.12},
	&"footstep_dirt": {"files": ["sfx/footstep_dirt_1", "sfx/footstep_dirt_2", "sfx/footstep_dirt_3", "sfx/footstep_dirt_4"], "bus": "SFX", "db": -13.0, "pitch": 0.12},
	&"splash": {"files": ["sfx/splash_1", "sfx/splash_2", "sfx/splash_3"], "bus": "SFX", "db": -9.0, "pitch": 0.14},
	&"chop": {"files": ["sfx/chop_wood_1", "sfx/chop_wood_2", "sfx/chop_wood_3"], "bus": "SFX", "db": -4.0, "pitch": 0.08},
	&"stone": {"files": ["sfx/stone_hit_1", "sfx/stone_hit_2", "sfx/stone_hit_3"], "bus": "SFX", "db": -6.0, "pitch": 0.08},
	&"rustle": {"files": ["sfx/rustle_1", "sfx/rustle_2", "sfx/rustle_3"], "bus": "SFX", "db": -6.0, "pitch": 0.15},
	&"pickup": {"files": ["sfx/pickup"], "bus": "SFX", "db": -8.0, "pitch": 0.05},
	&"craft": {"files": ["sfx/craft_complete"], "bus": "SFX", "db": -6.0, "pitch": 0.0},
	&"footstep_stone": {"files": ["sfx/footstep_stone_1", "sfx/footstep_stone_2", "sfx/footstep_stone_3"], "bus": "SFX", "db": -15.0, "pitch": 0.1},
	# ---- Phase 2: combat and world events (procedural placeholders, tools/audio/audio_gen.py)
	&"swing": {"files": ["sfx/swing_1", "sfx/swing_2", "sfx/swing_3"], "bus": "SFX", "db": -9.0, "pitch": 0.1},
	&"swing_heavy": {"files": ["sfx/swing_heavy"], "bus": "SFX", "db": -7.0, "pitch": 0.06},
	&"impact": {"files": ["sfx/impact_1", "sfx/impact_2", "sfx/impact_3"], "bus": "SFX", "db": -4.0, "pitch": 0.1},
	&"enemy_attack": {"files": ["sfx/enemy_attack_1", "sfx/enemy_attack_2"], "bus": "SFX", "db": -6.0, "pitch": 0.12},
	&"slime": {"files": ["sfx/slime_1", "sfx/slime_2"], "bus": "SFX", "db": -8.0, "pitch": 0.15},
	&"defeat": {"files": ["sfx/defeat"], "bus": "SFX", "db": -6.0, "pitch": 0.08},
	&"dodge": {"files": ["sfx/dodge"], "bus": "SFX", "db": -8.0, "pitch": 0.1},
	&"item_drop": {"files": ["sfx/item_drop"], "bus": "SFX", "db": -10.0, "pitch": 0.12},
	&"player_hurt": {"files": ["sfx/player_hurt"], "bus": "SFX", "db": -5.0, "pitch": 0.08},
	&"level_up": {"files": ["sfx/level_up"], "bus": "SFX", "db": -5.0, "pitch": 0.0},
	&"discovery": {"files": ["sfx/discovery"], "bus": "SFX", "db": -6.0, "pitch": 0.0},
	&"rest": {"files": ["sfx/rest"], "bus": "SFX", "db": -7.0, "pitch": 0.0},
	&"chime": {"files": ["sfx/chime"], "bus": "SFX", "db": -17.0, "pitch": 0.0},
	&"land": {"files": ["sfx/land"], "bus": "SFX", "db": -12.0, "pitch": 0.1},
	&"swish": {"files": ["sfx/swish"], "bus": "SFX", "db": -19.0, "pitch": 0.12},
	&"fell": {"files": ["sfx/fell"], "bus": "SFX", "db": -8.0, "pitch": 0.06},
	&"ui_click": {"files": ["ui/ui_click"], "bus": "UI", "db": -10.0, "pitch": 0.06},
	&"ui_open": {"files": ["ui/ui_open"], "bus": "UI", "db": -10.0, "pitch": 0.04},
	&"ui_close": {"files": ["ui/ui_close"], "bus": "UI", "db": -10.0, "pitch": 0.04},
	&"ui_error": {"files": ["ui/ui_error"], "bus": "UI", "db": -10.0, "pitch": 0.0},
}
const ROOT := "res://assets/audio/"
const POOL_2D := 8
const POOL_3D := 10

var _streams: Dictionary = {}
var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _music: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
## Consecutive pickups climb a major pentatonic scale, then settle back
## after a short pause. Gathering a cluster plays a little melody.
const CHAIN_STEPS := [1.0, 1.125, 1.25, 1.5, 1.6667, 2.0, 2.25, 2.5]
const CHAIN_WINDOW_MS := 1600
var chain_step := 0
var _chain_at := -100000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 6.0
		p3.max_distance = 30.0
		add_child(p3)
		_pool3d.append(p3)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)


func _stream_for(event: StringName) -> AudioStream:
	var e: Dictionary = EVENTS.get(event, {})
	if e.is_empty():
		return null
	if not _streams.has(event):
		var arr: Array = []
		for f in e.files:
			var s = load(ROOT + f + ".wav")
			if s:
				arr.append(s)
		_streams[event] = arr
	var list: Array = _streams[event]
	return null if list.is_empty() else list[_rng.randi() % list.size()]


func play(event: StringName, pitch_scale: float = 1.0) -> void:
	var s := _stream_for(event)
	if s == null:
		return
	var e: Dictionary = EVENTS[event]
	var p := _free_player_2d()
	p.stream = s
	p.bus = e.bus
	p.volume_db = e.db
	p.pitch_scale = pitch_scale * (1.0 + _rng.randf_range(-e.pitch, e.pitch))
	p.play()


func play_at(event: StringName, position: Vector3, pitch_scale: float = 1.0, db_offset: float = 0.0) -> void:
	var s := _stream_for(event)
	if s == null:
		return
	var e: Dictionary = EVENTS[event]
	var p := _free_player_3d()
	p.stream = s
	p.bus = e.bus
	p.volume_db = e.db + db_offset
	p.global_position = position
	p.pitch_scale = pitch_scale * (1.0 + _rng.randf_range(-e.pitch, e.pitch))
	p.play()


## Pitch for the next link of the pickup chain (resets after CHAIN_WINDOW_MS).
func chain_pitch() -> float:
	var now := Time.get_ticks_msec()
	chain_step = chain_step + 1 if now - _chain_at < CHAIN_WINDOW_MS else 0
	_chain_at = now
	return CHAIN_STEPS[mini(chain_step, CHAIN_STEPS.size() - 1)]


## The pickup sound plus a soft bell, both on the chain's current note.
func play_chain() -> void:
	var p := chain_pitch()
	play(&"pickup", 0.95 + (p - 1.0) * 0.12)
	play(&"chime", p)


func play_music(path: String, fade: float = 2.0) -> void:
	var s: AudioStream = load(path)
	if s == null:
		return
	make_loop(s)
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", -6.0, fade)


static func make_loop(s: AudioStream) -> void:
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)


func _free_player_2d() -> AudioStreamPlayer:
	for p in _pool2d:
		if not p.playing:
			return p
	return _pool2d[_rng.randi() % _pool2d.size()]


func _free_player_3d() -> AudioStreamPlayer3D:
	for p in _pool3d:
		if not p.playing:
			return p
	return _pool3d[_rng.randi() % _pool3d.size()]
