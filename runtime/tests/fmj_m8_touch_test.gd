extends "res://tests/fmj_m2_story_test.gd"

var pad


func finger(point: Vector2, down: bool, canceled := false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 2
	ev.position = pad.get_global_transform_with_canvas() * point
	ev.pressed = down
	ev.canceled = canceled
	root.push_input(ev, true)


func tap(point: Vector2) -> void:
	finger(point, true)
	finger(point, false)
	advance()


func advance() -> void:
	tick(.17)
	pad._process(.17)


func button(code: int) -> void:
	tap(pad.primary + pad.ACTIONS[code][1])


func loc() -> Vector2i:
	return Vector2i(vm.state.world.x, vm.state.world.y)


func run() -> void:
	var folder := "/tmp/codextmp/bbk-m8/test-%d" % OS.get_process_id()
	app = APP.instantiate()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	data = app.content
	pad = app.touch
	pad.set_process(false)
	advance()
	check(not pad.exploring, "title")
	if "--touch-ui" in OS.get_cmdline_user_args():
		check(pad.enabled, "automatic test switch")
	app._new_game()
	advance()
	check(vm.request().get("kind") == "prologue" and not pad.exploring, "prologue")
	var blank := Vector2(480, 280)
	tap(blank)
	check(vm.request().get("kind", "") != "prologue", "tap prologue")
	var lines := 0
	for i in 180:
		if vm.ready():
			break
		if vm.request().get("kind") == "dialogue":
			check(not pad.exploring, "dialogue")
			tap(blank)
			lines += 1
		else:
			advance()
	check(lines > 0 and pad.exploring and vm.state.world.map_id == "2:1:2", "dialogue to meadow")
	if not pad.enabled:
		tap(pad.toggle.get_center())
	tap(pad.toggle.get_center())
	check(not pad.enabled and pad._hit(pad.primary) == pad.IDLE, "off")
	tap(pad.toggle.get_center())
	var start := loc()
	var west: Vector2 = pad.compass + Vector2.LEFT * 80
	tap(west)
	advance()
	check(loc() == start + Vector2i.LEFT, "one step")
	finger(west, true)
	advance()
	check(loc() == start + Vector2i.LEFT * 2, "second step")
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = pad.get_global_transform_with_canvas() * (pad.compass + Vector2.RIGHT * 80)
	root.push_input(drag, true)
	advance()
	advance()
	advance()
	finger(west, false)
	advance()
	check(loc() == start and pad.direction == 0, "hold, turn, release")
	tap(west)
	tap(west)
	var blocked := loc()
	check(blocked == Vector2i(17,3), "second rapid tap must move to hidden item " + str(blocked))
	tap(pad.compass + Vector2.UP * 80)
	check(loc() == blocked, "collision")
	button(KEY_E)
	check(vm.flag(1020) or not vm.ready(), "interact with hidden item")
	settle()
	advance()
	check(vm.flag(1020), "hidden loot")
	for code in [KEY_B, KEY_M, KEY_ESCAPE]:
		button(code)
		check(app.menu_open and not pad.exploring, "menu " + str(code))
		app._close_map()
		advance()
	button(KEY_T)
	check(app.weather_index == 1, "weather")
	button(KEY_F5)
	var saved: Dictionary = app.saves.load_slot(1, "fmj-chapter1-candidate", data.identity)
	check(saved.ok and saved.value.world.x == loc().x, "quick save")
	finger(pad.primary, true)
	finger(pad.primary, false, true)
	check(pad.action == pad.IDLE and vm.ready(), "cancel gesture")
	for extent in [Vector2(844, 390), Vector2(390, 844), Vector2(1024, 768)]:
		pad.layout(extent, minf(extent.x / 1120., extent.y / 720.))
		for k in pad.ACTIONS:
			var center: Vector2 = pad.primary + pad.ACTIONS[k][1]
			check(
				(
					Rect2(Vector2.ZERO, pad.size).grow(-pad.ACTIONS[k][2]).has_point(center)
					and pad._hit(center) == k
				),
				"layout " + str(k)
			)
		check(pad._hit(pad.compass) == pad.STICK, "compass")
	vm._presentation(
		{"absolute_offset": 0, "address": 0},
		"battle",
		{"random": true, "enemies": [6, 7, 8], "args": [], "loss": 0, "win": 0}
	)
	check(vm.begin_battle().ok, "encounter")
	advance()
	check(not pad.exploring, "battle hides touch")
	app._layout()
	for i in 8:
		advance()
	var foot: Vector2 = app.stage.arena.camera.unproject_position(
		app.stage.fighters["enemies:1"].position
	)
	tap(pad.make_canvas_position_local(foot) - Vector2(0, 34))
	check(app.battle_target == 1, "tap living enemy")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="):
			var dir := arg.trim_prefix("--fixture=")
			check(
				(
					dir.begins_with("/tmp/codextmp/")
					and SaveStore.new(dir).save_slot(1, app._save_snapshot()).ok
				),
				"battle fixture"
			)
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(watch)
	failures.append_array(watch.errors)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("FMJ_M8_TOUCH_PASS")
	quit(0 if failures.is_empty() else 1)
