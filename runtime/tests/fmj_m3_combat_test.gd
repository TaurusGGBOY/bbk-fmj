extends SceneTree

const BattleAudit = preload("res://tests/fmj_battle_audit.gd")
const Arena = preload("res://view/fmj_arena.gd")
const Cast = preload("res://view/fmj_cast.gd")
const FX = preload("res://view/fmj_combat_fx.gd")
var data := ChapterContent.new()
var errors: Array[String] = []
var output := ""
var cast: Cast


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
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		errors.append(label)


func run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output = OS.get_cmdline_user_args()[0]
		if (
			DisplayServer.get_name() == "headless"
			or DirAccess.make_dir_recursive_absolute(output) != OK
		):
			quit(1)
			return
	check(data.load_file("res://data/game/classic.json").ok, "content")
	cast = Cast.new(Cast.Catalog.new(data.data), data.actors)
	if not movie_only:
		await stages()
		spells()
		catalog_actions()
		source_rules()
		recorded_battles()
		physical_targets()
	await battles()
	check(cast.catalog.errors.is_empty(), str(cast.catalog.errors))
	OS.remove_logger(watch)
	errors.append_array(watch.errors)
	for error in errors:
		push_error(error)
	var label := "FMJ_M3_MOVIE" if movie_only else "FMJ_M3_COMBAT"
	print(label + ("_PASS" if errors.is_empty() else "_FAIL"))
	quit(0 if errors.is_empty() else 1)


func shoot(key: String) -> void:
	if output.is_empty() or movie_only:
		return
	for i in 5:
		await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(key + ".png")) == OK, key)
	print("CAPTURE ", key)


func stages() -> void:
	var counts := {}
	var props := 0
	for id in data.maps:
		var arena := Arena.new()
		root.add_child(arena)
		arena.prepare(cast.catalog, id)
		counts[arena.biome] = counts.get(arena.biome, 0) + 1
		for box in arena.bounds:
			props += 1
			var area := Rect2(
				Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)
			)
			check(not area.intersects(Arena.CLEAR), "scenery on stage " + id)
		for child in arena.find_children("*", "Node3D", true, false):
			check(
				child.transform.is_finite() and child.transform.basis.determinant() > 0.,
				"bad transform " + id
			)
		for n in range(1, 4):
			for side in ["party", "enemies"]:
				for slot in n:
					var foot := Arena.spot(side, slot, n)
					var deck := arena.floor_mesh.get_aabb()
					check(
						(
							absf(foot.y) < .001
							and absf(foot.z) < deck.size.z * .5
							and absf(foot.x) < deck.size.x * .5
						),
						"ground " + id
					)
					for x in [-.87, 0., .87]:
						for y in [.02, .74, 1.53]:
							var sample := foot + arena.camera.basis * Vector3(x, y, 0)
							for box in arena.bounds:
								if box.end.z < sample.z:
									continue
								if box.intersects_segment(arena.camera.position, sample) != null:
									errors.append("occluded " + id)
		arena.free()
	print("STAGES ", counts, " props=", props, " issues=", errors.size())
	check(counts.size() == 7 and data.maps.size() == 83, "all stages")


func flying_sword() -> void:
	var n := FX.Timing.FLYING_SWORD
	check(is_equal_approx(FX.Timing.cast_time(n),.8),"sword release")
	check(is_equal_approx(FX.Timing.impact(n),1.72),"sword hit")
	var expected := [0,2,4,6,8,10,12,14,16,18,20,22,24,26,28,30,32,34,36,38,40,42,44,46,48,49,50,52]
	var lengths := [1,2,2,2,2,2,2,2,2,2,2,3,3,4,5,6,6,5,4,4,6,7,7,7,5,4,1,0]
	var frame := 0
	for tick in 57:
		if frame+1 < expected.size() and expected[frame+1] <= tick:
			frame += 1
		var t := (tick+.25)/57.
		var row := FX.Timing.display(n,t)
		var swords := FX.flying_swords(t)
		check(row[0]==expected[frame] and swords.size()==lengths[frame],"sword refresh "+str(tick))
		check(swords==FX.flying_swords((tick+.75)/57.),"sword hold "+str(tick))
		for j in swords.size():
			var i: int = row[-1-j]
			var pose := swords[j]
			if i < 9:
				check(Vector2(pose.x,pose.y).is_equal_approx(Vector2(-.73,.73)),"windup near caster")
				check(is_equal_approx(pose.z,-PI*.5+i*PI*.25),"sword turn")
			else:
				check(is_equal_approx(pose.z,-PI*.25),"blade points down-right")
	# Follow the same lane even when a new blade joins during the burst.
	for pair in [[20,30,2],[26,36,0],[30,40,2],[38,46,3]]:
		var a := FX.flying_swords((pair[0]+.5)/57.)
		var b := FX.flying_swords((pair[1]+.5)/57.)
		var dx := b[pair[2]]-a[0]
		check(dx.x > 1.4 and is_equal_approx(dx.x,-dx.y),"sword burst "+str(pair))
	var tail := FX.flying_swords(51.5/57.)[0]
	check(tail.x > 1. and tail.y < -1.,"blade passes target")
	check(FX.flying_swords(52./57.).is_empty(),"final clear before hit")


# Sample the actual vertices before GPU submission, even in the headless runner.
class MirrorProbe:
	extends FX
	var bounds := AABB()
	var vertices := 0

	func _vertex(p: Vector3, _c: Color) -> void:
		bounds = bounds.expand(p) if vertices else AABB(p,Vector3.ZERO)
		vertices += 1
		super._vertex(p,_c)

	func pose(style_name: String, n: int, id: String, t: float, side: float) -> AABB:
		vertices = 0
		bounds = AABB()
		begin(Basis.IDENTITY)
		action(style_name,Vector3.LEFT*side,[Vector3.RIGHT*side],t,"magic",n,id)
		finish()
		return bounds


