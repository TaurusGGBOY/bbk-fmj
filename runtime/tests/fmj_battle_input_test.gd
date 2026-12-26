extends SceneTree
## Exercise the real viewport and GUI. Only the initial encounters are fixtures.
const APP = preload("res://scenes/fmj_hd2d.tscn")
const Picker = preload("res://view/fmj_battle_selection.gd")
var app
var vm: ChapterSession
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, why: String) -> void:
	if not value:
		failed = true
		push_error(why)


func encounter(enemies: Array, count := 1, down := -1, mp := 100, sword := false, effects := false,
		status := {}, accessory := "") -> void:
	app.started = true
	app.menu_open = false
	app._battle_options = false
	app._command_index = 0
	app.token = ""
	app.battle_target = 0
	vm.start_new(32419)
	var rt := vm.runtime()
	rt.request = {}
	rt.active = false
	rt.objects.clear()
	vm.state.world.map_id = "2:1:2"
	vm.state.world.x = 6
	vm.state.world.y = 6
	vm.state.party.clear()
	vm.state.inventory = {"6:8:1":3,"6:9:17":3}
	for i in count:
		var id := "3:1:%d" % (i+1)
		vm.state.party.append(id)
		var actor: Dictionary = app.content.actors[id].duplicate(true)
		if i == 0:
			actor.level = 2
			actor.mp = mp
			actor.status = status.duplicate()
			if count > 1:
				actor.learned_extra_magic_ids = ["4:1:27","4:4:1"]
		if i == down:
			actor.hp = 0
		if i == 1 and effects:
			actor.status = {"poison":3}
			actor.immune_mask_raw = 2
			actor.modifiers = {"attack":{"value":7,"rounds":4},"defense":{"value":-3,"rounds":2}}
		vm.state.actors[id] = actor
	if sword:
		vm.state.inventory["6:7:9"] = 1
		check(vm.equip("6:7:9").ok,"equip the all-target sword")
	if not accessory.is_empty():
		vm.state.inventory[accessory] = 1
		check(vm.equip(accessory,0,0).ok,"equip "+accessory)
	vm._presentation({"absolute_offset":0,"address":0},"battle",
		{"random":true,"enemies":enemies,"args":[],"loss":0,"win":0})
	check(vm.begin_battle().ok,"begin battle")
	for i in 16:
		app._process(.04)
	await process_frame
	check(app.overlay.has_node("BattleCommands"),"battle menu")


func key(code: Key, echo := false) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		e.echo = down and echo
		root.push_input(e,true)


func pad(code: JoyButton) -> void:
	for down in [true,false]:
		var e := InputEventJoypadButton.new()
		e.button_index = code
		e.pressed = down
		root.push_input(e,true)


func stick(value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = value
	root.push_input(e,true)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e,true)


func picker() -> Picker:
	return app.overlay.get_node_or_null("BattleSelection") as Picker


func shot(label: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--battle-shots=") and DisplayServer.get_name() != "headless":
			var folder := arg.trim_prefix("--battle-shots=")
			DirAccess.make_dir_recursive_absolute(folder)
			for frame in 4:
				await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(folder.path_join(label+".png")) == OK,
				"save battle shot "+label)


func paid_once(target: int, device: String) -> void:
	var log: Array = vm.runtime().battle_log
	var casts := log.filter(func(e):
		return e.type == "action" and e.side == "party" and e.resource_id == "4:1:1" and e.target == target)
	var costs := log.filter(func(e):
		return e.type == "vitals" and e.side == "party" and e.reason == "magic_cost" and e.mp_delta == -8)
	var mp: int = vm.runtime().combat.party[0].mp
	check(not picker() and casts.size() == 1 and costs.size() == 1 and mp == 92, device+" wrong cast or cost")
	print(device," target=",target," mp=100->",mp," casts=",casts.size()," costs=",costs.size())


