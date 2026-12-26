extends Node
## Original remake audio with 2026 remastered BGM/SFX and full character voiceover.
const VOICE_MANIFEST := "res://assets/voice/voice_manifest.json"
const VOICE_CACHE_LIMIT := 16
const MIXER_DRAIN_MS := 180

var music_players: Array[AudioStreamPlayer] = []
var effects: Array[AudioStreamPlayer] = []
var voice_player: AudioStreamPlayer
var skill_player: AudioStreamPlayer
var current_track := ""
var active := 0
var _music_fades_db: Array[float] = [-60.0, -60.0]
var master := 0.75
var music_level := 0.52
var music_enabled := true
var settings_path := "user://chapter1-settings.cfg"
var effects_level := 0.65
var voice_level := 0.92
var muted := false
var transition: Tween
var _voice_duck_db := 0.0
var _duck_tween: Tween
var _voice_map: Dictionary = {}
var _speakers := {}
var _voice_cache: Dictionary = {}
var _voice_cache_order: Array[String] = []
var _voice_req_id := 0
var _last_step_ms := 0
var _step_rng := RandomNumberGenerator.new()
var _voice_http: HTTPRequest = null
var _voice_pending: Dictionary = {}
var _web_base_url := ""
signal drained
var stopping := false
var released := false
var _drain_until_ms := 0
var config := ConfigFile.new()


func _ready() -> void:
	if config.load(settings_path) == OK:
		master = clampf(float(config.get_value("audio", "master", master)), 0, 1)
		music_level = clampf(float(config.get_value("audio", "music", music_level)), 0, 1)
		effects_level = clampf(float(config.get_value("audio", "effects", effects_level)), 0, 1)
		voice_level = clampf(float(config.get_value("audio", "voice", voice_level)), 0, 1)
		music_enabled = bool(config.get_value("audio", "music_enabled", true))
		# Older files can contain a hidden global mute. Keep it silent but
		# expose it on the master slider so the player can restore audio.
		if bool(config.get_value("audio", "muted", false)):
			master = 0.
	for i in range(2):
		var player := AudioStreamPlayer.new()
		add_child(player)
		music_players.append(player)
	for i in range(8):
		var player := AudioStreamPlayer.new()
		add_child(player)
		effects.append(player)
	skill_player = AudioStreamPlayer.new()
	add_child(skill_player)
	voice_player = AudioStreamPlayer.new()
	add_child(voice_player)
	voice_player.finished.connect(_on_voice_finished)
	_load_voice_manifest()
	if OS.has_feature("web"):
		var evaluated = JavaScriptBridge.eval("new URL('./', document.baseURI).href")
		_web_base_url = str(evaluated) if evaluated != null else ""
		_voice_http = HTTPRequest.new()
		add_child(_voice_http)
		_voice_http.request_completed.connect(_on_voice_http_completed)


func _load_voice_manifest() -> void:
	if not FileAccess.file_exists(VOICE_MANIFEST):
		return
	var raw := FileAccess.get_file_as_string(VOICE_MANIFEST)
	if raw.is_empty():
		return
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return
	var entries = parsed.get("entries", [])
	if not entries is Array:
		return
	for item in entries:
		if not item is Dictionary:
			continue
		var sid := str(item.get("script_id", ""))
		var addr := int(item.get("address", -1))
		var op := str(item.get("opcode", ""))
		var rel_file := str(item.get("file", ""))
		if sid.is_empty() or addr < 0 or rel_file.is_empty():
			continue
		if not op.is_empty():
			var key := "%s|%d|%s" % [sid, addr, op]
			_voice_map[key] = rel_file
			_speakers[key] = str(item.get("speaker", ""))
		_voice_map["%s|%d" % [sid, addr]] = rel_file


func speaker_for(token: String, opcode: String) -> String:
	# The final token field is a transient event sequence, not part of the line ID.
	var parts := token.rsplit(":", true, 2)
	if parts.size() < 3:
		return ""
	return _speakers.get("%s|%d|%s" % [parts[0], int(parts[1]), opcode], "")


