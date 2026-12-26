extends SceneTree

var app
var mode: String


func _initialize() -> void:
	# Mute only this test process, before any autostart players enter the tree.
	# Keep CoreAudio active so we exercise the real mixer and shutdown path.
	AudioServer.set_bus_mute(0, true)
	if not AudioServer.is_bus_mute(0):
		push_error("Cannot mute test output")
		quit(1)
		return
	run.call_deferred()


func fail(reason: String) -> void:
	push_error(reason)
	await app.sound.drain()
	quit(1)


func run() -> void:
	mode = OS.get_cmdline_user_args()[0]
	app = preload("res://scenes/fmj_hd2d.tscn").instantiate()
	app.replay_directory = "/tmp/codextmp/bbk-m4/audio"
	root.add_child(app)
	var audio = app.sound
	var driver := AudioServer.get_driver_name()
	if (
		driver == "Dummy"
		or audio.muted
		or minf(audio.master, minf(audio.music_level, audio.effects_level)) <= 0
	):
		await fail("Needs an active audio driver and enabled game audio")
		return
	if "battle" in mode:
		audio.play_voice_token("1:1:1:923:1", "SAY")
		audio.ambience(false, true)
		if audio.voice_player.playing:
			await fail("Pre-fight dialogue overlapped battle")
			return
	elif "cave" in mode:
		audio.ambience(true, false)
	await create_timer(.55).timeout
	var track: AudioStreamPlayer = audio.music_players[audio.active]
	if not track.playing or track.get_playback_position() <= 0.:
		await fail("Music did not advance")
		return
	if "battle" in mode:
		var foe := "window" in mode
		audio.visual_event({"type":"action", "command":"magic", "resource_id":"4:1:1",
			"sound_style":"blade", "side":"enemies" if foe else "party"})
		audio.visual_event({"type": "vitals", "hp_delta": -12})
	else:
		app._button(app.overlay, "返回", Rect2(0, 0, 100, 40), func(): pass).pressed.emit()
	var effect: AudioStreamPlayer = audio.effects[0]
	for i in 40:
		await process_frame
		if effect.playing and effect.get_playback_position() > 0.:
			break
	if not effect.playing or effect.get_playback_position() <= 0.:
		await fail("Effect did not advance")
		return
	if "battle" in mode:
		for i in 40:
			await process_frame
			if audio.skill_player.playing and audio.skill_player.get_playback_position() > 0.:
				break
		if not audio.skill_player.playing or audio.skill_player.get_playback_position() <= 0.:
			await fail("Skill sound did not advance")
			return
		if audio.voice_player.playing or not audio.skill_player.stream.resource_path.ends_with("/skills/blade.wav"):
			await fail("Unexpected battle voice or wrong strike sound")
			return
		print("SKILL ", audio.skill_player.stream.resource_path)
	audio.play_voice_token("1:1:1:923:1", "SAY")
	var voice: AudioStreamPlayer = audio.voice_player
	for i in 40:
		await process_frame
		if voice.playing and voice.get_playback_position() > 0.:
			break
	if not voice.playing or voice.get_playback_position() <= 0.:
		await fail("Voice did not advance")
		return
	print(
		"PLAY ",
		mode,
		" ",
		driver,
		" ",
		audio.current_track,
		" ",
		track.get_playback_position(),
		" ",
		effect.stream.resource_path,
		" ",
		effect.get_playback_position(),
		" voice=",
		voice.get_playback_position(),
		" master_muted=", AudioServer.is_bus_mute(0)
	)
	audio.drained.connect(verify)
	if "window" in mode:
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		app.overlay.get_node("QuitConfirm/Exit").pressed.emit()
	else:
		app.shutdown()
	# Simulate queued UI and world callbacks during the mixer's last frame.
	audio.play_effect("back")
	audio.ambience(true, false)


func verify() -> void:
	var audio = app.sound
	for player in audio.music_players + audio.effects + [audio.voice_player, audio.skill_player]:
		if player.playing or player.stream != null:
			push_error("Active player after drain")
			return
	if audio._duck_tween != null:
		push_error("Duck tween still alive after drain")
		return
	if audio.released and audio.transition == null and audio.current_track == "":
		print("M4_DRAINED ", mode)