func mirrored_effects() -> void:
	var probe := MirrorProbe.new()
	root.add_child(probe)
	var pairs := 0
	for id: String in data.magics:
		var m: Dictionary = data.magics[id]
		var n: int = m.animation_index
		var style := FX.school(m)
		for tick in int(FX.Timing.TIMING[n][1]):
			var t := (tick+.5)/float(FX.Timing.TIMING[n][1])
			var left := probe.pose(style,n,id,t,1.)
			var count := probe.vertices
			var right := probe.pose(style,n,id,t,-1.)
			# Both callers translate the same 1.3 trajectory. Flip the stage once.
			var expected := left.get_center() + Vector3.LEFT*2. if count else Vector3.ZERO
			check(count == probe.vertices and left.size.is_equal_approx(right.size)
				and expected.is_equal_approx(right.get_center()), "direction " + id + " " + str(tick))
			pairs += 1
		if n in [10,17,18,21]:
			var start := probe.pose(style,n,id,.01,1.).get_center()
			var end := probe.pose(style,n,id,.99,1.).get_center()
			if FMJFlipbookFx.has(n):
				check(probe.flips._used > 0, "sword sweep flipbook "+id)
			else:
				check(end.x > start.x and end.y >= start.y-.001,"sword sweep "+id)
	# Symmetry alone cannot catch two reversed slashes or a rise drawn as a fall.
	# Compare rendered bounds during the actual stroke, before tails and sparks.
	for row in [
		["4:1:2",0,10,1,1], ["4:1:4",0,10,1,1], ["4:1:6",0,16,0,1],
		["4:1:15",0,5,-1,1], ["4:1:17",0,6,0,-1], ["4:1:18",0,7,-1,1],
		["4:1:21",0,7,0,1], ["4:1:54",0,11,0,-1], ["4:1:55",1,13,-1,-1],
		["4:1:57",19,25,0,-1]
	]:
		var id: String = row[0]
		var n: int = data.magics[id].animation_index
		var ticks: float = FX.Timing.TIMING[n][1]
		var style := FX.school(data.magics[id])
		var start := probe.pose(style,n,id,(row[1]+.5)/ticks,1.).get_center()
		var end := probe.pose(style,n,id,(row[2]+.5)/ticks,1.).get_center()
		var motion := end-start
		if FMJFlipbookFx.has(n):
			check(probe.flips._used > 0, "stroke flipbook "+id)
		else:
			check(motion.y*row[4]>.3 and (motion.x*row[3]>.3 if row[3] else absf(motion.x)<.1),
				"stroke direction "+id+" "+str(motion))
	print("MIRROR spells=",data.magics.size()," tick_pairs=",pairs)
	probe.free()


func spells() -> void:
	flying_sword()
	mirrored_effects()
	check(is_equal_approx(FX.Timing.impact(4,"4:1:8"),1.46),"seal impact")
	check(FX.Timing.hd_impact(243) >= 1.25 and FX.Timing.hd_impact(29) >= 0.95,"hd extended fx windows")
	# P5 anchors at 24 fps. A shared index must not retime an enemy or a different spell.
	for row in [["4:1:77", 53, 15, 64, 1.34], ["4:2:5", 5, 12, 23, .68]]:
		var id: String = row[0]
		var n: int = row[1]
		check(data.magics[id].animation_index == n, id + " shared index")
		check(is_equal_approx(FX.Timing.cast_time(n,id), row[2]/24.), id + " first effect")
		check(is_equal_approx(FX.Timing.impact(n,id), row[3]/24.), id + " modifier")
		check(is_equal_approx(FX.Timing.impact(n),row[4]), id + " other casts")
	check(is_equal_approx(FX.Timing.impact(4),.73),"unchanged shared timing")
	check(is_equal_approx(FX.Timing.impact(1,"4:4:1"),1.415),"revive impact")
	check(is_equal_approx(FX.Timing.impact(1,"4:3:4"),1.41),"independent heal")
	check(FX.Timing.spell_key({"side":"enemies","command":"magic","resource_id":"4:1:8"})=="","enemy timing")
	var fx := FX.new()
	root.add_child(fx)
	var classes := {}
	var animations := {}
	for id in data.magics:
		var m: Dictionary = data.magics[id]
		var style := FX.style({"command": "magic", "resource_id": id}, data)
		check(FX.TONES.has(style), id)
		classes[style] = 1 + classes.get(style, 0)
		var targets := [Vector3.RIGHT]
		if m.target_all:
			targets.append_array([Vector3.BACK, Vector3.FORWARD])
		var n := FX.Timing.index({"command":"magic","resource_id":id},data)
		animations[n] = true
		check(n == int(m.animation_index) and FX.Timing.TIMING.has(n),"animation " + id)
		for u in [.05,.34,.75,.97]:
			fx.begin(Basis.IDENTITY)
			fx.action(style, Vector3.LEFT, targets, u, "magic", n, id)
			fx.finish()
			var active := FX.Timing.sample(n,u).y > 0
			var is_flip := FMJFlipbookFx.has(n)
			var drawn: bool = BattleAudit.effect_drawn(fx.flips, n, u) if is_flip else (fx.mesh.get_surface_count() > 0)
			check((drawn if is_flip else drawn == active) and fx.get_aabb().is_finite(), "geometry " + id)
	check(animations.size()==63 and FX.Timing.TIMING.size()==68,"effect coverage")
	check(data.magics["4:1:1"].animation_index == 2 and FX.Timing.TIMING[2] == [49,57,7,40],"flying sword")
	for n in FX.Timing.TIMING:
		var row: Array = FX.Timing.TIMING[n]
		var peak := 0
		for tick in row[1]:
			var beat := FX.Timing.sample(n,(tick+.5)/row[1])
			peak = maxi(peak,beat.y)
			check(beat.y>=0 and beat.x>=beat.y-1 and beat.z==row[3],"clock "+str(n))
			var gap: bool = (n==2 and tick>=52) or (n==4 and tick>=16) \
				or (n==28 and tick>=8 and tick<13) or (n==47 and tick<19) \
				or (n==202 and ((tick>=18 and tick<25) or tick>=37)) \
				or (n==204 and ((tick>=6 and tick<13) or tick>=25))
			check((beat.y==0)==gap,"blank tick "+str(n))
		check(peak==row[2],"peak "+str(n))
	for n in [37,42]:
		check(FX.Timing.sample(n,28.5/33.).x==0 and FX.Timing.sample(n,29.5/33.).x==1,"pose hold")
	for id in ["6:8:1","6:8:9"]:
		var index := FX.Timing.index({"command":"throw","resource_id":id},data)
		check(index == (3 if id=="6:8:1" else 242),"throw animation "+id+" "+str(index))
	print("MAGICS ", data.magics.size(), " ", classes)
	check(data.magics.size() == 107, "magic count")
	fx.free()


