extends RefCounted
## Fixed-FPS runs can advance many simulated seconds between mixer callbacks.
## Let queued gameplay nodes exit, then drain the real-time audio thread.
static func drain(tree: SceneTree) -> void:
	await tree.process_frame
	for voice in Sound.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
	var deadline := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(8)
		await tree.process_frame
