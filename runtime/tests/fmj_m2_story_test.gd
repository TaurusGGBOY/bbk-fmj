extends SceneTree
const APP = preload("res://scenes/fmj_hd2d.tscn")
var app
var vm: ChapterSession
var data: ChapterContent
var failures: Array[String] = []
var output := ""
var seen := {}
var ops := {}


class Watch:
	extends Logger
	var errors := []

	func _log_error(
		fn: String,
		path: String,
		line: int,
		code: String,
		reason: String,
		notify: bool,
		type: int,
		backs: Array[ScriptBacktrace]
	) -> void:
		errors.append(code)


var watch := Watch.new()


func _initialize() -> void:
	OS.add_logger(watch)
	call_deferred("run")


func check(ok: bool, msg: String) -> void:
	if not ok:
		failures.append(msg)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		if (
			DisplayServer.get_name() == "headless"
			or DirAccess.make_dir_recursive_absolute(output) != OK
		):
			quit(1)
			return
	var folder := "/tmp/codextmp/bbk-m2/test-%d" % OS.get_process_id()
	app = APP.instantiate()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	app.sound.settings_path = folder.path_join("audio.cfg")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	data = app.content
	var audit := preload("res://tests/fmj_m2_audit.gd").new()
	audit.actors(data, app.stage.cast)
	audit.instructions(data)
	failures.append_array(audit.failures)
	vm.recorded.connect(_record)
	app._process(.1)
	await shoot("01-title")
	var camera: Transform3D = app.stage.field.camera.transform
	tick(29.)
	check(not camera.is_equal_approx(app.stage.field.camera.transform), "moving title camera")
	await shoot("01-title-night")
	tick(19.)
	check(app.stage.previous_map == "2:1:4", "title river")
	await shoot("01-title-river")
	tick(11.)
	await key(KEY_ENTER)
	if not app.started:
		check(false, "title keyboard")
		await finish()
		return
	tick(.01)
	check(vm.request().get("kind") == "prologue", "opening")
	await prologue()
	await opening()
	await journey()
	if failures.is_empty():
		save_and_reload()
	if failures.is_empty():
		await objects()
	if failures.is_empty():
		services()
	if failures.is_empty():
		await choices()
	if failures.is_empty():
		endings()
	if failures.is_empty():
		await extra_requests()
	if failures.is_empty():
		await cold_load()
	print("TRACE timeline ", ops.size(), " ", seen)
	check(ops.size() == 46 and seen.size() == 13 and not seen.has("scene_name"), "dispatch and modal request types")
	await finish()


func _record(row: Dictionary) -> void:
	if row.command.kind == "opcode":
		ops[row.command.opcode] = true


func tick(delta := .016) -> void:
	app._process(delta)
	if not vm.state.is_empty():
		if not vm.request().is_empty():
			seen[vm.request().kind] = true
		check(vm.runtime().error.is_empty(), vm.runtime().error)


func prologue() -> void:
	var original := str(data.instruction("1:1:1", 3).args[2]).strip_edges()
	check(vm.request().text == original and "3月28日晚" in original, "original SHOWGUT preserved")
	var prose := app.overlay.get_node("PrologueText") as RichTextLabel
	var voice: AudioStreamPlayer = app.sound.voice_player
	await create_timer(.15).timeout
	check(voice.playing and voice.get_playback_position() < 2., "narration starts from the beginning")
	var expected := original.replace(" ", "").replace("3月28日晚", "三月二十八日晚")
	var full_text := prose.get_parsed_text()
	var displayed := full_text.replace("\n", "").replace("　", "")
	check(displayed.length() == 334 and displayed == expected, "complete opening")
	check(not displayed.is_empty(), "non-empty prologue")
	check(not app.overlay.has_node("ProloguePage") and not prose.scroll_active, "single opening page")
	check(prose.get_content_width() <= prose.size.x and prose.get_content_height() <= prose.size.y,
		"opening fits without scrolling")
	check("[/color]" in prose.text, "highlighted prose")
	print("TRACE prologue chars=", displayed.length(), " lines=", prose.get_line_count(),
		" content=", Vector2(prose.get_content_width(), prose.get_content_height()), " box=", prose.size)
	await shoot("02-prologue")
	await key(KEY_SPACE)
	check(not voice.playing and vm.request().get("resource") == "5:1:2", "skip to opening movie")

	# The full text must stay on screen even without a voice stream.
	app._new_game()
	app.sound.stop_voice()
	prose = app.overlay.get_node("PrologueText") as RichTextLabel
	for seconds in [0., 16., 37., 60., 80., 97., 110., 122.]:
		app.elapsed = seconds
		tick(0.)
		await process_frame
		check(prose.get_parsed_text() == full_text and prose.is_visible_in_tree(),
			"fixed opening text at %d seconds" % seconds)
	check(vm.request().get("kind") == "prologue", "hold the last line after narration")
	tick(.25)
	check(vm.request().get("resource") == "5:1:2", "automatic opening movie")