const APP = preload("res://scenes/fmj_hd2d.tscn")
var app
var vm: ChapterSession
var seen := {}
var recorded := 0
var movie := false
var movie_only := "movie" in OS.get_cmdline_user_args()
var turns := 0


func tick(delta := .04) -> void:
	app._process(delta)


func fixture(id: String, count := 3, seed_value := 32419) -> void:
	app.started = true
	app.menu_open = false
	app.token = ""
	vm.start_new(seed_value)
	var rt := vm.runtime()
	rt.request = {}
	rt.active = false
	rt.objects.clear()
	vm.state.party.clear()
	vm.state.world.map_id = id
	vm.state.world.x = 6
	vm.state.world.y = 6
	vm.state.inventory = {"6:8:1": 3, "6:9:17": 3, "6:7:2": 1}
	for i in count:
		var who := "3:1:%d" % (i + 1)
		vm.state.party.append(who)
		vm.state.actors[who] = data.actors[who].duplicate(true)
	app.battle_target = 0


func fight(enemies: Array) -> void:
	vm._presentation(
		{"absolute_offset": 0, "address": 0},
		"battle",
		{"random": true, "enemies": enemies, "args": [], "loss": 0, "win": 0}
	)
	check(vm.begin_battle().ok, "begin fight")
	tick(.001)
	for i in 14:
		tick()
	check(app.overlay.has_node("BattleCommands"), "commands")
	check(app.stage.fighters.size() == enemies.size() + vm.state.party.size(), "formation")
	check(not app.stage.field.visible and app.stage.arena.camera.current, "independent camera")


func issue(cmd: Dictionary) -> void:
	check(not app.stage.presentation_busy(), "input ready")
	# Compare the presented result with a separate, unmodified driver restored
	# from the same pre-command snapshot, including RNG state and inventory.
	var reference := vm._combat_driver()
	check(reference.restore(vm.runtime().combat).ok, "baseline restore")
	var input := cmd.duplicate(true)
	input.token = vm.request().token
	var expected: Dictionary = reference.action(input)
	if not expected.ok:
		check(false, str(expected.error))
		return
	app._do_combat(cmd)
	turns += 1
	check(vm.runtime().combat == expected.snapshot, "presentation changed resolution " + str(turns))
	tick(.001)


func film() -> void:
	if not movie:
		return
	await process_frame
	recorded += 1


func pause_for(count: int) -> void:
	for i in count:
		tick()
		await film()


func framing() -> void:
	var cam: Camera3D = app.stage.arena.camera
	var rect := root.get_visible_rect()
	for actor in app.stage.fighters.values():
		var sprite: Sprite3D = actor.body
		check(
			sprite.global_transform.is_finite() and sprite.global_basis.determinant() > 0.,
			"sprite transform"
		)
		if app.stage._escape > 0. or sprite.modulate.a < .01:
			continue
		var art_k: String = actor.art_key if (not actor.art_key.is_empty() and app.stage._art.has(actor.art_key)) else actor.frame_key
		var used: Rect2i = app.stage._art[art_k]
		var extent := Vector2(used.size) * sprite.pixel_size
		for corner in [Vector2(-.5, 0.), Vector2(.5, 0.), Vector2(-.5, 1.), Vector2(.5, 1.)]:
			var at: Vector2 = corner * extent
			var pixel := cam.unproject_position(sprite.to_global(Vector3(at.x, at.y, 0.)))
			if not rect.has_point(pixel):
				check(
					false,
					"out of frame " + str(pixel) + " " + str(rect) + " " + str(actor.resource)
				)
				return


func play() -> void:
	for i in 600:
		if not app.stage.presentation_busy():
			tick(.01)
			return
		tick()
		await film()
		framing()
		var a: Dictionary = app.stage._active_action.get("action", {})
		if a.is_empty() or a.side != "party":
			continue
		var age: float = app.stage._action_age
		var key: String = a.command if a.resource_id == "" else a.resource_id
		var idx_n := FX.Timing.index(a,data)
		var sp_k := FX.Timing.spell_key(a)
		var sample_age: float = (FX.Timing.hd_cast_time(idx_n,sp_k) if FMJFlipbookFx.has(idx_n) else FX.Timing.cast_time(idx_n,sp_k)) + .04 if a.command in ["magic","throw","item"] else float(app.stage.STEP) * 4.
		if age < sample_age or seen.has(key):
			continue
		seen[key] = true
		var name: String = (
			{
				"attack": "09-slash",
				"4:1:27": "10-thunder",
				"4:1:1": "11-sword",
				"6:8:1": "12-dart",
				"6:9:17": "13-medicine",
				"defend": "14-guard",
				"4:1:22": "15-fire",
				"4:3:1": "16-heal",
				"4:1:51": "24-ice",
				"4:1:31": "25-wind",
				"4:1:30": "26-stone",
				"4:3:8": "27-water",
				"4:1:37": "28-poison",
				"4:1:70": "29-dream",
				"4:1:8": "30-seal",
				"4:1:36": "31-spirit",
				"4:2:1": "32-ward"
			}
			. get(key, "")
		)
		if name != "":
			await shoot(name)
	check(false, "presentation timeout")


func events(kind: String, reason := "") -> Array:
	return vm.runtime().battle_log.filter(
		func(e): return e.type == kind and (reason == "" or e.get("reason") == reason)
	)


