extends "res://tests/fmj_m3_combat_test.gd"

const Puppet = preload("res://view/fmj_puppet.gd")
var stage
var counts := [0, 0, 0, 0, 0]
var forms := {}
var generated := 0


func run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output = OS.get_cmdline_user_args()[0]
		if (
			DisplayServer.get_name() == "headless"
			or DirAccess.make_dir_recursive_absolute(output) != OK
		):
			quit(1)
			return
	await process_frame
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(data.load_file("res://data/game/classic.json").ok, "content")
	app = APP.instantiate()
	var folder := "/tmp/codextmp/bbk-m7/check-%d" % OS.get_process_id()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	stage = app.stage
	cast = stage.cast
	atlas()
	await walk()
	await poses()
	await outcome()
	check(cast.catalog.errors.is_empty(), str(cast.catalog.errors))
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(after == before and after == 0, "orphan nodes %d -> %d" % [before, after])
	print(
		"M7 visible=",
		counts,
		" generated=",
		generated,
		" enemy forms=",
		forms.size(),
		" orphans=",
		after
	)
	OS.remove_logger(watch)
	errors.append_array(watch.errors)
	for error in errors:
		push_error(error)
	print("FMJ_M7_ANIM_PASS" if errors.is_empty() else "FMJ_M7_ANIM_FAIL")
	quit(0 if errors.is_empty() else 1)


func atlas() -> void:
	for id in data.actors:
		var row: Dictionary = data.actors[id]
		var kind := int(row.type)
		if id == Cast.TRANSPARENT:
			check(cast.key(id).is_empty(), "hidden chest")
			continue
		counts[kind] += 1
		var actor := Puppet.new()
		root.add_child(actor)
		actor.resource = id
		if kind == 3:
			forms[row.battle_sprite_index] = true
		for face in 4 if kind <= 2 else 1:
			for step in 4:
				var tex := (
					cast.texture(cast.key(id, face, step))
					if kind == 4
					else cast.stride(id, face, step)
				)
				check(tex != null and tex.get_image().get_used_rect().has_area(), id + " frame")
				if (
					kind <= 2
					and step % 2 == 0
					and cast.key(id, face, step) == cast.key(id, face, 1)
				):
					var base := cast.texture(cast.key(id, face, 1))
					check(
						tex.get_image().get_data() != base.get_image().get_data(),
						id + " synthesized"
					)
					check(tex == cast.stride(id, face, step), id + " cache")
					generated += 1
				actor.set_frame(tex, Basis.IDENTITY, .033)
				if kind == 4:
					actor.prop(
						Basis.IDENTITY, int(row.index), ChapterWorld.sprite_frame(step), .1 * step
					)
				else:
					actor.travel(Vector2(step, 0), .063, false)
					actor.frame_key = cast.key(id,face,step)
					actor.facing = face
					actor.orient(true)
					cast.dress(actor)
					actor.pose(Basis.IDENTITY, step * .14, true, kind == 2)
					check(actor.figure.relief.mesh != null and not actor.body.visible, id+" relief")
					check(actor.figure.ink.get_shader_parameter("frame") == tex, id+" pigment")
					if kind <= 2 and face > 0 and step == 0:
						check(absf(actor.turn) > .001 and absf(actor.turn) < PI*.25, id+" turn")
					check(actor.body.transform == actor.outline.transform, id + " outline")
				valid(actor, id)
		actor.free()
	check(counts == [0, 3, 34, 63, 42] and generated > 0 and forms.size() == 48, "coverage")


func valid(actor: Puppet, id: String) -> void:
	check(
		(
			actor.body.texture != null
			and actor.body.transform.is_finite()
			and actor.body.basis.determinant() > 0.
		),
		id
	)
	check(actor.body.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, id + " filter")


func walk() -> void:
	fixture("2:1:2")
	vm.state.world.x = 19
	vm.state.world.y = 3
	vm.state.world.facing = 3
	app._refresh()
	for i in 16:
		tick()
	check(is_instance_valid(app._place) and app._place.visible, "location scroll")
	await shoot("01-hud")
	var drain = app.party_hud.drain
	for key in ["0:0", "0:1"]:
		drain.sample(key, 1.)
		drain.sample(key, .5)
		drain.advance(.1)
		check(drain.tracks[key].rim == 1., "delayed " + key)
		drain.advance(.1)
		drain.advance(.09)
		check(drain.tracks[key].rim < 1. and drain.tracks[key].rim > .5, "drain " + key)
		drain.sample(key, 1.)
	for i in 3:
		vm.state.world.x -= 1
		tick(.062)
		var actor: Puppet = stage.field.actors[0]
		check(
			(
				actor.cell.x > vm.state.world.x
				and actor.cell.x < vm.state.world.x + 1
				and actor.body.position == Vector3.ZERO
				and actor.figure.position == Vector3.ZERO
				and actor.figure.basis.is_equal_approx(stage.field.camera.basis)
				and actor.figure.weight <= .004 and absf(actor.figure.reach) > .01
			),
			"stride"
		)
		await shoot("02-walk-%d" % i)
		tick(.073)
		check(not stage.field.dust.marks.is_empty() and actor.body.position.y < .01, "contact")
		tick(.025)
		await shoot("03-land-%d" % i)
	tick(.5)
	check(stage.field.dust.marks.is_empty(), "dust settled")