func opening() -> void:
	var met := false
	var steps := 0
	for turn in 150:
		var kind: String = vm.request().get("kind", "")
		if vm.ready():
			break
		if kind == "dialogue":
			steps += 1
			var field = app.stage.field
			if steps == 1:
				check(field.actors.has(0), "actor")
				check(app.overlay.has_node("Dialogue/Portrait"), "opening portrait")
				await shoot("03-dialogue")
			if field.actors.has(1) and not met:
				met = true
				check(field.actors[1].resource == "3:2:2", "disciple")
				check(field.actors[1].facing == 1 and field.actors[0].facing == 3, "turn")
				await shoot("05-disciple")
		if kind == "movement" and not met and vm.request().origin_y == 6 and vm.request().x == 17:
			tick(.18)
			await shoot("04-movement")
		if kind in ["dialogue", "prologue"]:
			app._respond()
		tick(.12)
	check(
		vm.ready() and vm.state.world.map_id == "2:1:2" and vm.flag(1) and met,
		"opening progression"
	)
	print("TRACE opening ", vm.state.world, " ", seen)
	await shoot("06-meadow")


func shoot(file: String) -> void:
	if output.is_empty():
		return
	for i in 7:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(file + ".png")) == OK, file)
	print("CAPTURE ", file, " ", image.get_size())


func finish() -> void:
	check(app.stage.cast.catalog.errors.is_empty(), str(app.stage.cast.catalog.errors))
	check(app.world.diagnostics.is_empty(), str(app.world.diagnostics))
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(watch)
	failures.append_array(watch.errors)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("FMJ_STORY_PASS")
	if failures.is_empty():
		print("FMJ_MAPS_3D_PASS")
	quit(0 if failures.is_empty() else 1)


# Walk the actual collision grid, recomputing after each NPC tick. A blocked
# exit is still a valid last move (the VM checks tile events before collision).
func route(destination: Vector2i) -> Vector2i:
	var w: Dictionary = vm.state.world
	var start := Vector2i(w.x, w.y)
	var queue := [start]
	var first := {start: Vector2i.ZERO}
	var index := 0
	while index < queue.size():
		var pos: Vector2i = queue[index]
		index += 1
		for step in ChapterSession.DIRECTIONS:
			var next: Vector2i = pos + step
			if first.has(next):
				continue
			var cell := data.cell(w.map_id, next.x, next.y)
			if cell.is_empty():
				continue
			var direction: Vector2i = step if pos == start else first[pos]
			if next == destination:
				return direction
			if not cell.walkable or cell.event or not vm._object_at(next.x, next.y).is_empty():
				continue
			first[next] = direction
			queue.append(next)
	return Vector2i.ZERO


func walk(destination: Vector2i) -> void:
	var id: String = vm.state.world.map_id
	for i in 120:
		var w: Dictionary = vm.state.world
		if w.map_id != id or Vector2i(w.x, w.y) == destination:
			return
		var step := route(destination)
		if not vm.ready() or step == Vector2i.ZERO:
			check(false, "walk blocked %s %s -> %s" % [id, Vector2i(w.x, w.y), destination])
			return
		check(vm.move(step).ok, "move")
		tick(.15)
		if not vm.ready():
			settle()
			if vm.state.world.map_id != id:
				return
	check(false, "walk timeout")


