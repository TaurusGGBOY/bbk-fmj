extends SceneTree
## Verify desktop-only polish: no touch UI, smooth NPC glide, grounded hero feet.
var failed := false


func check(ok: bool, msg: String) -> void:
	if not ok:
		push_error("M9_FAIL: " + msg)
		failed = true


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var app = preload("res://scenes/fmj_hd2d.tscn").instantiate()
	app.replay_directory = "/tmp/codextmp/fmj-m9"
	root.add_child(app)
	await process_frame

	# Desktop stays clear of touch actions until a real touch or explicit opt-in.
	check("touch" in app and app.touch.is_inside_tree(), "touch-capable desktop")
	check(not app.touch.visible and not app.touch.enabled, "inactive desktop controls")
	check(app.touch.mouse_filter == Control.MOUSE_FILTER_IGNORE, "desktop touch layer blocks clicks")


	# 2. Smooth NPC glide across consecutive 0.50s patrol ticks at NPC_WALK_SPEED = 2.02
	var puppet := FMJPuppet.new()
	puppet.cell = Vector2(5.0, 5.0)
	var half_moved := 0
	var walking := false
	for i in 15:
		walking = puppet.travel(Vector2(6.0, 5.0), 1.0 / 60.0, false, FMJPuppet.NPC_WALK_SPEED, 0.12)
		if puppet.cell.x > 5.0 and puppet.cell.x < 6.0:
			half_moved += 1
	check(walking, "NPC should remain in walking state mid-tile")
	check(half_moved == 15, "NPC must glide smoothly every frame instead of snapping (got %d)" % half_moved)
	check(puppet.cell.x > 5.45 and puppet.cell.x < 5.56, "NPC mid-stride position mismatch: %f" % puppet.cell.x)
	# Continue across tick boundary to verify continuity
	for i in 16:
		walking = puppet.travel(Vector2(6.0, 5.0), 1.0 / 60.0, false, FMJPuppet.NPC_WALK_SPEED, 0.12)
	check(puppet.cell.distance_to(Vector2(6.0, 5.0)) < 0.01, "NPC should finish tile cleanly after 0.5s")
	check(walking, "NPC walk grace should bridge consecutive patrol ticks")
	# A command and the idle timer can both tick before the renderer samples.
	# Queue two corners. Cutting straight to the latest VM tile crosses a wall.
	var path := [Vector2(6, 5), Vector2(7, 5), Vector2(8, 5), Vector2(8, 6), Vector2(8, 7), Vector2(7, 7)]
	for i in range(1, path.size()):
		puppet.patrol_step(path[i - 1], path[i])
	var distance := 0.
	var largest := 0.
	for frame in 155:
		var prev := puppet.cell
		puppet.travel(path.back(), 1. / 60., false, FMJPuppet.NPC_WALK_SPEED, .12)
		var shift := prev.distance_to(puppet.cell)
		largest = maxf(largest, shift)
		distance += shift
		check(shift <= 2.02 / 60. + .00001, "patrol jumped")
		check(puppet.cell.y == 5. or puppet.cell.x == 8. or puppet.cell.y == 7., "cut corner")
	check(puppet.cell == path.back() and distance > 4.95, "patrol did not complete")
	var prev := puppet.cell
	puppet.travel(Vector2(13, 7), .35, false, FMJPuppet.NPC_WALK_SPEED)
	check(prev.distance_to(puppet.cell) < .17, "stall teleport")
	puppet.travel(Vector2(13, 7), .016, true, FMJPuppet.NPC_WALK_SPEED)
	check(prev.distance_to(puppet.cell) < .31, "script transition teleport")
	print("PATROL path=",distance," max_step=", largest)
	puppet.free()

	# 3. Grounded hero east/west idle boot baselines at bottom row (resolution-independent)
	for file in ["hero_east_1.png", "hero_west_1.png"]:
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/chapter1/native/" + file))
		check(img != null, "Missing " + file)
		if img == null:
			continue
		var s := float(img.get_width()) / 32.0
		var bot := img.get_height() - 1
		var row_left := 0
		var row_right := 0
		for x in range(roundi(8.0 * s), roundi(15.0 * s)):
			if img.get_pixel(x, bot).a >= 0.5:
				row_left += 1
		for x in range(roundi(15.0 * s), roundi(22.0 * s)):
			if img.get_pixel(x, bot).a >= 0.5:
				row_right += 1
		var need := roundi(5.0 * s)
		check(row_left >= need and row_right >= need, "%s boots must both touch y=%d (L=%d R=%d need=%d)" % [file, bot, row_left, row_right, need])

	await app.sound.drain()
	app.queue_free()
	await process_frame
	if not failed:
		print("FMJ_M9_DESKTOP_PASS")
		quit(0)
	else:
		quit(1)