func set_levels(master_value: float, music_value: float, effects_value: float) -> void:
	master = clampf(master_value, 0, 1)
	music_level = clampf(music_value, 0, 1)
	effects_level = clampf(effects_value, 0, 1)
	config.set_value("audio", "master", master)
	config.set_value("audio", "music", music_level)
	config.set_value("audio", "effects", effects_level)
	config.set_value("audio", "voice", voice_level)
	config.set_value("audio", "muted", muted)
	config.set_value("audio", "music_enabled", music_enabled)
	config.save(settings_path)
	for index in music_players.size():
		_set_music_fade(_music_fades_db[index], index)
	for player in effects:
		player.volume_db = _volume(effects_level)
	skill_player.volume_db = _volume(effects_level)
	if voice_player != null:
		voice_player.volume_db = _volume(voice_level)
		if voice_player.playing:
			_update_voice_duck()


func _volume(level: float) -> float:
	return linear_to_db(maxf(0.0001, level * master)) if not muted else -80.0


func _set_music_fade(value: float, index: int) -> void:
	_music_fades_db[index] = value
	# A transition owns only attenuation; user gain and voice ducking remain live.
	var level := music_level if music_enabled else 0.
	music_players[index].volume_db = maxf(-80.0, _volume(level) + value + _voice_duck_db)


func _set_voice_duck(db: float) -> void:
	_voice_duck_db = db
	for index in music_players.size():
		_set_music_fade(_music_fades_db[index], index)


func _tween_duck(target_db: float, duration: float) -> void:
	if _duck_tween != null:
		_duck_tween.kill()
		_duck_tween = null
	if stopping:
		return
	if absf(_voice_duck_db - target_db) < 0.05:
		_set_voice_duck(target_db)
		return
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_voice_duck, _voice_duck_db, target_db, duration)


func ambience(cave: bool, battle: bool, track_override: String = "") -> void:
	if stopping:
		return
	var track_name := (
		track_override
		if not track_override.is_empty() and ResourceLoader.exists("res://assets/chapter1/audio/%s.ogg" % track_override)
		else (
			"guardians_of_the_lamps"
			if battle
			else ("breath_below_the_mountain" if cave else "wind_over_sanqing")
		)
	)
	if track_name == current_track:
		return
	if battle and not OS.has_feature("web"):
		# Only on battle entry. Subsequent refreshes must not interrupt an in-battle SAY.
		stop_voice()
	current_track = track_name
	var old := music_players[active]
	active = 1 - active
	var player := music_players[active]
	var path := "res://assets/chapter1/audio/%s.ogg" % track_name
	if not ResourceLoader.exists(path):
		return
	var stream: AudioStreamOggVorbis = load(path)
	stream.loop = true
	player.stream = stream
	_set_music_fade(-60.0, active)
	player.play()
	if transition != null and transition.is_running():
		transition.kill()
	transition = create_tween().set_parallel(true)
	transition.tween_method(_set_music_fade.bind(active), -60.0, 0.0, 1.1)
	transition.tween_method(_set_music_fade.bind(1 - active), _music_fades_db[1 - active], -60.0, 1.1)
	transition.chain().tween_callback(old.stop)


var step_surface := "stone"


func play_step(surface: String = "") -> void:
	if stopping:
		return
	var mat := surface if not surface.is_empty() else step_surface
	if mat not in ["stone", "wood", "grass", "water", "cave"]:
		mat = "stone"
	var variant := _step_rng.randi_range(0, 2)
	var path := "res://assets/chapter1/audio/step_%s_%d.wav" % [mat, variant]
	if not ResourceLoader.exists(path):
		play_effect("step")
		return
	for player in effects:
		if not player.playing:
			player.stream = load(path)
			player.pitch_scale = _step_rng.randf_range(0.93, 1.07)
			player.volume_db = maxf(-80.0, _volume(effects_level) - 4.0)
			player.play()
			return