func settle(stop := "") -> void:
	for i in 500:
		var kind: String = vm.request().get("kind", "")
		if not vm.runtime().error.is_empty():
			return
		if vm.ready() or (stop != "" and kind == stop):
			return
		match kind:
			"dialogue", "reward", "prologue", "battle_result":
				app._respond()
			"battle":
				if not app.world.presentation_busy():
					var options := vm.combat_actions()
					var command := {"type": "attack", "target": app.battle_target}
					# Use only skills earned on this route. Scripted loss/win fixtures stay intact.
					if options.get("flee", false):
						var lead: Dictionary = vm.runtime().combat.party[options.actor]
						if lead.hp < lead.max_hp * .5 and "4:3:1" in options.magic_ids:
							command = {"type":"magic", "magic_id":"4:3:1", "target":options.actor}
						elif "4:1:1" in options.magic_ids:
							command = {"type":"magic", "magic_id":"4:1:1", "target":app.battle_target}
					app._do_combat(command)
			"gameover", "choice", "sale", "shop":
				check(false, "unexpected " + kind)
				return
		if vm.request().get("kind") == "screen":
			tick(.02)
		tick(.34)
	check(false, "settle timeout " + vm.runtime().script)


func enter(cell: Vector2i, id: String) -> void:
	walk(cell)
	check(
		vm.ready() and vm.state.world.map_id == id and app.stage.previous_map == id,
		"expected " + id
	)
	print("TRACE enter ", vm.state.world, " ", vm.runtime().script)


func check_exit_ring(center: Vector2, cells: int) -> void:
	var field = app.stage.field
	if field.portal_groups.size() != 1 or field._portal_nodes.is_empty():
		check(false, "expected one exit marker at %s" % center)
		return
	var group: Dictionary = field.portal_groups[0]
	var midpoint := Vector2.ZERO
	for cell in group.cells:
		midpoint += Vector2(cell)
	check(group.cells.size() == cells and midpoint == center * cells, "exit footprint at %s" % center)
	check_ground_portals()


func check_ground_portals() -> void:
	var field = app.stage.field
	var marked := {}
	for i in field.portal_groups.size():
		var group: Dictionary = field.portal_groups[i]
		var ring: MeshInstance3D = field._portal_nodes[i]
		for cell in group.cells:
			check(not marked.has(cell) and field.portals[cell].map_id == group.map_id, "exit group %s" % cell)
			marked[cell] = true
		var plane := ring.mesh as PlaneMesh
		check(plane != null and not (plane is QuadMesh) and ring.is_visible_in_tree(),
			"visible ground plane at %s" % group.center)
		if not plane:
			continue
		# An XZ circle appears foreshortened in the tilted gameplay camera.
		var axes := ring.global_basis
		check(plane.orientation == PlaneMesh.FACE_Y and axes.y.normalized().is_equal_approx(Vector3.UP)
			and is_equal_approx(plane.size.x * axes.x.length(), plane.size.y * axes.z.length()),
			"horizontal circular array at %s" % group.center)
		var floor_point: Vector3 = field._foot(group.center)
		check(ring.position.is_equal_approx(floor_point + Vector3.UP * .02),
			"ground clearance at %s" % group.center)
		var mat := ring.get_active_material(0) as ShaderMaterial
		check(mat != null and mat.shader != null and "depth_draw_never" in mat.shader.code
			and "depth_test_disabled" not in mat.shader.code, "depth-tested, transparent exit")
		if vm.state.world.map_id == "2:1:1" and Vector2i(22, 8) in group.cells:
			check(group.center == Vector2(22.5, 9) and Vector2i(23, 8) in group.cells,
				"temple exit drawn on the landing in front of the two blocked door cells")
		if vm.state.world.map_id == "2:1:2" and Vector2i(4, 3) in group.cells:
			check(group.center.x >= 5. and group.center.x < 6. and Vector2i(4, 4) in group.cells,
				"bamboo exit drawn on the path beside the canopy")
	check(marked.size() == field.portals.size(), "all exit cells represented")