func keyboard() -> void:
	await encounter([6,7,8])
	key(KEY_RIGHT)
	check(not app.overlay.has_node("BattleCommands/Coop") and app._command_index == 0
		and not app.overlay.get_node("BattleCommands/Command2").visible,"solo right must not open items")
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	key(KEY_LEFT)
	key(KEY_ENTER)
	var p := picker()
	check(p and p.title.text == "培元术" and p.book.visible, "open at 培元术")
	if not p:
		return
	key(KEY_DOWN)
	check(p.title.text == "飞剑斩" and not p.aiming and not p.marked("enemies",0),"browse only")
	key(KEY_ENTER)
	check(p.aiming and not p.book.visible and p.marked("enemies",0) and root.gui_get_focus_owner()==p.send,
		"Enter shows a single battlefield cursor and keeps confirmation focused")
	check(p.cost_label.visible and "余 92" in p.cost_label.text and p.scope.text=="敌方单体","cost and scope during target selection")
	key(KEY_ENTER,true)
	key(KEY_UP)
	check(p.slot == 2 and p.marked("enemies",2) and not p.marked("enemies",0),"wrap to last enemy")
	key(KEY_DOWN)
	key(KEY_ESCAPE)
	check(p.book.visible and p.row == 1 and p.list.get_child(1).has_focus(),"cancel retains 飞剑斩")
	key(KEY_ESCAPE)
	check(not picker() and app._command_index == 0 and vm.runtime().combat == before,"cancel to attack without a turn")
	key(KEY_LEFT)
	key(KEY_E)
	key(KEY_DOWN)
	key(KEY_E)
	key(KEY_DOWN)
	key(KEY_E)
	paid_once(1,"keyboard")


func gamepad() -> void:
	await encounter([6,7,8])
	pad(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_A)
	stick(.8)
	stick(.95)
	stick(0.)
	var p := picker()
	check(p and p.row == 1,"held stick must advance just once")
	if not p:
		return
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_DOWN)
	check(p.aiming and p.slot == 1,"gamepad aim")
	pad(JOY_BUTTON_B)
	check(not p.aiming and p.row == 1,"gamepad cancel")
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	paid_once(1,"gamepad")


func mouse() -> void:
	await encounter([6,7,8])
	await process_frame
	click(app.overlay.get_node("BattleCommands/Command1").get_global_rect().get_center())
	await process_frame
	await process_frame
	var p := picker()
	check(p != null,"click magic")
	if not p:
		return
	var spell: Vector2 = p.list.get_child(1).get_global_rect().get_center()
	click(spell)
	check(p.aiming and p.row == 1,"click 飞剑斩")
	click(spell,MOUSE_BUTTON_RIGHT)
	check(not p.aiming and p.row == 1 and vm.runtime().combat.party[0].mp == 100,"right click cancels")
	click(spell)
	click(app.stage._plate("enemies:1").get_center())
	check(p.slot == 1 and p.aiming,"click a different target")
	click(p.send.get_global_rect().get_center())
	paid_once(1,"mouse")


func scope() -> void:
	await encounter([6])
	for code in [KEY_LEFT,KEY_SPACE,KEY_DOWN,KEY_SPACE]:
		key(code)
	check(picker() and picker().marked("enemies",0) and vm.runtime().combat.party[0].mp==100,"unique enemy still has a cancellable preview")
	key(KEY_ENTER)
	paid_once(0,"one enemy")
	await encounter([10])
	for code in [KEY_LEFT,KEY_ENTER,KEY_ENTER]:
		key(code)
	check(picker() and picker().marked("party",0),"unique ally still opens the preview")
	key(KEY_ENTER)
	check(not picker() and vm.runtime().combat.round == 1 and vm.runtime().combat.party[0].mp < 100,
		"confirm a self-heal once")
	await encounter([6,7],3,2)
	var coop := app.overlay.get_node_or_null("BattleCommands/Coop") as Button
	check(coop and not coop.disabled,"two living party members enable cooperation")
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(app._command_index == 9 and not picker() and vm.runtime().combat.pending.is_empty(),
		"moving to cooperation must not spend a turn or open the bag")
	key(KEY_LEFT)
	key(KEY_ENTER)
	key(KEY_ENTER)
	var p := picker()
	check(p and p.eligible == [0,1] and p.marked("party",0),"heal living allies")
	if not p:
		return
	key(KEY_UP)
	check(p.marked("party",1),"heal skips dead")
	key(KEY_ESCAPE)
	await process_frame
	key(KEY_UP)
	check(p.row == 0,"spell list must stop at first spell")
	for i in range(1,p.rows.size()):
		key(KEY_DOWN)
	await process_frame
	var selected: Rect2 = p.list.get_child(p.row).get_global_rect()
	check(p.scroll.get_global_rect().grow(.5).encloses(selected),"last spell must scroll fully into view")
	key(KEY_ENTER)
	check(p.title.text == "招魂咒" and p.eligible == [2] and p.marked("party",2),"revive only downed")
	key(KEY_ESCAPE)
	await process_frame
	check(p.list.get_child(p.row).has_focus() and p.scroll.get_global_rect().grow(.5).encloses(
		p.list.get_child(p.row).get_global_rect()),"cancel lost scrolled row")
	key(KEY_UP)
	check(not p.aiming and p.group and p.title.text == "五雷破空","group browse")
	key(KEY_ENTER)
	var queue: Array = vm.runtime().combat.pending
	check(not picker() and queue.size() == 1 and queue[0].magic_id == "4:1:27" and app._command_index == 0,
		"group must advance immediately to next actor")


