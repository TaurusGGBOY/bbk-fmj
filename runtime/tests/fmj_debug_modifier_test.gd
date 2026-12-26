extends "res://tests/fmj_m3_combat_test.gd"
## Exercise the lazy overlay, including destruction with the preview still open.
const Modifier = preload("res://view/fmj_debug_modifier.gd")
var debug: Modifier


func toggle() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F10
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await process_frame


func run() -> void:
	await process_frame
	app = APP.instantiate()
	app.replay_directory = "/tmp/codextmp/fmj-debug-%d" % OS.get_process_id()
	app.saves = SaveStore.new(app.replay_directory.path_join("unused"))
	root.add_child(app)
	app.set_process(false)
	debug = app.get_node("DebugModifier")
	check(debug.layer == 80 and not debug.visible and not debug.tabs, "lazy F10")
	var story = app.session
	var slots = app.saves
	var shot := debug._parse_shot("--debug-shot-battle=2:3:1:3:3:11,3:3:43:C:/out.png")
	check(shot.enemies == [11, 43] and shot.path == "C:/out.png", "qualified IDs")
	check(debug._parse_shot("--debug-shot-map=2:1:2::/tmp/out.png").weather == "", "default")
	check(debug._parse_shot("--debug-shot-map=2:1:2:rain:/tmp/out.png").weather == "rain", "rain")
	for arg in ["--debug-modifier", "--debug-shot-map=2:4:1::out.png",
			"--debug-shot-battle=2:1:1:11,99:out.png", "--debug-shot-map=2:1:1:typo:out.png"]:
		check(debug._parse_shot(arg).is_empty(), "rejected " + arg)
	await toggle()
	check(debug.visible and not app.can_process() and debug.can_process(), "modal")
	check(debug.maps.item_count == 83 and debug.tabs.get_tab_count() == 3, "map list")
	check(debug._parse_enemies("2, 4,63") == [2, 4, 63], "short IDs")
	check(debug._parse_enemies("1,2,3,4").is_empty(), "formation limit")
	await toggle()
	check(not debug.visible and app.can_process(), "resume")
	await toggle()
	assets()
	check(debug._teleport("2:1:2", "rain"), "title teleport")
	vm = app.session
	check(app.stage.field.rain != null and vm.ready(), "rain active")
	check(not app.saves.save_slot(1, {}).ok and app.saves != slots, "save isolation")
	for id in app.content.maps:
		vm.state.world.map_id = id
		check(debug._place_lead(vm), "safe tile " + id)
	for gut in Modifier.CHECKPOINTS:
		var id: String = Modifier.CHECKPOINTS[gut]
		check(debug._teleport(id, "", gut), "jump " + gut)
		check(vm.state.world.map_id == id and vm.runtime().script == gut, "GUT " + gut)
		check(vm.ready() and vm._object_at(vm.state.world.x, vm.state.world.y).is_empty(), "ready " + gut)
	await toggle()
	debug._restore()
	check(app.session == story and app.saves == slots and story.state.is_empty(), "title restore")
	app._new_game()
	var before = story.snapshot()
	await toggle()
	debug._teleport("2:1:1", "night")
	vm = app.session
	check(app.stage.field.godrays.visible, "night shafts")
	debug.hooks.set_debug_godrays.button_pressed = false
	check(not app.stage.field.godrays.visible, "shafts off")
	debug.hooks.set_debug_pbr.button_pressed = true
	var floor_mat: ShaderMaterial = app.stage.field.builder._material("Floor_stone_floor")
	check(floor_mat.get_shader_parameter("use_pbr") and floor_mat.get_shader_parameter("debug_pbr"), "field PBR")
	check(debug._fight(shot.enemies, true), "battle")
	check(not app.stage.arena.godrays.visible, "battle inherits shaft switch")
	debug.hooks.set_debug_godrays.button_pressed = true
	check(app.stage.arena.godrays.visible and app.stage.field.godrays.visible, "shafts on")
	var arena_mat: ShaderMaterial = app.stage.arena.floor_mesh.material_override
	check(arena_mat.get_shader_parameter("debug_pbr"), "battle inherits inspection")
	debug.hooks.set_debug_pbr.button_pressed = false
	check(not arena_mat.get_shader_parameter("debug_pbr") and not floor_mat.get_shader_parameter("debug_pbr"), "inspection off")
	arena_mat = null
	floor_mat = null
	check(app.stage.fighters.size() == 5 and app.stage.arena.camera.current, "formation")
	for actor in vm.runtime().combat.party:
		check(actor.level == 30, "Lv30")
	app.stage.advance(.6, 0.)
	app._refresh()
	await toggle()
	debug._modify("goods")
	debug._modify("magic")
	var combat: Dictionary = vm.runtime().combat
	check(combat.inventory.size() == 216 and combat.inventory["6:7:9"] == 1, "all items")
	check(vm._combat_driver()._known_magics(combat.party[0]).size() == 107, "all spells")
	combat.party[0].hp = 1
	combat.party[0].mp = 0
	debug._modify("heal")
	check(combat.party[0].hp == combat.party[0].max_hp and combat.party[0].mp == combat.party[0].max_mp, "refill")
	debug.lock.button_pressed = true
	var driver = vm._combat_driver()
	var restored = driver.restore(combat)
	if not restored.ok:
		print("restore error ", restored.error, " prior ", errors)
		quit(1)
		return
	driver._change(driver._state.party[0], -65535, -1, "test")
	check(driver._state.party[0].hp == combat.party[0].hp and driver._state.party[0].mp == combat.party[0].mp - 1, "HP lock")
	debug._win()
	check(vm.request().get("outcome") == "won", "victory")
	for i in 60:
		app._process(.06)
	check(not app.stage.presentation_busy(), "settled")
	app._respond()
	check(vm.ready(), "return from battle")
	await toggle()
	debug._restore()
	check(app.session == story and app.saves == slots and story.snapshot() == before, "story restore")
	check(debug._prepare_shot(debug._parse_shot("--debug-shot-map=2:1:45:coast:out.png")), "map capture")
	check(not app.hud.visible and not app.notice.visible and not app._place.visible, "no HUD")
	check(debug._prepare_shot(shot) and not app.overlay.visible, "battle capture")
	check(app.stage.fighters.size() == 5 and not app.stage.presentation_busy(), "capture pose")
	await toggle()
	assets()
	await live_trainer()
	await app.sound.drain()
	var dir: String = app.replay_directory
	var replay: String = app.log_file.get_path()
	app.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(replay)
	DirAccess.remove_absolute(dir)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "orphan nodes %d" % orphans)
	OS.remove_logger(watch)
	errors.append_array(watch.errors)
	for error in errors:
		push_error(error)
	print("FMJ_DEBUG_MODIFIER_PASS" if errors.is_empty() else "FMJ_DEBUG_MODIFIER_FAIL", " orphans=", orphans)
	quit(0 if errors.is_empty() else 1)