func journey() -> void:
	check(vm.runtime().objects.size() == 3 and app.stage.field.actors.size() == 1, "hidden boxes")
	var f = app.stage.field
	check(f.pickups.size() == 3, "three hidden pickup glints")
	for cell in [Vector2i(17, 2), Vector2i(4, 2), Vector2i(7, 9)]:
		check(f.pickups.has(cell), "hidden pickup glint %s" % cell)
	check(f.portals.has(Vector2i(19, 11)) and f.portals.has(Vector2i(19, 12)), "sanqing exit portal hints")
	check(not f.portals.has(Vector2i(4, 3)) and not f.portals.has(Vector2i(4, 4)), "locked bamboo exit has no portal hint")
	check_exit_ring(Vector2(19, 11.5), 2)
	walk(Vector2i(17, 3))
	vm.move(Vector2i.UP)
	tick(.2)
	await shoot("06a-hidden")
	check(vm.interact().ok and vm.request().get("goods") == "6:11:5", "hidden reward")
	tick(.02)
	check(app.stage.field.pickups.is_empty() and not app.stage.field._portal_root.visible, "hints hidden during reward modal")
	await shoot("06b-reward")
	settle()
	check(vm.flag(1020) and vm.state.inventory.get("6:11:5") == 1, "hidden loot")
	check(not app.stage.field.pickups.has(Vector2i(17,2)), "glint after looting")
	check(app.stage.field.pickups.size() == 2 and app.stage.field.pickups.has(Vector2i(4, 2)) and app.stage.field.pickups.has(Vector2i(7, 9)), "other hidden pickups remain")
	vm.interact()
	settle()
	check(vm.state.inventory.get("6:11:5") == 1, "no repeat loot")
	walk(Vector2i(18, 11))
	tick(.5)
	await shoot("06c-meadow-exit")
	enter(Vector2i(19, 11), "2:1:1")
	if not failures.is_empty():
		return
	check(app.stage.field.builder.gate.visible, "gate assembly")
	check(vm.ready() and is_instance_valid(app._place) and app._place.visible, "nonblocking location banner")
	await shoot("06d-west-exit")
	walk(Vector2i(21, 36))
	tick(.3)
	await shoot("07-outline")
	walk(Vector2i(22, 9))
	tick(.4)
	check_ground_portals()
	await shoot("07a-temple-threshold")
	enter(Vector2i(22, 8), "2:2:7")
	if not failures.is_empty():
		return
	check_exit_ring(Vector2(13.5, 21), 6)
	await shoot("07b-hall-exit")
	walk(Vector2i(11, 9))
	vm.move(Vector2i.UP)
	vm.interact()
	tick()
	await shoot("08-wuji")
	settle()
	check(not vm.flag(1), "master quest")
	enter(Vector2i(12, 21), "2:1:1")
	enter(Vector2i(4, 6), "2:1:2")
	if not failures.is_empty():
		return
	var unlocked = app.stage.field
	check(unlocked.portals.has(Vector2i(4, 3)) and unlocked.portals.has(Vector2i(4, 4)), "bamboo exit unlocked portal hints")
	check(unlocked.portal_groups.size() == 2, "two merged portal groups after unlocking bamboo exit")
	check_ground_portals()
	check(unlocked._portal_nodes.size() <= 4, "bounded portal ring nodes")
	check(not unlocked.pickups.has(Vector2i(17, 2)), "collected hidden pickup stays gone after re-entry")
	walk(Vector2i(7, 3))
	tick(.5)
	await shoot("08a-bamboo-exit")
	enter(Vector2i(4, 3), "2:1:3")
	if not failures.is_empty():
		return
	enter(Vector2i(5, 3), "2:1:4")
	check_ground_portals()
	var west_seals := 0
	for group in app.stage.field.portal_groups:
		if group.map_id == "2:1:5":
			west_seals += 1
			check(group.cells.size() == 5 and Vector2i(4, 7) in group.cells
					and group.center.x >= 5. and group.center.y <= 5., "bridge exit on upper bank")
	check(west_seals == 1, "no duplicate seal on the disconnected riverbank")
	walk(Vector2i(16, 5))
	tick(.4)
	await shoot("09-bridge")
	check(vm.ready() and app.map_journal.data.regions.size() >= 5, "journal")


func save_and_reload() -> void:
	var saved: Dictionary = app._save_snapshot()
	app._execute_slot(2, true)
	vm.move(Vector2i.RIGHT)
	tick(.17)
	app._execute_slot(2, false)
	compare_save(saved, "save world, journal and runtime")
	tick(.16)
	check(
		app.stage.field.actors[0].cell == Vector2(saved.world.x, saved.world.y), "loaded position"
	)
	print("TRACE slot 2 ", vm.state.world, " journal=", app.map_journal.data.regions.size())