func sample(side: String, command: String, t: float, rid := "") -> void:
	stage._active_action = {
		"action":
		{
			"side": side,
			"actor": 0,
			"command": command,
			"resource_id": rid,
			"target": -1 if command == "defend" else 0
		},
		"round": 1,
		"events": []
	}
	stage._action_age = t
	stage._perform(vm.runtime().combat)
	stage.queue_redraw()
	var actor: Puppet = stage.fighters[side + ":0"]
	valid(actor, actor.resource + command)
	if command == "attack":
		var foot: Vector3 = stage._spots[side+":0"]
		var camera: Camera3D = stage.arena.camera
		var enemy := "party" if side == "enemies" else "enemies"
		var end: Vector3 = stage._spots[enemy+":0"]
		if t > 0. and t < stage.HOME:
			check(actor.position.distance_to(end)<foot.distance_to(end), "advance "+side)
			if t >= stage.STEP * 4. and t <= stage.RELEASE:
				var reach := 3.10 if (actor.resource in stage.VISUAL_BOSSES or stage.Balance.BOSS_HP.has(actor.resource)) else 2.15
				check(absf(actor.position.z-end.z)<.01 and actor.position.distance_to(end)<reach, "contact %s %s dz=%.3f d=%.3f" % [side, actor.resource, absf(actor.position.z-end.z), actor.position.distance_to(end)])
			elif t > stage.RELEASE:
				var stop: Vector3 = stage._approach(foot,[end],actor.resource,stage.CONTACT)
				check(actor.position.is_equal_approx(stop.lerp(foot,smoothstep(stage.RELEASE,stage.HOME,t))),"retreat "+side)
		else:
			check(actor.position.is_equal_approx(foot),"return "+side)
		var unit := actor.body.pixel_size * camera.to_local(foot).z / camera.to_local(actor.position).z
		var expected_unit: float = stage._unit(actor.resource)
		if not actor.art_key.is_empty():
			var sid := actor.art_key.rsplit("_s", true, 1)[0]
			if FMJHeroAnim.has(sid):
				expected_unit *= FMJHeroAnim.scale(sid)
		check(is_equal_approx(unit, expected_unit), "stable scale "+actor.resource)
		check(is_equal_approx(actor.figure.position.y,.014), "grounded")
		var relief := actor.figure.relief
		var pivot: Vector3 = actor.figure.ink.get_shader_parameter("anchor")
		var anchor := relief.global_transform * Vector3(pivot.x,pivot.y,0.)
		var foot_projected := camera.unproject_position(actor.figure.global_position)
		check(foot_projected.distance_to(camera.unproject_position(anchor)) < .01,"contact projection "+actor.resource)
		var depth := camera.to_local(anchor).z-camera.to_local(actor.figure.global_position).z
		# Release overlaps the first 0.6 step of the return. Check the
		# projected depth through that blend and its exact reset afterwards.
		if t >= stage.RELEASE - .5 * stage.STEP and t < stage.RELEASE + .6 * stage.STEP:
			var fade := 1. - smoothstep(-.5, .6, (t - stage.RELEASE) / stage.STEP)
			check(absf(depth - .36 * fade) < .001, "release depth " + actor.resource)
		elif t >= stage.STEP * 3. and t < stage.RELEASE:
			check(depth>.3,"blade behind recoil "+actor.resource)
		else:
			check(absf(depth)<.001,"stale depth offset "+actor.resource)
	if command == "defend" and side == "party":
		check(actor.frame_key.ends_with("_battle_defend"), "defend pose")
	if command in ["magic","throw","item"]:
		var n := int(stage.Timing.index(stage._active_action.action,data))
		var c_t: float = stage.Timing.hd_cast_time(n) if FMJFlipbookFx.has(n) else stage.Timing.cast_time(n)
		var i_t: float = stage.Timing.hd_impact(n) if FMJFlipbookFx.has(n) else stage.Timing.impact(n)
		if t >= c_t and t < i_t:
			var drawn: bool = (stage.fx.flips._used > 0) if FMJFlipbookFx.has(n) else (stage.fx.strokes.get_surface_count() > 0)
			check(drawn, "effect " + command)