func stage_examples() -> void:
	for pair in [
		["2:1:1", "01-court"],
		["2:1:3", "02-grove"],
		["2:1:4", "03-bridge"],
		["2:1:39", "04-jianye"],
		["2:1:7", "05-grave"],
		["2:3:1", "06-cave"],
		["2:2:6", "07-hall"],
		["2:1:43", "08-rain"]
	]:
		fixture(pair[0])
		fight([6, 7, 8])
		app._target(1)
		tick()
		check(app.stage.target == 1, "target")
		await shoot(pair[1])


func showcase() -> void:
	# This demonstration needs three visible hits after 1.3 guard rolls.
	fixture("2:1:3" if movie_only else "2:1:1", 3, 300000000)
	var lead: Dictionary = vm.state.actors["3:1:1"]
	lead.learned_extra_magic_ids = ["4:1:27", "4:1:1", "4:1:22"]
	lead.hp = 87
	lead.mp = 72
	fight([6, 7, 8])
	app._target(1)
	movie = movie_only
	await pause_for(25)
	issue({"type": "attack", "target": 1})
	await pause_for(7)
	issue({"type": "defend"})
	app._target(2)
	await pause_for(7)
	issue({"type": "throw", "goods_id": "6:8:1", "target": 2})
	await play()
	check(
		not events("defend").is_empty() and not events("vitals", "throw").is_empty(),
		"defend and throw"
	)
	check(vm.state.inventory["6:8:1"] == 2, "consume dart")
	await pause_for(19)
	issue({"type": "magic", "magic_id": "4:1:27", "target": 0})
	await pause_for(7)
	issue({"type": "item", "goods_id": "6:9:17", "target": 0})
	await pause_for(7)
	issue({"type": "defend"})
	await play()
	await pause_for(44)
	movie = false
	check(
		vm.runtime().combat.outcome == "won" and events("vitals", "magic").size() == 3,
		"thunder victory"
	)
	check(not events("vitals", "physical").is_empty(), "physical")
	check(not events("vitals", "medicine").is_empty(), "medicine")
	check(not events("vitals", "magic_cost").is_empty(), "cost")
	print("OUTCOME ", vm.runtime().combat.outcome, " dmg ", events("vitals", "physical").size())
	print(
		"SHOWCASE magic hits=",
		events("vitals", "magic").size(),
		" frames=",
		recorded,
		" log=",
		events("action").size()
	)
	if movie_only:
		return
	for spell in ["4:1:1", "4:1:22", "4:3:1"]:
		fixture("2:1:3", 1, 1024300000)
		lead = vm.state.actors["3:1:1"]
		lead.learned_extra_magic_ids = [spell]
		lead.hp = 99
		fight([6, 7, 8])
		issue({"type": "magic", "magic_id": spell, "target": 0})
		await play()
		print(
			"SPELL ",
			spell,
			" hits=",
			events("vitals", "magic").size(),
			" heal=",
			events("vitals", "restore").size(),
			" result=",
			vm.runtime().combat.outcome,
			" rewards=",
			vm.runtime().combat.rewards
		)
		if spell == "4:1:1":
			check(events("vitals", "magic").size() == 1, "single target")
		if spell == "4:3:1":
			check(events("vitals", "restore").size() == 1, "heal")
		if spell == "4:1:22":
			check(events("vitals", "magic").size() == 3, "all targets")
			check(
				vm.runtime().combat.outcome == "won" and not events("level_up").is_empty(), "level"
			)
			check(not vm.runtime().combat.rewards.goods.is_empty(), "loot")
			check(
				(
					app.overlay.has_node("BattleResult/Rewards")
					and "飞剑斩" in app.overlay.get_node("BattleResult/Rewards").text
				),
				"learn"
			)
			await shoot("17-victory")
			app._respond()
			tick()
			check(vm.ready() and not app.stage.arena and app.stage.field.visible, "return")


func growth_results() -> void:
	# Settle all three party members together. Use actual equipped values,
	# including a permanent bonus absent from the growth tables.
	fixture("2:3:1")
	var party := []
	for id in vm.state.party:
		var actor: Dictionary = vm.state.actors[id]
		actor.experience = actor.next_level_exp
		actor.attack += 7
		actor.hp -= 35
		actor.mp -= 28
		party.append(actor)
	# BV1cD4y1w7vQ P1 02:59.75, before victory recovery and level-up.
	party[0].merge({"level": 2, "hp": 33, "max_hp": 160, "mp": 78, "max_mp": 110,
		"experience": 2, "next_level_exp": 40}, true)
	var driver := vm._combat_driver()
	check(driver.begin(party, [data.actors["3:3:10"]], 1).ok, "growth party")
	driver._finish("won")
	var rt := vm.runtime()
	rt.combat = driver.snapshot()
	rt.battle_log = driver._events.duplicate(true)
	var result := {"outcome": "won", "rewards": rt.combat.rewards}
	app._clear_overlay()
	app._settlement(result)
	var grid := app.overlay.get_node_or_null("BattleResult/Growth") as Control
	check(grid != null and events("level_up").size() == 3, "party growth table")
	if grid:
		for i in party.size():
			for stat in ["max_hp", "max_mp", "attack", "defense", "speed", "lingli", "luck"]:
				var old := grid.get_node_or_null("%s_before_%d" % [stat, i]) as Label
				var now := grid.get_node_or_null("%s_after_%d" % [stat, i]) as Label
				var before_text := str(int(party[i][stat]))
				var after_text := str(int(rt.combat.party[i][stat]))
				if stat in ["max_hp", "max_mp"]:
					var meter: String = stat.trim_prefix("max_")
					before_text = "%d/%s" % [party[i][meter], before_text]
					after_text = "%d/%s" % [rt.combat.party[i][meter], after_text]
				check(old != null and old.text == before_text, "before " + stat)
				check(now != null and now.text == after_text, "after " + stat)
		var occupied: Array[Rect2] = []
		for child in grid.get_children():
			if child is Label:
				var rect := Rect2(child.position, child.get_combined_minimum_size())
				check(Rect2(Vector2.ZERO, grid.size).encloses(rect), "growth label " + child.text)
				for other in occupied:
					check(not rect.intersects(other), "overlapping growth label " + child.text)
				occupied.append(rect)
	# 1.4.7 recorded maxima only. Current values must not be guessed.
	for event in events("level_up"):
		for meter in ["hp", "mp"]:
			event.stats_before.erase(meter)
			event.stats_after.erase(meter)
	app._clear_overlay()
	app._settlement(result)
	check(app.overlay.get_node("BattleResult/Growth/max_hp_before_0").text == "160", "legacy maximum")
	# Old result saves have the level but neither snapshot.
	for event in events("level_up"):
		event.erase("stats_before")
		event.erase("stats_after")
	app._clear_overlay()
	app._settlement(result)
	check(not app.overlay.has_node("BattleResult/Growth"), "no invented legacy growth values")
	check("柳清风" in app.overlay.get_node("BattleResult/Rewards").text, "legacy level text")
	rt.battle_log.clear()
	app._clear_overlay()
	app._settlement(result)
	check(not app.overlay.has_node("BattleResult/Growth"), "no growth without level-up")
	for collected in [{}, {"6:9:1": 1}]:
		app._clear_overlay()
		var capped := result.duplicate(true)
		capped.rewards.goods = collected
		capped.unclaimed_goods = {"6:9:2": 1, "6:9:3": 2}
		app._settlement(capped)
		var text: String = app.overlay.get_node("BattleResult/Rewards").text
		check("背包已满，3 件未入袋" in text, "display skipped loot")
		check(("获得" in text) == not collected.is_empty(), "only show received drops")
	app._clear_overlay()