# The following cases use the actual instructions at a chapter checkpoint.
# They are independent of the walked route, not simulated quest completions.
func checkpoint(script: String, pc: int, stop := "") -> void:
	vm.runtime().request = {}
	vm._start_script(script)
	vm._jump(pc)
	check(vm.pump().ok, "checkpoint %s/%d" % [script, pc])
	tick(.02)
	settle(stop)
	tick(.02)


func place(cell: Vector2i, direction := 2) -> void:
	var w: Dictionary = vm.state.world
	check(
		data.cell(w.map_id, cell.x, cell.y).get("walkable", false),
		"walkable %s %s" % [w.map_id, cell]
	)
	w.x = cell.x
	w.y = cell.y
	w.camera_x = cell.x - 4
	w.camera_y = cell.y - 3
	w.facing = direction
	app._refresh()
	tick(.46)


func objects() -> void:
	checkpoint("1:1:3", 114)
	check(vm.state.world.map_id == "2:3:10", "maze")
	# Two visible boxes stand over empty tile events in the reused maze.
	for sample in [[25,Vector2i(13,21),1],[26,Vector2i(13,7),2]]:
		place(sample[1],sample[2])
		var at: Vector2i = sample[1] + ChapterSession.DIRECTIONS[sample[2]]
		check(app.stage.field.actors.has(sample[0]) and not app.stage.field.pickups.has(at), "masked chest without glint")
		await shoot("10-masked-%d" % sample[0])
		check(vm.interact().ok and vm.ready() and vm.runtime().objects.has(str(sample[0])), "masked chest stays closed")
	place(Vector2i(24, 19), 3)
	check(
		app.stage.field.actors.has(28) and app.stage.field.actors[28].model.visible, "chest created"
	)
	check(app.stage.field.pickups.has(Vector2i(23,19)), "chest glint")
	# Draw both sides of the first sparkle's fade at the actual pickup.
	# The engine logger catches degenerate polygons even when the loot succeeds.
	var previous_clock: float = app.stage.clock
	for phase in [0., .0005, .001, .5, .9995]:
		app.stage.clock = (23. - 23.*.31 - 19.*.77 + phase) / .68
		app.stage.queue_redraw()
		await process_frame
	app.stage.clock = previous_clock
	await shoot("10-chest")
	check(vm.interact().ok, "open chest")
	tick()
	check(
		vm.request().get("kind") == "reward" and not app.stage.field.actors.has(28), "chest deleted"
	)
	settle()
	check(vm.flag(1112) and int(vm.state.inventory.get("6:9:14", 0)) > 0, "chest reward")
	check(not app.stage.field.pickups.has(Vector2i(23,19)), "chest glint after reward")
	await shoot("11-collected")
	checkpoint("1:1:3", 114)
	check(not app.stage.field.actors.has(28), "collected chest must not respawn")
	checkpoint("1:2:45", 183)
	check(
		vm.state.world.map_id == "2:1:23" and app.stage.field.actors[1].resource == "3:4:4", "rail"
	)
	checkpoint("1:6:1", 350)
	place(Vector2i(10, 18), 2)
	check(vm.state.world.map_id == "2:1:42" and app.stage.field.actors.size() >= 7, "town cast")
	await shoot("12-baishui")
	checkpoint("1:6:1", 428)
	check(vm.state.world.map_id == "2:1:43" and app.stage.field.actors.size() >= 3, "Fengdu cast")
	print("TRACE objects and city NPCs ", app.stage.field.actors.size())