func enemy_poses(actor: Puppet) -> void:
	var id := actor.resource
	var strike := cast.key(id, 2, 1, "attack")
	var old_clock: float = stage.clock
	# Sample both halves of the 4 Hz fallback clock. Li Hu and the thief
	# have only _0 and _1, while other enemies use named poses.
	for t in [.125, .375]:
		stage.clock = t
		stage._active_action = {}
		stage._perform(vm.runtime().combat)
		check(actor.frame_key != strike, id + " idle used attack")
		stage._hurt["enemies:0"] = .12
		stage._perform(vm.runtime().combat)
		check(actor.frame_key != strike, id + " hurt used attack")
		stage._hurt.clear()
		stage._down["enemies:0"] = .10
		stage._perform(vm.runtime().combat)
		check(actor.frame_key != strike, id + " down used attack")
		stage._down.clear()
		sample("enemies", "magic", .17, "4:1:27")
		check(actor.frame_key != strike, id + " cast used attack")
		sample("enemies", "attack", stage.CONTACT)
		check(actor.frame_key == strike, id + " missing attack")
	stage.clock = old_clock


func poses() -> void:
	fixture("2:1:3")
	fight([6, 7, 8])
	for id in data.actors:
		var kind := int(data.actors[id].type)
		if kind not in [1, 3]:
			continue
		var side := "party" if kind == 1 else "enemies"
		var actor: Puppet = stage.fighters[side + ":0"]
		var original := actor.resource
		actor.resource = id
		if kind == 3:
			enemy_poses(actor)
		for t in [stage.STEP * 1.3, stage.CONTACT - .04, stage.CONTACT, stage.RELEASE + .02, stage.RELEASE + .6 * stage.STEP, stage.HOME - .03, stage.HOME + .12]:
			sample(side, "attack", t)
		check(
			actor.position.is_equal_approx(stage._spots[side + ":0"]),
			"return " + id
		)
		sample(side, "magic", .17, "4:1:27")
		sample(side, "magic", .72, "4:1:27")
		sample(side, "defend", .31)
		sample(side, "throw", .72, "6:8:1")
		sample(side, "item", .72, "6:9:17")
		actor.resource = original
	app._clear_overlay()
	sample("party", "attack", stage.CONTACT - .04)
	await shoot("04-strike")
	for slot in range(3):
		stage._active_action.events = [
			{"type":"vitals","actor":slot,"side":"enemies","hp_delta":-8,"reason":"physical"},
			{"type":"vitals","actor":1,"side":"party","hp_delta":-2,"reason":"poison"}
		]
		stage._action_age = stage.CONTACT
		stage._perform(vm.runtime().combat)
		check(stage._aim(stage._active_action.action) == [stage._spots["enemies:%d" % slot]], "resolved physical slot")
		check(absf(stage.fighters["party:0"].position.z-stage._spots["enemies:%d" % slot].z)<.001, "resolved lane")
	stage._hurt["enemies:0"] = .28
	sample("party", "attack", stage.RELEASE)
	check(is_equal_approx(stage.fighters["enemies:0"].figure.ink.get_shader_parameter("hit_gain"),1.65), "impact")
	await shoot("05-hit")
	stage._hurt.clear()
	sample("party", "magic", .72, "4:1:27")
	await shoot("06-sigil")
	sample("party", "defend", .31)
	await shoot("07-guard")
	stage._active_action = {}
	var keys := ["party:0", "party:1", "enemies:0", "enemies:1"]
	for i in 4:
		stage._statuses[keys[i]][FX.STATUS.keys()[i]] = 2
	stage._perform(vm.runtime().combat)
	stage.queue_redraw()
	await shoot("08-status")
	stage._down["enemies:0"] = .7
	stage._escape = .17
	stage._perform(vm.runtime().combat)
	check(stage.fighters["enemies:0"].body.modulate.a < .01, "dissolve")
	check(
		stage.fighters["party:0"].body.flip_h
		and stage.fighters["party:0"].position.x < stage._spots["party:0"].x
		and is_equal_approx(stage.fighters["party:0"].figure.position.y,.014),
		"flee"
	)


func outcome() -> void:
	fixture("2:1:3", 1, 1024300000)
	vm.state.actors["3:1:1"].learned_extra_magic_ids = ["4:1:22"]
	fight([6, 7, 8])
	await shoot("09-command")
	issue({"type": "magic", "magic_id": "4:1:22", "target": 0})
	for i in 600:
		if not stage.presentation_busy():
			break
		tick()
		if (
			stage._active_action.get("action", {}).get("resource_id") == "4:1:22"
			and stage._action_age >= .70
			and not seen.has("flame")
		):
			seen.flame = true
			await shoot("10-flame")
	tick(.19)
	check(
		(
			vm.runtime().combat.outcome == "won"
			and stage.celebration > 0.
			and stage.fighters["party:0"].body.position.y > .05
		),
		"victory"
	)
	if not output.is_empty():
		for i in 7:
			await RenderingServer.frame_post_draw
	await shoot("11-victory")