func other_schools() -> void:
	for spell in [
		"4:1:51", "4:1:31", "4:1:30", "4:3:8", "4:1:37", "4:1:70", "4:1:8", "4:1:36", "4:2:1"
	]:
		fixture("2:1:4" if spell == "4:3:8" else "2:3:1", 1, 1024300000)
		var lead: Dictionary = vm.state.actors["3:1:1"]
		lead.learned_extra_magic_ids = [spell]
		lead.hp = 74
		fight([6, 7, 8])
		issue(
			{
				"type": "magic",
				"magic_id": spell,
				"target": 1 if int(data.magics[spell].type) == 1 else 0
			}
		)
		await play()
		check(seen.has(spell), "effect not reached " + spell)
	var rendered := {}
	for key in seen:
		if key in data.magics:
			rendered[FX.school(data.magics[key])] = true
		elif key == "6:8:1":
			rendered["dart"] = true
	check(rendered.size() == FX.TONES.size(), "all effect classes on stage")


func story_event() -> void:
	fixture("2:3:1")
	vm._start_script("1:2:18")
	vm._jump(346)
	check(vm.pump().ok, "ENTERFIGHT")
	for i in 17:
		tick()
	check(
		vm.runtime().combat.phase == "event" and vm.request().kind == "dialogue", "guardian event"
	)
	check("护剑神" in vm.request().text and app.overlay.has_node("Dialogue"), "guardian dialogue")
	await shoot("18-guardian")
	for i in 10:
		if vm.request().kind != "dialogue":
			break
		app._respond()
		tick()
	check(vm.runtime().combat.phase == "select" and vm.request().kind == "battle", "callback")


func conditions() -> void:
	fixture("2:1:7")
	vm.state.actors["3:1:1"].status = {"poison": 2, "seal": 2}
	vm.state.actors["3:1:2"].status = {"confusion": 2}
	vm.state.actors["3:1:3"].status = {"sleep": 2}
	fight([1, 2, 4])
	check(vm.combat_actions().magic_ids.is_empty(), "sealed")
	await shoot("19-status")
	for i in 3:
		issue({"type": "attack", "target": 0})
	await play()
	check(
		(
			events("sleep").size() == 1
			and events("vitals", "poison").size() == 1
			and events("vitals", "confusion").size() == 1
		),
		"ailments"
	)
	fixture("2:1:4", 1)
	fight([1])
	for i in 12:
		issue({"type": "flee"})
		await play()
		if vm.ready():
			break
	check(vm.ready() and vm.runtime().combat.is_empty(), "automatic return from escape")
	var attempts := events("flee")
	check(not attempts.is_empty() and attempts.back().success, "escape")
	check(not app.overlay.has_node("BattleResult"), "no extra escape confirmation")
	await shoot("20-escape")
	fixture("2:1:43", 1)
	vm.state.actors["3:1:1"].hp = 1
	fight([45])
	for i in 6:
		issue({"type": "attack", "target": 0})
		await play()
		if vm.runtime().combat.phase == "finished":
			break
	check(vm.runtime().combat.outcome == "lost", "lost")
	await shoot("21-defeat")
	app._respond()
	tick()
	check(vm.request().get("kind") == "gameover" and not vm.story_complete(), "gameover")


# Compare a fresh session to records before indexing or runtime adjustments.
# Replaying the same driver on both sides cannot catch changed input values.
func source_rules() -> void:
	var session := ChapterSession.new(data)
	var count := 0
	for original in data.data.goods:
		var live: Dictionary = data.goods[original.id]
		for key in ["buy_price", "sell_price"]:
			check(live[key] == original[key], original.id + " " + key)
	for original in data.data.actors:
		if int(original.type) != 3:
			continue
		session.start_new(32419)
		var rt := session.runtime()
		rt.request = {}
		rt.active = false
		rt.objects.clear()
		session.state.party = ["3:1:1"]
		session.state.actors["3:1:1"] = data.actors["3:1:1"].duplicate(true)
		session._presentation({"absolute_offset":0, "address":0}, "battle",
			{"random":true, "enemies":[int(original.index)], "args":[], "loss":0, "win":0})
		var started := session.begin_battle()
		check(started.ok, "start " + original.id)
		if not started.ok:
			continue
		var foe: Dictionary = rt.combat.enemies[0]
		for key in ["id", "hp", "max_hp", "mp", "max_mp", "attack", "defense", "lingli",
				"speed", "luck", "reward_exp", "reward_money", "drop_goods_raw", "carry_goods_raw"]:
			var expected = original[key]
			if expected is Array:
				# The snapshot stores integer arrays, JSON loads numbers as floats.
				expected = expected.map(func(v): return int(v))
			check(foe[key] == expected, original.id + " " + key)
		check(not rt.combat.options.has("balance_version"), "legacy rules in " + original.id)
		count += 1
		if original.id != "3:3:1":
			continue
		var purse := int(session.state.currency)
		var exp_before := int(session.state.actors["3:1:1"].get("experience", 0))
		for turn in 30:
			var request := session.request()
			if request.kind != "battle":
				break
			var result := session.combat_action({"type":"attack", "target":0, "token":request.token})
			check(result.ok, "opening fight")
			if not result.ok:
				break
		var reward: Dictionary = session.request().get("rewards", {})
		check(reward.get("experience") == 3 and reward.get("money") == 4, "P1 01:25 payout")
		check(session.state.currency == purse + 4, "money credited")
		check(session.state.actors["3:1:1"].experience == exp_before + 3, "experience credited")
		print("OPENING ", reward)
	check(count == 63 and data.data.goods.size() == 216, "source rule coverage")
	print("SOURCE enemies=", count, " goods=", data.data.goods.size())