func services() -> void:
	checkpoint("1:7:1", 368)
	check(vm.state.world.map_id == "2:2:22" and vm._trigger(45) and vm.pump().ok, "Jianye inn")
	check("住店" in vm.request().get("text", ""), "innkeeper")
	settle()
	checkpoint("1:2:1", 451)
	var lead: Dictionary = vm.state.actors["3:1:1"]
	lead.hp = 1
	check(vm._trigger(1) and vm.pump().ok, "rest")
	settle()
	check(int(lead.hp) == int(lead.max_hp), "restores health")
	checkpoint("1:2:1", 355)
	check(vm._trigger(42) and vm.pump().ok, "shop")
	settle("shop")
	check(app.overlay.has_node("ShopBrowser"), "shop UI")
	var goods: String = vm.request().goods[0]
	var before := int(vm.state.currency)
	check(vm.shop_buy(goods).ok and int(vm.state.currency) < before, "buy")
	app._respond()
	checkpoint("1:5:1", 393)
	check(vm._trigger(42) and vm.pump().ok, "pawnshop")
	settle("sale")
	before = int(vm.state.currency)
	check(
		(
			app.overlay.has_node("SaleBrowser")
			and vm.shop_sell(goods).ok
			and int(vm.state.currency) > before
		),
		"sell"
	)
	app._respond()
	checkpoint("1:3:9", 694)
	check(vm.state.party.has("3:1:2"), "join")
	checkpoint("1:3:12", 362, "dialogue")
	check(not vm.state.party.has("3:1:2"), "leave")
	app._execute_slot(2, false)
	tick()
	print("TRACE services and party")


func choices() -> void:
	checkpoint("1:6:1", 311)
	place(Vector2i(13, 12), 0)
	check(vm.interact().ok, "money bag")
	settle("choice")
	check(vm.request().get("kind") == "choice", "Jianye choice")
	if vm.request().get("kind") != "choice":
		return
	tick(.32)
	await shoot("13-jianye")
	var saved: Dictionary = app._save_snapshot()
	app._execute_slot(3, true)
	app.overlay.get_child(0).get_child(1).pressed.emit()
	settle()
	check(vm.flag(1117) and not vm.flag(1118), "return purse")
	app._execute_slot(3, false)
	compare_save(saved, "choice checkpoint")
	tick(.1)
	check(app.stage.field.actors.size() == 4, "restore actors")
	app.overlay.get_child(0).get_child(0).pressed.emit()
	settle("battle")
	tick(.1)
	check(
		vm.request().get("kind") == "battle" and app.stage.fighters.size() == 4,
		"battle actor count"
	)
	await shoot("14-battle")
	settle("gameover")
	check(vm.request().get("kind") == "gameover" and not vm.story_complete(), "loss branch")
	app._execute_slot(3, false)
	tick(.1)
	power_up()
	# Equipment caps both HP and attack at 999. With 1.3's default hit
	# rules, use 九龙道剑 to strike all three foes before their spells add up.
	vm.state.inventory["6:2:18"] = 1
	vm.state.inventory["6:7:14"] = 1
	app._respond({"choice": 0})
	settle("battle")
	# Change gear at selection time, never in the previous choice dialog.
	ward()
	check(vm.equip("6:7:14").ok, "equip Jianye group attack")
	settle("battle_result")
	check(vm.request().get("outcome") == "won", "Jianye victory")
	settle()
	check(vm.flag(1118) and vm.ready() and app.stage.fighters.is_empty(), "win and return")
	print("TRACE Jianye branches ", vm.flag(1118), " ", vm.state.world)


# Expedite the winning branch without bypassing combat actions or result handlers.
func ward() -> void:
	vm.state.inventory["6:2:18"] = 1
	check(vm.equip("6:2:18").ok, "equip for scripted victory")


func power_up() -> void:
	var actor: Dictionary = vm.state.actors["3:1:1"]
	# This fixture checks the winning story branch. Use the optional
	# boss's HP budget to outlast sleep and guard rolls. Loss is tested
	# first with the unmodified party, separately from normal playthroughs.
	actor.max_hp = 36000
	actor.hp = actor.max_hp
	actor.attack = 36000
	actor.defense = 5000
	# Equipping armor clamps stats to 999. Keep the victory fixture
	# faster than all three guards without changing the loss fixture.
	actor.speed = 99


func endings() -> void:
	for pick in 2:
		app._execute_slot(2, false)
		tick(.05)
		checkpoint("1:2:17", 322)
		place(Vector2i(16, 10), 1)
		ward()
		power_up()
		check(vm._trigger(17) and vm.pump().ok, "ending event")
		settle("choice")
		check(vm.request().get("kind") == "choice", "final choice")
		app._respond({"choice": pick})
		settle("gameover")
		check(vm.story_complete() and vm.request().text == "全剧终", "finale %d" % pick)
		print("TRACE finale ", pick, " ", vm.story_complete())


