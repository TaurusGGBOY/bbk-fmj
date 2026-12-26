extends RefCounted
## Independent one-instruction probes. These do not claim complete playthroughs.
const Puppet = preload("res://view/fmj_puppet.gd")
const Cast = preload("res://view/fmj_cast.gd")
var failures: Array[String] = []
var checked := {}


func actors(data: ChapterContent, cast: Cast) -> void:
	var rows := 0
	var references := 0
	var declared := {}
	for chapter in ["chapter45", "chapter67"]:
		var path := "res://data/%s/actor_mapping.json" % chapter
		var mapping: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for row in mapping.actors:
			rows += 1
			var def: Dictionary = data.actors[row.actor_id]
			var index := int(def.get("walking_sprite_index", def.get("battle_sprite_index")))
			var sprite := "8:%d:%d" % [def.type, index]
			if cast.prefixes.get(row.actor_id) != row.atlas_prefix or sprite != row.sprite_id:
				failures.append(row.actor_id)
			for k in row.get("atlas_keys", []):
				declared[k] = true
				_check(cast, k, row.actor_id)
			for ref in row.references:
				references += 1
				var op := data.instruction(ref.script, ref.address)
				if (
					op.get("name") != ref.opcode
					or not _refers_to(op, int(data.actors[row.actor_id].index))
				):
					failures.append("%s %s" % [row.actor_id, ref])
	var counts := [0, 0, 0, 0, 0]
	var native_frames := 0
	var sprites := 0
	for id in data.actors:
		var kind := int(data.actors[id].type)
		counts[kind] += 1
		if id == Cast.TRANSPARENT:
			if not cast.key(id).is_empty():
				failures.append(id)
			continue
		var actor := Puppet.new()
		actor.resource = id
		var frames := {}
		for facing in 4:
			for step in 4:
				var k := cast.key(id, facing, step)
				_check(cast, k, id)
				frames[k] = true
				if not k.is_empty() and cast.texture(k):
					actor.set_frame(cast.texture(k), Basis.IDENTITY, .03125)
					if kind == 4:
						actor.prop(
							Basis.IDENTITY,
							int(data.actors[id].index),
							ChapterWorld.sprite_frame(step),
							.5
						)
					if (
						actor.body.texture != cast.texture(k)
						or actor.rim.get_shader_parameter("actor") != actor.body.texture
					):
						failures.append("frame binding " + k)
		if (
			actor.body.texture
			and actor.body.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST
			and actor.shadow.mesh
			and actor.body.transform.is_finite()
		):
			sprites += 1
		else:
			failures.append("sprite " + id)
		actor.free()
		if kind <= 2:
			native_frames += frames.size()
			if frames.size() < 4:
				failures.append("directions " + id)
		if kind == 1 or kind == 3:
			for phase in ["idle", "windup", "attack", "hurt", "down", "magic", "item", "defend"]:
				_check(cast, cast.key(id, 2, 0, phase), id)
	for k in cast.catalog.artwork:
		_check(cast, k, "atlas")
	failures.append_array(cast.catalog.errors)
	print(
		"CAST records=",
		counts,
		" sprites=",
		sprites,
		" directional=",
		native_frames,
		" rows=",
		rows,
		" refs=",
		references,
		" declared=",
		declared.size(),
		" atlas=",
		cast.catalog.artwork.size(),
		" checked=",
		checked.size()
	)
	if counts != [0, 3, 34, 63, 43]:
		failures.append("actor identity count")


func _refers_to(op: Dictionary, idx: int) -> bool:
	match op.name:
		"CREATEACTOR":
			return int(op.args[0]) == idx
		"CREATENPC", "CREATEBOX":
			return int(op.args[1]) == idx
		"ENTERFIGHT":
			return float(idx) in op.args.slice(1, 4)
		"INITFIGHT":
			return float(idx) in op.args.slice(0, 8)
	return false