# Use the earlier recording's starting stats, but settle using the supplied
# 1.3 instructions. The first lamp now awards both levels in the same win.
func recorded_battles() -> void:
	var session := ChapterSession.new(data)
	var hero: Dictionary = data.actors["3:1:1"].duplicate(true)
	hero.merge({"level": 2, "max_hp": 160, "hp": 160, "max_mp": 110, "mp": 110,
		"attack": 146, "defense": 35, "speed": 34, "lingli": 26, "luck": 24,
		"experience": 2, "next_level_exp": 40, "magic_learn_count": 2}, true)
	var beast: Dictionary = data.actors["3:3:10"]
	var combat := session._combat_driver()
	var samples := 0
	for spell in ["4:1:1", "4:1:8"]:
		var caster := hero.duplicate(true)
		if spell == "4:1:8":
			caster.level = 6
			caster.lingli = 27
		# $3eca9: at 26/27 versus 14 spirit the base becomes 87/162.
		# P1 fixed damage only describes a battle saved before this update.
		var base := 87 if spell == "4:1:1" else 162
		var old_amount := 75 if spell == "4:1:1" else 150
		var cost := 8 if spell == "4:1:1" else 13
		var hits := 0
		var legacy_hits := 0
		for seed_value in range(1, 9):
			check(combat.begin([caster], [beast], seed_value).ok, "lamp fight")
			var old: Dictionary = combat.snapshot()
			old.erase("physical_rules")
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var amount := base + (((rng.randi() & 65535) % base) >> 4)
			var command := {"type":"magic", "target":0, "magic_id":spell}
			var result: Dictionary = combat.action(command)
			check(result.ok, "lamp cast " + spell)
			if not result.ok:
				continue
			for event in result.events:
				if event.type != "vitals":
					continue
				if event.side == "party" and event.reason == "magic_cost":
					check(event.mp_delta == -cost, "lamp cost " + spell)
				if event.side == "enemies" and event.reason == "magic":
					hits += 1
					check(event.hp_delta == -amount, "lamp damage " + spell + " " + str(event.hp_delta))
			check(combat.restore(old).ok, "old lamp fight")
			var legacy: Dictionary = combat.action(command)
			check(legacy.ok, "old lamp cast " + spell)
			for event in legacy.events:
				if event.get("reason") == "magic" and event.side == "enemies":
					legacy_hits += 1
					check(event.hp_delta == -old_amount, "old lamp damage " + spell)
		check(hits > 0 and legacy_hits == hits, "lamp hit count " + spell)
		samples += hits
	# Exercise the real reward path, keeping gear and permanent stat bonuses.
	# Isolate it from choices in combat by settling each fixture as a win.
	for seed_value in range(1, 17):
		check(combat.begin([hero], [beast], seed_value).ok, "lamp start")
		combat._finish("won")
		var after: Dictionary = combat.snapshot().party[0]
		check([after.level, after.experience, after.attack, after.defense,
			after.speed, after.lingli, after.luck] == [4, 92, 155, 40, 35, 26, 25],
			"lamp growth " + str(seed_value))
		var bonus := int(after.max_hp) - 180
		check(bonus in [0, 1, 2] and after.max_mp == 130 + bonus, "shared growth roll")
		check("4:1:8" in combat._known_magics(after), "talisman learned on crossing both levels")
		check(combat.begin([after], [data.actors["3:3:2"], data.actors["3:3:4"]], seed_value).ok, "next fight")
		combat._finish("won")
		var next: Dictionary = combat.snapshot().party[0]
		check([next.level, next.experience, next.max_hp, next.max_mp, next.attack] == [4, 97, after.max_hp, after.max_mp, 155], "5 XP follow-up")
		check("4:1:8" in combat._known_magics(next), "missing talisman")
	print("1.3 lamp hits=", samples, " two-win sequences=16")


func physical_targets() -> void:
	var session := ChapterSession.new(data)
	var driver := session._combat_driver()
	driver.configure(session._combat_catalog())
	var foes := [data.actors["3:3:1"],data.actors["3:3:2"],data.actors["3:3:3"]]
	for weapon in ["6:7:1","6:7:14","6:7:23"]:
		var fighter: Dictionary = data.actors["3:1:3" if weapon == "6:7:23" else "3:1:1"].duplicate(true)
		if weapon != "6:7:1":
			var equipment: Dictionary = driver.equip_actor(fighter,{weapon:1},weapon)
			check(equipment.ok, "equip "+weapon)
			if not equipment.ok:
				continue
			fighter = equipment.actor
		fighter.speed = 99
		for slot in 3:
			check(driver.begin([fighter],foes,12345).ok,"physical fixture")
			var result: Dictionary = driver.action({"type":"attack","target":slot})
			var struck := []
			for e in result.events:
				if e.get("side") == "enemies" and (e.get("reason") == "physical" or e.type == "miss"):
					struck.append(int(e.actor))
			check(struck == ([slot] if weapon == "6:7:1" else [0,1,2]),weapon+" targets "+str(struck))
			print("PHYSICAL ",weapon," chosen=",slot," resolved=",struck)