func compare_save(saved: Dictionary, label: String) -> void:
	var actual: Dictionary = app._save_snapshot()
	for key in saved:
		var before: Variant = JSON.parse_string(JSON.stringify(saved[key]))
		var after: Variant = JSON.parse_string(JSON.stringify(actual.get(key)))
		if before != after:
			print("DIFF ", key, " ", str(before).left(120), " / ", str(after).left(120))
			check(false, label + "/" + key)


func extra_requests() -> void:
	app._execute_slot(2, false)
	tick()
	checkpoint("1:0:6", 3, "choice")
	app._respond({"choice": 1})
	check(not vm.runtime().save_enabled, "disable save")
	checkpoint("1:0:6", 3, "choice")
	app._respond({"choice": 0})
	check(vm.runtime().save_enabled, "enable save")
	checkpoint("1:9:13", 1965)
	checkpoint("1:2:33", 198)
	checkpoint("1:2:52", 529)
	check("4:1:11" in vm.state.actors["3:1:1"].learned_extra_magic_ids, "magic learned")
	checkpoint("1:2:17", 322)
	checkpoint("1:2:18", 506, "movie")
	tick(1.05)
	await shoot("15-collapse")
	check(app.stage._movie_resource == "5:1:1", "collapse")
	settle()
	check(vm.state.world.map_id == "2:1:6", "return from collapse")

	checkpoint("1:14:8", 1454, "dialogue")
	await process_frame
	var body: RichTextLabel = app.overlay.get_node("Dialogue/Text")
	# The original prefix is now drawn in a separate nameplate. Verify
	# every character, and keep the complete panel on screen after reveal.
	var speaker: Label = app.overlay.get_node("Dialogue/DialogueSpeaker")
	var original: String = vm.request().text
	check(original.length() == 182 and speaker.text + ":" + body.text == original, "long dialogue")
	await create_timer(.2).timeout
	var panel := body.get_parent() as Panel
	check(body.get_content_height() <= body.size.y, "long dialogue text clipped")
	check(panel.get_rect().end.y <= 687. and panel.position.y >= 0., "dialogue moved offscreen")


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func cold_load() -> void:
	var store: SaveStore = app.saves
	var replay: String = app.replay_directory
	var settings: String = app.sound.settings_path
	var saved: Dictionary = store.load_slot(2, "fmj-chapter1-candidate", data.identity).value
	await app.sound.drain()
	app.queue_free()
	await process_frame
	app = APP.instantiate()
	app.saves = store
	app.replay_directory = replay
	app.sound.settings_path = settings
	root.add_child(app)
	vm = app.session
	data = app.content
	await process_frame
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(app.overlay.has_node("SaveBrowser"), "continue from title")
	if not failures.is_empty():
		return
	await key(KEY_DOWN)
	await shoot("16-slots")
	app.set_process(false)
	await key(KEY_ENTER)
	check(app.started, "load second slot via keyboard")
	if not app.started:
		return
	compare_save(saved, "cold restore")
	tick(.37)
	check(app.stage.previous_map == "2:1:4", "restore MAP")
	print("TRACE cold restore ", vm.state.world)
	# A valid first step after this save can roll a battle. Isolate only the
	# four gait samples, after the unmodified cold-load comparison above.
	var hero = app.stage.field.actors[0]
	vm.trainer.no_encounters = true
	for facing in 4:
		var before: Vector2 = hero.cell
		vm.move(ChapterSession.DIRECTIONS[facing])
		tick(.04)
		check(hero.facing == facing, "direction %d" % facing)
		if facing == 1:
			check(hero.cell.x > before.x and hero.cell.x < before.x + 1., "walk interpolation")
			await shoot("17-east")
		tick(.15)
	vm.trainer.erase("no_encounters")
	tick(.4)
	var breath: float = hero.figure.breath
	tick(.12)
	check(not is_equal_approx(breath,hero.figure.breath) and absf(hero.figure.breath) <= .005,
		"idle breathing")
	check(hero.figure.position == Vector3.ZERO and hero.body.basis.is_conformal(), "idle support")