func shot_trainer(label: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trainer-shots=") and DisplayServer.get_name() != "headless":
			var folder := arg.trim_prefix("--trainer-shots=")
			DirAccess.make_dir_recursive_absolute(folder)
			for i in 4:
				await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "save trainer shot " + label)


func live_trainer() -> void:
	# Close from previous sandbox and restore story, then start a real live game.
	if debug.visible:
		await toggle()
	debug._restore()
	app._new_game()
	var live_vm: ChapterSession = app.session
	var live_saves: SaveStore = app.saves
	live_vm.start_new(20261225)
	live_vm.state.world.map_id = "2:1:2"
	live_vm.state.world.x = 6
	live_vm.state.world.y = 6
	live_vm.state.party = ["3:1:1", "3:1:2"]
	for id in live_vm.state.party:
		live_vm.state.actors[id] = app.content.actors[id].duplicate(true)
	live_vm.state.inventory = {"6:8:1": 2, "6:9:1": 1}
	live_vm.state.currency = 100
	live_vm.runtime().request = {}
	live_vm.runtime().active = false
	live_vm.runtime().save_enabled = true
	live_vm.runtime().encounter = [6, 7, 8, 0, 0, 0, 0, 0]
	app.started = true
	app._refresh()
	await toggle()
	debug.tabs.current_tab = 0
	await shot_trainer("01-trainer-tab0")
	debug.tabs.current_tab = 1
	await shot_trainer("02-trainer-tab1")
	debug.tabs.current_tab = 0
	# Live edits keep the same session and SaveStore (no sandbox!).
	debug._modify("money_add")
	check(app.session == live_vm and app.saves == live_saves and int(live_vm.state.currency) == 10100, "live money +10000")
	debug._modify("money_max")
	check(int(live_vm.state.currency) == 99999, "live money max")
	debug._modify("level_up")
	check(int(live_vm.state.actors["3:1:1"].level) == 2 and int(live_vm.state.actors["3:1:2"].level) == 5, "live level up")
	debug._level_spin.value = 15
	debug._apply_target_level()
	check(int(live_vm.state.actors["3:1:1"].level) == 15 and int(live_vm.state.actors["3:1:2"].level) == 15, "live set level 15")
	var atk_before := int(live_vm.state.actors["3:1:1"].attack)
	debug._stat_target.select(0)
	debug._boost_stat("attack", 20)
	check(int(live_vm.state.actors["3:1:1"].attack) == atk_before + 20, "live stat boost +20")
	# Enable all switches + multipliers + speed, test close applies speed & open resets to 1.0
	for key in ["lock_hp", "lock_mp", "one_hit_kill", "immune_status", "always_flee", "infinite_items", "always_drop", "no_encounters"]:
		debug._switch_controls[key].button_pressed = true
	debug._on_mult_selected("damage_mult", 2)
	debug._on_mult_selected("defense_mult", 2)
	debug._on_mult_selected("exp_mult", 3)
	debug._on_mult_selected("money_mult", 3)
	debug._on_speed_selected(2)
	check(Engine.time_scale == 1.0, "time_scale stays 1.0 while panel open")
	await toggle()
	check(is_equal_approx(Engine.time_scale, 2.0), "time_scale applies on close")
	# Verify no_encounters skips random encounter roll
	var rng_before := str(live_vm.state.rng.state)
	live_vm._try_encounter()
	check(str(live_vm.state.rng.state) == rng_before and live_vm.request().is_empty(), "no_encounters skips roll")
	# Verify combat hooks directly via driver
	live_vm._presentation({"absolute_offset": 0, "address": 0}, "battle",
		{"random": true, "enemies": [6], "args": [], "loss": 0, "win": 0})
	check(live_vm.begin_battle().ok, "live battle begins")
	var drv = live_vm._combat_driver()
	var cstate: Dictionary = live_vm.runtime().combat
	check(drv.restore(cstate).ok, "driver restore")
	# infinite items
	check(drv._take_one("6:9:1") and int(drv._state.inventory["6:9:1"]) == 1, "infinite_items keeps qty")
	# immune status
	drv._state.party[0].status.clear()
	drv._apply_status(drv._state.party[0], 15, 5, false)
	check(drv._state.party[0].status.is_empty(), "immune_status blocks ailments")
	# lock hp & lock mp
	drv._state.party[0].mp = 0
	var hp0 := int(drv._state.party[0].hp)
	drv._change(drv._state.party[0], -500, -10, "physical")
	check(int(drv._state.party[0].hp) == hp0 and int(drv._state.party[0].mp) == 0, "lock_hp & lock_mp")
	check("4:1:1" in drv.available_actions(0).magic_ids or drv._known_magics(drv._state.party[0]).is_empty(), "lock_mp allows magic at 0 MP")
	# always flee in random fight
	drv._execute(drv._state.party[0], {"type": "flee"})
	check(drv._state.outcome == "fled", "always_flee succeeds in random battle")
	# test defense_mult & damage_mult (disable lock_hp & one_hit_kill temporarily)
	live_vm.trainer["lock_hp"] = false
	live_vm.trainer["one_hit_kill"] = false
	live_vm.trainer["damage_mult"] = 1.0
	live_vm.trainer["defense_mult"] = 1.0
	drv.restore(cstate)
	var base_ehp := int(drv._state.enemies[0].hp)
	drv._change(drv._state.enemies[0], -10, 0, "physical")
	var base_edmg := base_ehp - int(drv._state.enemies[0].hp)
	live_vm.trainer["damage_mult"] = 5.0
	drv.restore(cstate)
	drv._change(drv._state.enemies[0], -10, 0, "physical")
	var mult_edmg := base_ehp - int(drv._state.enemies[0].hp)
	check(mult_edmg >= base_edmg * 4 or int(drv._state.enemies[0].hp) == 0, "damage_mult amplifies dmg")
	# defense_mult
	live_vm.trainer["defense_mult"] = 5.0
	drv.restore(cstate)
	var p_hp := int(drv._state.party[0].hp)
	drv._change(drv._state.party[0], -50, 0, "physical")
	check(p_hp - int(drv._state.party[0].hp) == 10, "defense_mult divides dmg")
	# one_hit_kill & always_drop & exp_mult & money_mult
	live_vm.trainer["one_hit_kill"] = true
	live_vm.trainer["always_drop"] = true
	live_vm.trainer["exp_mult"] = 10.0
	live_vm.trainer["money_mult"] = 10.0
	drv.restore(cstate)
	drv._change(drv._state.enemies[0], -1, 0, "physical")
	check(int(drv._state.enemies[0].hp) == 0, "one_hit_kill kills enemy")
	drv._state.enemies[0].drop_goods_raw = [9, 1, 1]
	drv._state.drops.clear()
	drv._roll_drop(drv._state.enemies[0])
	check(int(drv._state.drops.get("6:9:1", 0)) == 1, "always_drop guarantees drop")
	var raw_exp := int(drv._state.enemies[0].get("reward_exp", 0))
	var raw_money := int(drv._state.enemies[0].get("reward_money", 0))
	drv._finish("won")
	check(int(drv._state.rewards.experience) == raw_exp * 10 and int(drv._state.rewards.money) == raw_money * 10, "exp_mult & money_mult scale rewards")
	# Verify live save & reload passes _validate_snapshot and trainer is transient (not saved)
	live_vm.runtime().request = {}
	live_vm.runtime().combat = {}
	live_vm.runtime().active = false
	var snap: Dictionary = live_vm.snapshot()
	check(not snap.has("trainer"), "trainer excluded from save snapshot")
	var save_res: Dictionary = live_saves.save_slot(1, snap)
	check(save_res.ok, "live save after trainer edits succeeds")
	var load_res: Dictionary = live_saves.load_slot(1, live_vm.content.pack_id if "pack_id" in live_vm.content else "fmj-chapter1-candidate", live_vm.content.identity)
	check(load_res.ok and live_vm.restore_snapshot(load_res.value).ok, "live reload validates cleanly")
	# Clean reset restores time_scale = 1.0
	await toggle()
	debug._reset_trainer()
	check(Engine.time_scale == 1.0 and not bool(live_vm.trainer.get("no_encounters", false)), "reset clears switches & speed")
	await toggle()
	check(Engine.time_scale == 1.0, "time_scale stays 1.0 after reset")


func assets() -> void:
	debug.tabs.current_tab = 2
	var buttons := debug.tabs.get_tab_control(2).find_children("*", "OptionButton", true, false)
	check(buttons.size() == 5 and buttons[4].item_count > 0, "asset selectors")
	check(buttons[1].item_count == FMJHeroAnim.sheet_names().size(), "all sheets")
	check(buttons[3].item_count == app.stage.cast.portraits.roster.size(), "portrait roster")
	buttons[1].item_selected.emit(0)
	debug._step(-1)
	check(debug.frame == debug.frames - 1 and not debug.play.button_pressed, "step back")
	debug._step(1)
	debug.play.button_pressed = true
	debug.slow.button_pressed = true
	debug._process(4.1 / debug.fps)
	check(debug.frame == 1, "slow motion")
	buttons[2].item_selected.emit(0)
	check(debug.atlas != null and debug.frame == 0, "FX")
	buttons[3].item_selected.emit(0)
	check(debug.atlas == null and debug.preview.texture != null, "portrait")
	var row := buttons[4].get_parent()
	row.get_child(2).pressed.emit()
	check(debug.audio.playing, "preview BGM")
	row.get_child(3).pressed.emit()
	check(not debug.audio.playing and debug.audio.stream == null, "stop BGM")