func options() -> void:
	await encounter([6,7],1,-1,0)
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	key(KEY_LEFT)
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(picker() and not picker().aiming and picker().send.disabled,"no MP cannot aim")
	key(KEY_ESCAPE)
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(app._battle_options and app._command_index == 7, "options open at surround")
	if app._command_index != 7:
		key(KEY_ESCAPE)
		return
	key(KEY_DOWN)
	check(app._command_index == 2 and app.overlay.get_node("BattleCommands/Command2").visible, "items second")
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(picker() and picker().aiming and picker().side == "party","medicine target")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(not picker() and app._battle_options and app._command_index == 2,"back to options")
	key(KEY_ESCAPE)
	check(not app._battle_options and app._command_index == 0 and vm.runtime().combat == before,"back to attack")


func party_options() -> void:
	await encounter([10,6],3,-1,100,false,true)
	key(KEY_UP)
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	for frame in 5:
		app._process(.04)
	var rt := vm.runtime()
	var before: Dictionary = rt.combat.duplicate(true)
	check(before.pending.size() == 1 and before.pending[0].target == 1, "prime an earlier command")
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	check(app.overlay.has_node("BattleCommands/Command7"), "missing surround")
	check(app.overlay.has_node("BattleCommands/Command8"), "missing battle status")
	if not app.overlay.has_node("BattleCommands/Command8"):
		return
	await shot("01-options")
	var occupied: Array[Rect2] = []
	for index in [7,2,4,5,8]:
		var row: Button = app.overlay.get_node("BattleCommands/Command%d" % index)
		check(row.visible and row.get_parent().get_global_rect().grow(.5).encloses(row.get_global_rect())
			and occupied.all(func(r): return not r.intersects(row.get_global_rect())),
			"overlapping option "+row.text)
		occupied.append(row.get_global_rect())
		check(app._command_index == index, "option order "+str(index))
		if index != 8:
			key(KEY_DOWN)
	key(KEY_ENTER)
	var status = app.overlay.get_node_or_null("BattleStatus")
	check(status and status.slot == 1, "status starts with active actor")
	if not status:
		return
	check(status.get_node("Actor").text == rt.combat.party[1].name, "active actor name")
	var readings: Dictionary = status.values
	check(readings.size() == 4 and readings.hp.position.x == readings.attack.position.x
		and readings.luck.position.x == readings.speed.position.x and readings.hp.position.x < readings.luck.position.x
		and readings.hp.position.y < readings.attack.position.y and readings.hp.position.y == readings.luck.position.y
		and readings.attack.position.y == readings.speed.position.y, "P6 287.458 four battle readings")
	check(status.get_node("poison").text == "3 回合" and status.get_node("seal").text == "免疫"
		and status.get_node("attack").text == "4 回合" and status.get_node("defense").text == "2 回合"
		and status.get_node("defenseDelta").text == "-3" and status.get_node("poison").visible and not status.get_node("sleep").visible,
		"show temporary modifiers, afflictions and immunity")
	await shot("02-status")
	pad(JOY_BUTTON_DPAD_RIGHT)
	key(KEY_DOWN)
	check(status.slot == 0 and status.get_node("Actor").text == rt.combat.party[0].name, "status wraps")
	key(KEY_LEFT)
	check(status.slot == 2 and status.get_node("poison").text == "0 回合"
		and not status.get_node("poison").visible and readings.hp.text == str(rt.combat.party[2].hp), "status reverse clears previous actor data")
	await shot("03-status-last")
	pad(JOY_BUTTON_B)
	check(app._command_index == 8 and app._battle_options and rt.combat == before, "1.3 keeps the status row")
	if app._command_index != 8:
		return
	click(app.overlay.get_node("BattleCommands/Command8").get_global_rect().get_center())
	check(app.overlay.has_node("BattleStatus"), "mouse opens battle status")
	click(Vector2(500,400),MOUSE_BUTTON_RIGHT)
	check(not app.overlay.has_node("BattleStatus") and rt.combat == before,"right-click closes status")
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_G)
	check(app.overlay.has_node("InventoryBrowser") and app.item_menu.actor_slot == 2, "gear for viewed actor")
	key(KEY_ESCAPE)
	status = app.overlay.get_node_or_null("BattleStatus")
	check(status and status.slot==2 and status.get_node("Back").has_focus(),"return to inspected member from gear")
	key(KEY_ESCAPE)
	check(app.overlay.has_node("BattleCommands") and app._command_index == 8 and rt.combat == before,
		"closing equipment must preserve the command prefix")
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(app.overlay.has_node("StopSurround") and rt.combat.round == before.round + 1,
		"surround should start one full round")
	if not app.overlay.has_node("StopSurround"):
		return
	for frame in 5:
		app._process(.04)
	await shot("04-surround")
	var hits: Array = rt.battle_log.filter(func(e):
		return e.type == "action" and e.side == "party" and e.command == "attack")
	check(hits.size() == 3 and hits.all(func(e): return e.target == 0), "surround replaces all prior choices")
	for frame in 500:
		app._process(.04)
		if rt.combat.round >= before.round + 2:
			break
	check(rt.combat.round == before.round + 2, "surround must repeat after presentation")
	key(KEY_ESCAPE)
	for frame in 500:
		app._process(.04)
	check(rt.combat.round == before.round + 2 and app.overlay.has_node("BattleCommands")
		and not app.overlay.has_node("StopSurround"), "cancel must stop further rounds")
	await shot("05-cancel")
	print("SURROUND formation=", hits.size(), " rounds=", rt.combat.round-before.round)