func catalog_actions() -> void:
	# Isolate costs, knockouts and reservations between entries. Only this
	# fixture grants every spell and starts the second actor unconscious.
	var session := ChapterSession.new(data)
	var driver := session._combat_driver()
	var bag := {}
	for id in data.goods:
		bag[id] = 1
	var catalog := session._combat_catalog()
	driver.configure(catalog, {"inventory": bag, "random_fight": true})
	var hero: Dictionary = data.actors["3:1:1"].duplicate(true)
	hero.learned_extra_magic_ids = data.magics.keys()
	hero.max_mp = 999
	hero.mp = 999
	hero.speed = 99
	hero.hp = 67
	var ally: Dictionary = data.actors["3:1:2"].duplicate(true)
	ally.hp = 0
	var party := [hero, ally]
	var foes := [data.actors["3:3:1"]]
	check(driver.begin(party, foes, 12345).ok, "catalog setup")
	var choices: Dictionary = driver.available_actions()
	var commands := {}
	for id in data.magics:
		check(id in choices.magic_ids, "unselectable " + id)
		commands[id] = {
			"type": "magic", "magic_id": id, "target": 1 if int(data.magics[id].type) == 4 else 0
		}
	var gear := 0
	var restricted := 0
	var other := 0
	for id in data.goods:
		var g: Dictionary = data.goods[id]
		var kind := int(g.type)
		if kind <= 7:
			var allowed := false
			for i in 3:
				var eligible := (int(g.enable_mask_raw) & (1 << i)) != 0
				var eq: Dictionary = driver.equip_actor(data.actors["3:1:%d" % (i + 1)], bag, id)
				check(eq.ok == eligible, "gear mask " + id + str(i))
				allowed = allowed or eligible
			if allowed:
				gear += 1
			else:
				restricted += 1
		var usable := kind >= 7 and kind <= 12
		check((id in choices.goods_ids) == usable, "goods eligibility " + id)
		if usable:
			commands[id] = {
				"type": "throw" if kind <= 8 else "item",
				"goods_id": id,
				"target": 1 if kind == 10 else 0
			}
		elif kind > 12:
			other += 1
	var total := 0
	for id in commands:
		check(driver.begin(party, foes, 12345).ok, "begin " + id)
		var r: Dictionary = driver.action(commands[id])
		var ok: bool = r.ok and r.events.any(func(e): return e.get("resource_id") == id)
		if id in data.goods:
			ok = ok and r.events.any(func(e): return e.type == "item_consumed" and e.goods_id == id)
		check(ok, "action " + id + " " + r.get("error", ""))
		total += int(ok)
	var spells_by_chain: Dictionary = catalog.magic_chains_by_id
	var levels: Dictionary = catalog.levelup_chains_by_id
	check(levels.size() == 3 and spells_by_chain.size() == 26, "chains")
	for chain in spells_by_chain.values():
		check(
			chain.count == chain.magic_ids.size() and data.magics.has_all(chain.magic_ids),
			"spell references"
		)
	for chain in levels.values():
		check(chain.count == chain.levels.size() and not chain.levels.is_empty(), "levels")
	check(data.goods.size() == 216 and total == 221, "battle catalog")
	print(
		"CATALOG spells=",
		choices.magic_ids.size(),
		" usable=",
		choices.goods_ids.size(),
		" commands=",
		total,
		" gear=",
		gear,
		" restricted=",
		restricted,
		" other=",
		other,
		" chains=",
		levels.size(),
		"/",
		spells_by_chain.size()
	)


func press_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key,true)


func commands_ui() -> void:
	var icons := preload("res://src/chapter1/chapter_item_icons.gd")
	for entry in data.goods.values():
		check(icons.texture(int(entry.type), false, entry.name) != null, entry.name)
	check(icons.texture(0, true) != null, "magic icon")
	fixture("2:1:2", 2)
	fight([1, 2])
	var key := InputEventKey.new()
	key.pressed = true
	for code in [KEY_R, KEY_Q]:
		key.keycode = code
		app._unhandled_key_input(key)
		check(app.stage.target == (1 if code == KEY_R else 0), "lock target")
	var baseline: Dictionary = vm.runtime().combat.duplicate(true)
	press_key(KEY_LEFT)
	check(app._command_index == 1,"left to spells")
	press_key(KEY_DOWN)
	check(app._command_index == 6 and app.stage.target == 0,"down to options")
	press_key(KEY_ENTER)
	check(app._battle_options and app._command_index == 7,"open options")
	press_key(KEY_ESCAPE)
	check(not app._battle_options and app._command_index == 0,"restore attack after options")
	press_key(KEY_UP)
	check(app._command_index == 0,"up to attack")
	root.gui_release_focus()
	press_key(KEY_RIGHT)
	check(app._command_index == 9 and app.overlay.get_node("BattleCommands/Coop").has_focus(),
		"right focuses cooperation with two living party members")
	press_key(KEY_ENTER)
	check(app.overlay.has_node("BattleSelection") and app.overlay.get_node("BattleSelection").aiming,
		"cooperative attack requires a target against two enemies")
	press_key(KEY_ESCAPE)
	check(app._command_index == 0 and vm.runtime().combat == baseline,"cancel cooperation to attack")
	press_key(KEY_DOWN)
	press_key(KEY_ENTER)
	check(app._battle_options and app._command_index == 7,"recover after focus loss")
	press_key(KEY_DOWN)
	check(app._command_index == 2,"down to items")
	press_key(KEY_ENTER)
	check(app.overlay.has_node("BattleSelection"),"enter item panel")
	if app.overlay.has_node("BattleSelection"):
		var picker = app.overlay.get_node("BattleSelection")
		check(picker.list.get_child(0).has_focus(),"item list initial focus")
		press_key(KEY_DOWN)
		check(picker.list.get_child(1).has_focus(),"next item")
		press_key(KEY_ENTER)
		check(picker.aiming and not picker.book.visible and root.gui_get_focus_owner()==picker.send,"item target")
		press_key(KEY_ESCAPE)
		check(picker.list.get_child(1).has_focus(),"retain item")
		press_key(KEY_ESCAPE)
		check(app._battle_options and app._command_index == 2,"return to items in options")
		press_key(KEY_ESCAPE)
		check(not app._battle_options and app._command_index == 0,"back to attack after items")
	check(vm.runtime().combat == baseline,"arrows must not spend a turn")
	for kind in ["magic", "item"]:
		app._combat_list(kind)
		check(app.overlay.has_node("BattleSelection") and not app.overlay.get_node("BattleSelection").rows.is_empty(), kind)
		await shoot("33-spells" if kind == "magic" else "34-items")
		app._close_inventory()
	app._gear()
	check(app.overlay.has_node("InventoryBrowser"), "gear picker")
	await shoot("23-gear")
	check(vm.equip("6:7:2", 4, 0).ok, "select sword")
	app._close_inventory()
	check(
		vm.runtime().combat.party[0].equipment_ids[4] == "6:7:2" and vm.combat_actions().actor == 0,
		"equip without spending turn"
	)


	await picker_ui()