func play_effect(effect_name: String) -> void:
	if stopping:
		return
	var path := "res://assets/chapter1/audio/%s.wav" % effect_name
	if not ResourceLoader.exists(path):
		return
	for player in effects:
		if not player.playing:
			player.stream = load(path)
			if effect_name == "step":
				player.pitch_scale = _step_rng.randf_range(0.91, 1.09)
				player.volume_db = maxf(-80.0, _volume(effects_level) - 4.5)
			else:
				player.pitch_scale = 1.0
				player.volume_db = _volume(effects_level)
			player.play()
			return


func _cache_voice(rel_file: String, stream: AudioStream) -> void:
	if _voice_cache.has(rel_file):
		_voice_cache_order.erase(rel_file)
	_voice_cache[rel_file] = stream
	_voice_cache_order.append(rel_file)
	while _voice_cache_order.size() > VOICE_CACHE_LIMIT:
		var oldest: String = _voice_cache_order.pop_front()
		_voice_cache.erase(oldest)


func _start_voice_stream(stream: AudioStream) -> void:
	if stopping or stream == null or voice_player == null:
		return
	voice_player.stop()
	voice_player.stream = stream
	voice_player.volume_db = _volume(voice_level)
	voice_player.play()
	_update_voice_duck()


func _update_voice_duck() -> void:
	_tween_duck(-6.0 if _volume(voice_level) > -80.0 else 0.0, 0.18)


func play_voice_token(token: String, opcode: String = "") -> void:
	if stopping or token.is_empty() or voice_player == null:
		return
	var parts := token.split(":")
	if parts.size() < 3:
		return
	var script_id := ":".join(parts.slice(0, parts.size() - 2))
	var address := int(parts[parts.size() - 2])
	var rel_file := ""
	if not opcode.is_empty():
		rel_file = str(_voice_map.get("%s|%d|%s" % [script_id, address, opcode], ""))
	else:
		# Address-only lookup is for callers without an opcode. When the
		# instruction changed, never borrow a different line at that address.
		rel_file = str(_voice_map.get("%s|%d" % [script_id, address], ""))
	if rel_file.is_empty():
		stop_voice()
		return
	# Release the previous line while waiting for a download or a missing
	# local resource. Starting a valid stream immediately retargets the fade.
	stop_voice()
	var req_id := _voice_req_id
	if _voice_cache.has(rel_file):
		var cached: AudioStream = _voice_cache[rel_file]
		_voice_cache_order.erase(rel_file)
		_voice_cache_order.append(rel_file)
		_start_voice_stream(cached)
		return
	if OS.has_feature("web"):
		if _voice_http == null or _web_base_url.is_empty():
			return
		_voice_http.cancel_request()
		_voice_pending = {"req_id": req_id, "rel_file": rel_file}
		var err := _voice_http.request(_web_base_url + rel_file)
		if err != OK:
			_voice_pending.clear()
			_tween_duck(0.0, 0.2)
		return
	var res_path := "res://assets/" + rel_file
	if not ResourceLoader.exists(res_path):
		return
	var stream := ResourceLoader.load(res_path) as AudioStream
	if stream != null and req_id == _voice_req_id and not stopping:
		_cache_voice(rel_file, stream)
		_start_voice_stream(stream)