func solo_surround() -> void:
	for device in ["pad","mouse"]:
		await encounter([10])
		if device == "pad":
			pad(JOY_BUTTON_DPAD_DOWN)
			pad(JOY_BUTTON_A)
			pad(JOY_BUTTON_A)
		else:
			click(app.overlay.get_node("BattleCommands/Options").get_global_rect().get_center())
			click(app.overlay.get_node("BattleCommands/Command7").get_global_rect().get_center())
		var stop := app.overlay.get_node_or_null("StopSurround") as Button
		check(stop != null,device+" must start single-actor surround")
		if not stop:
			return
		if device == "pad":
			pad(JOY_BUTTON_B)
		else:
			click(stop.get_global_rect().get_center())
		for frame in 170:
			app._process(.04)
		check(app.overlay.has_node("BattleCommands") and vm.runtime().combat.round == 1,
			device+" must stop after current round")
		attack_once(0,device+" solo surround")


func finish_surround() -> void:
	await encounter([2],3)
	key(KEY_DOWN)
	key(KEY_ENTER)
	key(KEY_ENTER)
	for frame in 200:
		app._process(.04)
	check(vm.request().get("kind") == "battle_result" and not app.overlay.has_node("StopSurround"),
		"victory stops surround before settlement")
	await encounter([10],3)
	check(vm.runtime().combat.round == 0 and app._command_index == 0, "new battle must wait for manual input")


func attack_once(target: int, method: String) -> void:
	var log: Array = vm.runtime().battle_log
	var hits := log.filter(func(e):
		return e.type == "action" and e.side == "party" and e.command == "attack")
	check(not picker() and hits.size() == 1 and hits[0].target == target, method+" attack count or target")
	print("ATTACK ", method, " expected_target=", target, " commands=", hits.size())