func picker_ui() -> void:
	fixture("2:1:3",3)
	vm.state.actors["3:1:1"].learned_extra_magic_ids = ["4:1:1","4:1:27","4:4:1"]
	vm.state.actors["3:1:3"].hp = 0
	fight([6,7,8])
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	app._combat_list("magic")
	var panel = app.overlay.get_node("BattleSelection")
	var spells: Array = panel.rows
	for id in ["4:3:1","4:4:1","4:1:1"]:
		panel.list.get_child(spells.find(id)).grab_focus()
		press_key(KEY_ENTER)
		check(panel.aiming and panel.row==spells.find(id),"enter aiming "+id)
		if id == "4:3:1":
			check(panel.eligible==[0,1] and panel.marked("party",0),"heal living allies")
			press_key(KEY_DOWN)
			check(panel.marked("party",1) and not panel.marked("enemies",1),"heal other ally")
		if id == "4:4:1":
			check(panel.eligible==[2] and panel.marked("party",2),"revive only down")
		if id == "4:1:1":
			press_key(KEY_UP)
			check(panel.slot==2 and panel.marked("enemies",2) and not panel.marked("enemies",1),"wrap single target")
			var click := InputEventMouseButton.new()
			click.position = app.stage._plate("enemies:1").get_center()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			root.push_input(click,true)
			click.pressed = false
			root.push_input(click,true)
			check(panel.slot==1 and panel.marked("enemies",1),"click actor directly")
			check(before == vm.runtime().combat,"browsing spent turn")
			press_key(KEY_ENTER)
			var pending: Array = vm.runtime().combat.pending
			check(pending.size()==1 and pending[0].magic_id == id and pending[0].target==1,"confirm displayed single target")
			break
		press_key(KEY_ESCAPE)
		check(not panel.aiming and panel.row == spells.find(id) and vm.runtime().combat==before,"cancel restores "+id)

	fixture("2:1:3",3)
	vm.state.actors["3:1:1"].learned_extra_magic_ids = ["4:1:27"]
	fight([6,7,8])
	app._combat_list("magic")
	panel = app.overlay.get_node("BattleSelection")
	panel.list.get_child(panel.rows.find("4:1:27")).grab_focus()
	check(panel.group and panel.eligible == [0,1,2],"all living enemies")
	press_key(KEY_ENTER)
	var queued: Array = vm.runtime().combat.pending
	check(queued.size()==1 and queued[0].magic_id=="4:1:27","group action without target prompt")


func phoenix() -> void:
	fixture("2:1:46")
	# This late story event needs the party to survive two rounds of defence.
	# Use the level table rather than the opening party's level 1/4/9 stats.
	for id in vm.state.party:
		var member: Dictionary = vm.state.actors[id]
		var row: Dictionary = data.data.levelup_chains_by_id[member.level_chain].levels[39]
		for stat in ["level", "hp", "max_hp", "mp", "max_mp", "attack", "defense",
				"speed", "luck", "lingli", "next_level_exp", "magic_learn_count"]:
			member[stat] = int(row[stat])
	vm._start_script("1:14:8")
	vm._jump(1848)
	check(vm.pump().ok, "phoenix")
	for i in 17:
		tick()
	check(
		vm.request().get("kind") == "dialogue" and "骗人" in vm.request().get("text", ""), "event 30"
	)
	app._respond()
	tick()
	if vm.runtime().get("combat", {}).get("phase") != "select":
		check(false, "resume 30 " + str(vm.request()).left(180))
		return
	for i in 3:
		issue({"type": "defend"})
	check(app.stage.presentation_busy() and not app.overlay.has_node("Dialogue"), "hold dialogue")
	await play()
	check(
		(
			vm.runtime().combat.phase == "event"
			and "听我说" in vm.request().get("text", "")
			and app.overlay.has_node("Dialogue")
		),
		"event 31 " + str(vm.request()).left(180)
	)
	await shoot("22-phoenix")
	app._respond()
	tick()
	check("骗人" in vm.request().get("text", ""), "event 31 reply")
	app._respond()
	tick()
	check(vm.runtime().combat.phase == "select", "resume 31")
	for i in 3:
		if vm.runtime().combat.phase == "select":
			issue({"type": "defend"})
	await play()
	if vm.runtime().combat.get("phase") != "event" or "无机" not in vm.request().get("text", ""):
		check(false, "event 32 " + str(vm.request()).left(140))
		return
	app._respond()
	tick()
	check(vm.runtime().combat.phase == "select", "resume 32")


func battles() -> void:
	app = APP.instantiate()
	var folder := "/tmp/codextmp/bbk-m3/check-%d" % OS.get_process_id()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	if not movie_only:
		await stage_examples()
	await showcase()
	if not movie_only:
		growth_results()
		await story_event()
		await conditions()
		await commands_ui()
		await phoenix()
		await other_schools()
		fixture("2:1:3")
		fight([6,7,8])
		var audit := BattleAudit.new()
		await audit.run(app,output)
		errors.append_array(audit.errors)
	print("BATTLES checked commands=", turns, " captures=", seen)
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