func _on_voice_http_completed(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	var pending := _voice_pending
	_voice_pending = {}
	if stopping or pending.is_empty():
		return
	var req_id := int(pending.get("req_id", -1))
	var rel_file := str(pending.get("rel_file", ""))
	if req_id != _voice_req_id:
		return
	# A static site's fallback can answer a missing asset with HTML and 200.
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.slice(0, 4) != "OggS".to_ascii_buffer():
		_tween_duck(0.0, 0.2)
		return
	var stream := AudioStreamOggVorbis.load_from_buffer(body)
	if stream == null:
		_tween_duck(0.0, 0.2)
		return
	_cache_voice(rel_file, stream)
	_start_voice_stream(stream)


func stop_voice(restore_duck: bool = true) -> void:
	_voice_req_id += 1
	_voice_pending = {}
	if _voice_http != null:
		_voice_http.cancel_request()
	if voice_player != null:
		voice_player.stop()
		voice_player.stream = null
	if restore_duck and not stopping:
		_tween_duck(0.0, 0.25)


func _on_voice_finished() -> void:
	if voice_player != null:
		voice_player.stream = null
	if not stopping:
		_tween_duck(0.0, 0.28)


func on_record(record: Dictionary) -> void:
	var command: Dictionary = record.command
	match str(command.get("kind", "")):
		"load":
			# Emitted after validation, before the restored line starts.
			stop_voice()
		"move":
			if bool(command.get("moved", false)):
				var now_ms := Time.get_ticks_msec()
				if now_ms - _last_step_ms >= 210:
					_last_step_ms = now_ms
					play_step(step_surface)
		"shop_buy", "equip":
			play_effect("confirm")
		"opcode":
			if command.get("opcode") == "GAINGOODS":
				play_effect("reward")
		"field_magic":
			play_effect("spell")


func visual_event(event: Dictionary) -> void:
	if stopping:
		return
	if event.get("type") == "action":
		var style := str(event.get("sound_style", ""))
		if style.is_empty():
			return
		var path := "res://assets/skills/%s.wav" % style
		skill_player.stream = load(path)
		skill_player.volume_db = _volume(effects_level)
		# Keep timing close to the travelling effect. Derive variation from
		# the original skill number without consuming combat RNG.
		var rid := str(event.get("resource_id",""))
		var variant := int(rid.get_slice(":",2)) if rid else 0
		skill_player.pitch_scale = 1. + ((variant*3+2)%5 - 2)*.018
		skill_player.play(.14 if event.command == "throw" and style != "dart" else 0.)
	elif event.get("type") == "vitals" and int(event.get("hp_delta", 0)) < 0:
		var dmg := absi(int(event.get("hp_delta", 0)))
		if dmg >= 180 and ResourceLoader.exists("res://assets/chapter1/audio/slash_crit.wav"):
			play_effect("slash_crit")
		elif dmg >= 90 and ResourceLoader.exists("res://assets/chapter1/audio/break_crystal.wav"):
			play_effect("break_crystal")
		else:
			play_effect("hit")


func _stop_all() -> void:
	if stopping:
		return
	stopping = true
	current_track = ""
	_voice_req_id += 1
	_voice_pending = {}
	if transition != null:
		transition.kill()
		transition = null
	if _duck_tween != null:
		_duck_tween.kill()
		_duck_tween = null
	if _voice_http != null:
		_voice_http.cancel_request()
	var all_players: Array[AudioStreamPlayer] = []
	all_players.append_array(music_players)
	all_players.append_array(effects)
	all_players.append(skill_player)
	if voice_player != null:
		all_players.append(voice_player)
	var had_stream := false
	for player in all_players:
		had_stream = had_stream or player.stream != null
		player.stop()
		player.stream = null
	_voice_cache.clear()
	_voice_cache_order.clear()
	if had_stream:
		_drain_until_ms = Time.get_ticks_msec() + MIXER_DRAIN_MS


func _exit_tree() -> void:
	_stop_all()
	# Engine-driven shutdown can skip or interrupt drain(). No more frames
	# are guaranteed here. Give the desktop mixer only the time still owed.
	var remaining := _drain_until_ms - Time.get_ticks_msec()
	if remaining > 0 and not OS.has_feature("web"):
		OS.delay_msec(remaining)


## Join any shutdown already in progress. Late UI signals cannot restart playback.
func drain() -> void:
	if released:
		return
	if stopping:
		await drained
		return
	_stop_all()
	# The first idle delta can include seconds of map loading. A SceneTreeTimer
	# alone can therefore expire before the mixer has run even once.
	while Time.get_ticks_msec() < _drain_until_ms:
		await get_tree().process_frame
	released = true
	drained.emit()