func attack() -> void:
	await encounter([6,7,8])
	key(KEY_UP)
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	key(KEY_ENTER)
	var p := picker()
	check(p and p.aiming and not p.book.visible and p.marked("enemies",0),
		"attack must enter targeting before committing against multiple enemies")
	check(vm.runtime().combat == before, "opening attack targeting must not spend a turn")
	if not p:
		return
	key(KEY_ENTER,true)
	key(KEY_UP)
	check(p.slot == 2 and p.target_name.text == vm.runtime().combat.enemies[2].name, "attack wraps to last")
	key(KEY_DOWN)
	key(KEY_DOWN)
	check(p.slot == 1 and p.marked("enemies",1) and not p.marked("enemies",0), "attack target HUD")
	key(KEY_ESCAPE)
	check(not picker() and app.overlay.get_node("BattleCommands/Command0").has_focus()
		and app.battle_target == 0 and vm.runtime().combat == before, "cancel attack must restore attack")
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	attack_once(1,"keyboard")

	await encounter([6,7,8])
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_B)
	check(not picker() and app._command_index == 0, "pad cancel attack")
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_UP)
	pad(JOY_BUTTON_A)
	attack_once(2,"pad")

	await encounter([6,7,8])
	click(app.overlay.get_node("BattleCommands/Command0").get_global_rect().get_center())
	p = picker()
	check(p and p.aiming, "mouse enters attack targeting")
	if not p:
		return
	click(app.stage._plate("enemies:1").get_center())
	check(p.slot == 1, "mouse chooses attack target")
	click(p.send.get_global_rect().get_center())
	attack_once(1,"mouse")

	await encounter([6])
	key(KEY_ENTER)
	attack_once(0,"single")
	await encounter([1,4,2],1,-1,100,true)
	check(app.stage.attack_all,"field equipment should set all-target attack")
	key(KEY_ENTER)
	attack_once(0,"all")
	await encounter([6,7,8],2)
	key(KEY_ENTER)
	key(KEY_DOWN)
	key(KEY_ENTER)
	var pending: Array = vm.runtime().combat.pending
	check(not picker() and pending.size() == 1 and pending[0].type == "attack" and pending[0].target == 1
		and vm.combat_actions().actor == 1, "multi-party attack must queue exactly once")


func cooperation() -> void:
	await encounter([6,7,8],2,1)
	key(KEY_RIGHT)
	var button := app.overlay.get_node_or_null("BattleCommands/Coop") as Button
	check(button and button.disabled and app._command_index == 0,"one survivor cannot cooperate")
	await shot("06-one-living")
	await encounter([6,7,8],3,-1,0,false,false,{"seal":2})
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	key(KEY_LEFT)
	check(app._command_index == 0 and app.overlay.get_node("BattleCommands/Command1").disabled,
		"seal blocks magic")
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(app._command_index == 9 and not picker(),"seal does not block cooperative attack")
	await shot("07-coop")
	if app._command_index != 9:
		return
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(picker() and picker().marked("enemies",1),"choose second enemy for cooperation")
	await shot("08-coop-target")
	pad(JOY_BUTTON_B)
	check(not picker() and app._command_index == 0 and vm.runtime().combat == before,
		"cooperation cancel returns to attack without touching MP or choices")
	click(app.overlay.get_node("BattleCommands/Coop").get_global_rect().get_center())
	if not picker():
		check(false,"click cooperation enters enemy selection")
		return
	click(app.stage._plate("enemies:2").get_center())
	click(picker().send.get_global_rect().get_center())
	key(KEY_ENTER,true)
	var orders: Array = vm.runtime().battle_log.filter(func(e): return e.type == "action_selected")
	check(not picker() and orders.size() == 1 and orders[0].command.type == "coop"
		and orders[0].command.target == 2 and vm.runtime().combat.round == 1, "single cooperative command")
	for effect in ["sleep","confusion"]:
		await encounter([6,7],2,-1,100,false,false,{effect:2})
		check(vm.combat_actions().actor == 1 and not vm.combat_actions().back,"skip "+effect+" initiator")
		key(KEY_RIGHT)
		check(app._command_index == 9,"disabled but living helper still counts: "+effect)
	await encounter([10],2)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(not picker() and vm.runtime().combat.round == 1, "cooperate immediately against one enemy")
	await encounter([6,7],2,-1,100,true)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(not picker() and vm.runtime().combat.round == 1, "sweeping weapon skips cooperative targeting")
	await encounter([6,7],2,-1,0,false,false,{},"6:6:1")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(picker() and "雷咒" in picker().title.text,"cooperative spell from equipped charm")
	await shot("09-coop-spell")
	key(KEY_ESCAPE)
	check(not picker() and vm.runtime().combat.party[0].mp == 0 and vm.runtime().combat.round == 0,
		"low MP cooperation cancel")
	await encounter([6,7],2,-1,100,false,false,{},"6:6:9")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	# A lethal opening spell finishes before the round counter advances.
	var log: Array = vm.runtime().battle_log
	var casts := log.filter(func(e):
		return e.type == "action" and e.command == "coop" and e.resource_id == "4:1:18" and e.target_all)
	var hits := log.filter(func(e):
		return e.type == "vitals" and e.side == "enemies" and e.reason == "magic" and e.hp_delta < 0)
	check(not picker() and casts.size() == 1 and hits.map(func(e): return e.actor) == [0,1],
		"group cooperative spell hits both enemies without a target prompt")
	check(vm.request().kind == "battle_result" if vm.runtime().combat.outcome == "won"
		else vm.runtime().combat.round == 1, "finish or advance the round exactly once")
	print("COOP targeting=mouse cancel=pad single=direct sweep=direct charm=雷咒 mirror=霸王横刀")


