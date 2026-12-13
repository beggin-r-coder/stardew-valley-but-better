class_name AmbientEmitter
extends AudioStreamPlayer3D
## Looping positional ambience (river, forest wind). Starts at a random offset so
## several emitters never phase together.

@export_file("*.wav", "*.ogg") var stream_path := ""


func _ready() -> void:
	bus = "Ambience"
	if stream_path != "":
		var s: AudioStream = load(stream_path)
		Sound.make_loop(s)
		stream = s
		play(randf() * maxf(s.get_length() - 0.1, 0.0))
