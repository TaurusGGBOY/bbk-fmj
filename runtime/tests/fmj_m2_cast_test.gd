extends SceneTree
const Sound = preload("res://src/chapter1/chapter_audio.gd")
const Cast = preload("res://view/fmj_cast.gd")
const Catalog = preload("res://view/fmj_map_catalog.gd")


func _initialize() -> void:
	var data := ChapterContent.new()
	if not data.load_file("res://data/game/classic.json").ok:
		quit(1)
		return
	var cast := Cast.new(Catalog.new(data.data), data.actors)
	var audit := preload("res://tests/fmj_m2_audit.gd").new()
	audit.actors(data, cast)
	var failures := audit.failures
	check_skills(data, failures)
	check_portraits(data, cast, failures)
	for failure in failures:
		push_error(failure)
	if failures.is_empty() and data.actors.size() == 143:
		print("FMJ_CAST_PASS")
		quit()
	else:
		quit(1)

func check_skills(data: ChapterContent, failures: Array[String]) -> void:
	var cues := {"magic": data.magics.keys(), "throw": [""]}
	for id in data.goods:
		if int(data.goods[id].type) in [7,8]:
			cues["throw"].append(id)
	for cmd in ["attack","defend","item","flee"]:
		cues[cmd] = [""]
	const FX = preload("res://view/fmj_combat_fx.gd")
	var seen := {}
	var checked := 0
	for side in ["party","enemies"]:
		for cmd in cues:
			for rid in cues[cmd]:
				var event := {"side":side, "command":cmd, "resource_id":rid}
				var style := FX.sound_style(event,data)
				checked += 1
				if seen.has(style):
					continue
				seen[style] = true
				var sample := load("res://assets/skills/%s.wav" % style) as AudioStreamWAV
				if not sample or sample.get_length() < .1 or sample.loop_mode != AudioStreamWAV.LOOP_DISABLED:
					failures.append("Missing/invalid skill effect " + style)
	if seen.size() != 18 or checked != 348:
		failures.append("Incomplete skill sounds %s %s" % [seen.size(), checked])
	print("CAST records skill effects=",seen.size()," actions=",checked)


func check_portraits(data: ChapterContent, cast: Cast, failures: Array[String]) -> void:
	var sound := Sound.new()
	sound._load_voice_manifest()
	var used := {}
	var lines := 0
	for script in data.scripts.values():
		for op in script.instructions:
			if op.name not in ["SAY","MESSAGE"]:
				continue
			var cue := "%s:%d:999" % [script.id, op.address]
			var who: String = sound.speaker_for(cue, op.name)
			if who in ["旁白","告示"]:
				if cast.portraits.portrait(who):
					failures.append("Unexpected illustration for " + who)
				continue
			lines += 1
			var art: AtlasTexture = cast.portraits.for_line(who, cue)
			if not art or not art.atlas or art.region.size.x < 500. or not Rect2(Vector2.ZERO,art.atlas.get_size()).encloses(art.region):
				failures.append("Missing bust " + who + " " + cue)
			else:
				used[art] = true
	for slot in range(1, 8):
		var address := data.event_address("1:2:1", slot)
		var token := "1:2:1:%d:99" % address
		var who := sound.speaker_for(token,"SAY")
		if cast.portraits.for_line(who,token) != cast.portraits.portrait("npc_%d" % (slot + 10)):
			failures.append("Wrong Sanqing speaker " + token)
	if lines != 631 or used.size() != 69:
		failures.append("Incomplete dialogue cast")
	print("CAST records illustrated=",lines," distinct=",used.size())
	sound.free()