func undo_actor() -> void:
	await encounter([6,7,8],3)
	var before: Dictionary = vm.runtime().combat.duplicate(true)
	for code in [KEY_LEFT,KEY_ENTER,KEY_DOWN,KEY_ENTER,KEY_ENTER]:
		key(code)
	for tick in 4:
		app._process(.04)
	check(vm.combat_actions().actor == 1, "next actor after spell")
	key(KEY_LEFT)
	key(KEY_ENTER)
	check(picker() and picker().rows[0] == "4:3:4", "second caster opens on healing spell")
	if picker():
		key(KEY_ENTER)
		check(picker() and picker().marked("party",1), "friendly spells start on caster")
		key(KEY_ESCAPE)
		key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	for tick in 4:
		app._process(.04)
	check(vm.combat_actions().actor == 0 and vm.runtime().combat == before and app._command_index == 0,
		"back from second actor withdraws the pending spell without cost")


func long_spell_list() -> void:
	await encounter([6,7,8],3,-1,100)
	var hero: Dictionary = vm.runtime().combat.party[0]
	var extra_ids: Array = []
	for want_type in [1, 3, 2, 4]:
		var picked := 0
		for id in app.content.magics:
			if id not in extra_ids and int(app.content.magics[id].get("type", 0)) == want_type:
				extra_ids.append(id)
				picked += 1
			if picked >= (19 if want_type==1 else 6):
				break
	hero.learned_extra_magic_ids = extra_ids
	vm.state.actors["3:1:1"].learned_extra_magic_ids = extra_ids.duplicate()
	key(KEY_LEFT)
	key(KEY_ENTER)
	await process_frame
	await process_frame
	var p := picker()
	check(p != null and p.rows.size() >= 20, "long spell list count %d (extra=%d)" % [(p.rows.size() if p else 0), extra_ids.size()])
	if not p:
		return
	for id in app.stage.fighters:
		check(not p.book.get_global_rect().has_point(app.stage._plate(id).get_center()),"book covers combatant "+id)
	check(p.scroll.size.y >= 7.8 * 40., "scroll fits 8 rows: %s" % p.scroll.size.y)
	check(p.bar.has_node("PartyStrip"), "party strip visible during spell selection")
	var full_rows := p.rows.duplicate()
	await shot("10-long-spells")
	# PageDown advances by 8 rows and keeps active row inside viewport.
	key(KEY_PAGEDOWN)
	await process_frame
	check(p.row >= 8, "PageDown jumps 8 rows got %d" % p.row)
	var cur_rect: Rect2 = p.list.get_child(p.row).get_global_rect()
	check(p.scroll.get_global_rect().grow(.5).encloses(cur_rect), "PageDown target visible")
	key(KEY_PAGEUP)
	await process_frame
	check(p.row == 0, "PageUp returns to first row got %d" % p.row)
	# Q/R category filter preserves full rows[] and list child indices.
	key(KEY_R)
	await process_frame
	check(p.rows == full_rows and p.list.get_child_count() == full_rows.size(), "filter preserves row indices")
	check(not p.visible_indices.is_empty() and p.visible_indices.size() < p.rows.size(), "attack tab filters list")
	await shot("11-spell-category")
	key(KEY_PAGEDOWN)
	for step in 12:
		await process_frame
		var move: Dictionary = app.content.magics[p.rows[p.row]]
		if not p.group and not p.send.disabled and int(move.type)==1:
			break
		key(KEY_DOWN)
	var prior := int(p.scroll.scroll_vertical)
	var prior_row := int(p.row)
	check(prior>0 and p._category=="attack","scroll past an attack page")
	key(KEY_ENTER)
	check(p.aiming and p.cost_label.visible and p.send.has_focus(),"cast preview retains cost and focus")
	key(KEY_ESCAPE)
	await process_frame
	check(p._category=="attack" and p.row==prior_row and p.scroll.scroll_vertical==prior and p.list.get_child(p.row).has_focus(),
		"cancel restores category, scrolled offset and row")
	# Return to all tab, test hover preview does not fire without real mouse move, then fires after move.
	key(KEY_Q)
	await process_frame
	check(p.visible_indices.size() == p.rows.size(), "back to all tab")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(50, 50)
	root.push_input(motion, true)
	var row2_center: Vector2 = p.list.get_child(2).get_global_rect().get_center()
	motion = InputEventMouseMotion.new()
	motion.position = row2_center
	root.push_input(motion, true)
	p._on_row_hover(2)
	await process_frame
	check(p.row == 2, "hover preview focuses row 2 got %d" % p.row)
	# Enter aiming on a single-target spell and shoot comparison frame.
	var single_idx := -1
	for i in p.rows.size():
		var m: Dictionary = app.content.magics[p.rows[i]]
		if int(m.type) == 1 and not bool(m.get("target_all", int(m.get("effect_mask_raw", 0)) > 15)):
			single_idx = i
			break
	if single_idx >= 0:
		p.list.get_child(single_idx).grab_focus()
		await process_frame
		key(KEY_ENTER)
		await process_frame
		check(p.aiming and not p.book.visible, "aim hides list and keeps bottom bar")
		await shot("12-spell-aim")
		key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(not picker(), "exit long spell list")