func _check(cast: Cast, k: String, id: String) -> void:
	if k.is_empty():
		failures.append("empty key " + id)
		return
	if checked.has(k):
		return
	checked[k] = true
	var tex := cast.texture(k)
	if not tex or not tex.get_image() or not tex.get_image().get_used_rect().has_area():
		failures.append("empty image %s/%s" % [id, k])


func instructions(data: ChapterContent) -> void:
	var probe := ChapterSession.new(data)
	probe.start_new()
	probe.runtime().request = {}
	var base := probe.snapshot()
	var opcodes := {}
	var maps := {}
	var requests := {}
	var events := 0
	var rows := 0
	var branches := 0
	for script in data.scripts:
		var source: Dictionary = data.scripts[script]
		var offsets := {}
		var slots := {}
		for op in source.instructions:
			offsets[int(op.absolute_offset)] = true
			if op.name in ["CREATEBOX", "CREATENPC"]:
				slots[int(op.args[0])] = op
		for event in source.events:
			if int(event.address) == 0:
				continue
			events += 1
			if data.instruction(script, event.address).is_empty():
				failures.append("event %s/%d" % [script, event.event])
		for op in source.instructions:
			var location := "%s@%d" % [script, op.address]
			for target in op.target_absolute_offsets:
				branches += 1
				if not offsets.has(int(target)):
					failures.append("branch " + location)
			# Isolate state and seed only the dependencies of this operation
			# from ACT definitions and the script's own CREATE instructions.
			probe.state = base.duplicate(true)
			probe.trace.clear()
			var rt := probe.runtime()
			rt.script = script
			rt.pc = int(op.address)
			if op.name in ["NPCSTEP", "FACETOFACE", "NPCMOVEMOD", "MOVE"]:
				for slot in op.args.slice(0, 2 if op.name == "FACETOFACE" else 1):
					if slot:
						probe._execute(slots[int(slot)])
			if op.name in ["RESUMEACTORHP", "LEARNMAGIC", "DELETEACTOR"]:
				var id := "3:1:%d" % op.args[0]
				probe.state.actors[id] = data.actors[id].duplicate(true)
				probe.state.party.append(id)
			var result := probe.pump(1)
			if (
				not result.ok
				or not rt.error.is_empty()
				or probe.trace.is_empty()
				or probe.trace.back().command.get("opcode") != op.name
			):
				failures.append("dispatch %s %s %s" % [location, op.name, rt.error])
				continue
			rows += 1
			opcodes[op.name] = true
			if op.name == "LOADMAP":
				maps[probe.state.world.map_id] = true
			if op.name in ["CREATEBOX", "CREATENPC"]:
				var obj: Dictionary = rt.objects[str(int(op.args[0]))]
				if not data.actors.has(obj.resource):
					failures.append("actor " + location)
			if op.name in ["ENTERFIGHT", "INITFIGHT"]:
				var enemies: Array = (
					rt.request.enemies if op.name == "ENTERFIGHT" else rt.encounter.slice(0, 8)
				)
				for n in enemies:
					if n and not data.actors.has("3:3:%d" % n):
						failures.append("enemy " + location)
			if rt.request.is_empty():
				continue
			var kind: String = rt.request.kind
			requests[kind] = int(requests.get(kind, 0)) + 1
			if kind == "shop":
				for goods in rt.request.goods:
					if not data.goods.has(goods):
						failures.append("goods " + location)
			if kind == "movie" and rt.request.resource not in ["5:1:1", "5:1:2", "5:1:3", "5:1:4"]:
				failures.append("movie " + location)
	print(
		"TRACE audit scripts=",
		data.scripts.size(),
		" rows=",
		rows,
		" opcodes=",
		opcodes.size(),
		" events=",
		events,
		" targets=",
		branches,
		" maps=",
		maps.size(),
		" requests=",
		requests
	)
	if data.scripts.size() != 186 or rows != 6368 or opcodes.size() != 46 or maps.size() != 83:
		failures.append("GUT coverage")