func duplicate_names() -> void:
	await encounter([6,6,7])
	var strip: Rect2 = app.overlay.get_node("BattleCommands/PartyStrip").get_global_rect()
	var foe: String = vm.runtime().combat.enemies[1].name+" 2"
	key(KEY_R)
	check(app.overlay.get_node("BattleCommands/TargetName").text==foe,"duplicate name on commands")
	key(KEY_LEFT)
	key(KEY_ENTER)
	var p = picker()
	check(p.party_strip.get_global_rect()==strip and not p.marked("enemies",1),"fixed party on browse")
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(p.party_strip.get_global_rect()==strip and p.marked("enemies",1) and p.target_name.text==foe,"same named foe and stable party on aim")
	key(KEY_ENTER)
	paid_once(1,"same name")


func run() -> void:
	app = APP.instantiate()
	var folder := "/tmp/codextmp/fmj-battle-input-%d" % OS.get_process_id()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	await keyboard()
	await duplicate_names()
	await gamepad()
	await mouse()
	await scope()
	await options()
	await attack()
	await party_options()
	await solo_surround()
	await finish_surround()
	await cooperation()
	await undo_actor()
	await long_spell_list()
	app.queue_free()
	await process_frame
	print("FMJ_BATTLE_INPUT_FAIL" if failed else "FMJ_BATTLE_INPUT_PASS")
	quit(1 if failed else 0)
