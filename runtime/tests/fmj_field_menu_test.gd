extends SceneTree
## Exercise the field menu via viewport events. Optional last argument: absolute capture folder.
const APP = preload("res://scenes/fmj_hd2d.tscn")
var app
var vm: ChapterSession
var failed := false
var output := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func key(code: Key, echo := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.echo = down and echo
		root.push_input(e, true)


func focused() -> String:
	var b := root.gui_get_focus_owner() as Button
	return b.text if b else ""


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := "/tmp/codextmp/fmj-field-menu-%d-%d" % [OS.get_process_id(), Time.get_unix_time_from_system()]
	if args.size():
		output = args[0]
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			quit(2)
			return
	app = APP.instantiate()
	app.sound.settings_path = folder.path_join("audio.cfg")
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	app._new_game()
	vm.runtime().request = {}
	vm._start_script("1:2:1")
	vm._jump(339)
	vm.state.world.x = 4
	vm.state.world.y = 3
	vm.state.party = ["3:1:1"]
	vm.state.inventory = {"6:7:2": 1, "6:9:1": 1}
	vm.state.actors["3:1:1"] = app.content.actors["3:1:1"].duplicate(true)
	check(vm.pump().ok and vm.ready(), "field setup")
	app._process(.4)
	await process_frame
	key(KEY_ESCAPE)
	check(focused() == "人物", "expected first field command 人物, saw " + focused())
	if not failed:
		await exercise()
	await app.sound.drain()
	app.queue_free()
	await process_frame
	if not failed:
		print("FMJ_FIELD_MENU_PASS")
	quit(1 if failed else 0)


func capture(file: String) -> void:
	if output.is_empty():
		return
	await create_timer(.30).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(output.path_join(file + ".png")) == OK, file)


func pad(code: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = code
		e.pressed = down
		root.push_input(e, true)


func mouse(button: MouseButton, at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = button
		e.pressed = down
		root.push_input(e, true)


func expect(title: String) -> void:
	check(focused() == title, "expected focus %s got %s" % [title, focused()])


func check_menu(expected: Array) -> void:
	var p: Panel = app.overlay.get_node("SystemMenu")
	var labels := []
	var bounds: Array[Rect2] = []
	for child in p.get_children():
		if child is Button and child.name != "Back":
			labels.append(child.text)
			var rect: Rect2 = child.get_rect()
			check(child.is_visible_in_tree() and Rect2(Vector2.ZERO, p.size).encloses(rect), "visible " + child.text)
			for other in bounds:
				check(not other.intersects(rect), "button overlap " + child.text)
			bounds.append(rect)
	check(labels == expected, "visible field commands %s expected %s" % [labels, expected])


func click_command(path: String) -> void:
	await process_frame
	var b: Button = app.overlay.get_node("SystemMenu/" + path)
	mouse(MOUSE_BUTTON_LEFT, b.get_global_rect().get_center())


func exercise() -> void:
	var initial := vm.snapshot()
	var field := ["人物","术法","行囊","任务","地图","术法图鉴","系统"]
	check_menu(field)
	var p: Panel = app.overlay.get_node("SystemMenu")
	check(not p.has_node("More") and not p.has_node("SideGoal"), "no extra layer or empty side")
	check(not p.get_node("MainGoal").text.is_empty(), "main goal shown on entry")
	key(KEY_TAB)
	expect("任务")
	check(app.overlay.get_node("SystemMenu") == p, "switch group in place")
	key(KEY_ENTER)
	check(app.overlay.has_node("QuestJournal"), "open tasks")
	key(KEY_M)
	check(app.overlay.has_node("MapBrowser"),"tasks open known map")
	key(KEY_ESCAPE)
	check(app.overlay.has_node("QuestJournal"),"task origin")
	key(KEY_ESCAPE)
	expect("任务")
	key(KEY_TAB)
	expect("人物")
	await capture("01-field")
	key(KEY_UP)
	expect("系统")
	key(KEY_DOWN)
	key(KEY_ENTER,true)
	expect("人物")
	key(KEY_ENTER)
	check(app.overlay.has_node("PartyBook/EquipmentSlot4") and root.gui_get_focus_owner().name == "EquipmentSlot4", "weapon first")
	await capture("02-status")
	key(KEY_DOWN)
	key(KEY_ENTER)
	check(app.overlay.has_node("InventoryBrowser") and app.item_menu.category == "装备" and app.item_menu.selected == "slot:7","same slot")
	key(KEY_ESCAPE)
	check(app.overlay.has_node("PartyBook") and root.gui_get_focus_owner().name == "EquipmentSlot7","return to part")
	key(KEY_ESCAPE)
	expect("人物")
	key(KEY_TAB)
	expect("任务")
	check_menu(field)
	await capture("07-travel")
	pad(JOY_BUTTON_DPAD_RIGHT)
	expect("地图")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect("术法图鉴")
	pad(JOY_BUTTON_DPAD_UP)
	expect("地图")
	pad(JOY_BUTTON_DPAD_RIGHT)
	pad(JOY_BUTTON_A)
	check(app.overlay.has_node("PartyBook") and app.overlay.get_node("PartyBook").get_meta("count") == 107,"library")
	check(not app.overlay.has_node("PartyBook/Cast"), "read-only library")
	for n in 14:
		pad(JOY_BUTTON_DPAD_RIGHT)
	check(root.gui_get_focus_owner().name=="Spell106","last tome")
	key(KEY_ESCAPE)
	expect("术法图鉴")
	key(KEY_LEFT)
	key(KEY_ENTER)
	check(app.overlay.has_node("MapBrowser"), "map")
	key(KEY_ESCAPE)
	expect("地图")
	pad(JOY_BUTTON_LEFT_SHOULDER)
	expect("人物")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect("术法")
	pad(JOY_BUTTON_A)
	check(app.overlay.has_node("InventoryBrowser") and app.item_menu.category == "术法", "single caster")
	key(KEY_ESCAPE)
	expect("术法")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect("行囊")
	for command in [["Extra2","PartyBook","术法图鉴"],["Extra0","QuestJournal","任务"],["Extra1","MapBrowser","地图"]]:
		await click_command(command[0])
		check(app.overlay.has_node(command[1]),"mouse opens " + command[2])
		mouse(MOUSE_BUTTON_RIGHT,Vector2(50,50))
		expect(command[2])
	await click_command("Main2")
	check(app.item_menu.category=="药品","bag defaults to consumables")
	await capture("03-goods")
	key(KEY_ESCAPE)
	expect("行囊")
	pad(JOY_BUTTON_A)
	check(app.item_menu.category == "药品", "bag re-entry")
	pad(JOY_BUTTON_B)
	expect("行囊")
	await click_command("Main3")
	expect("读取存档")
	check_menu(["读取存档","保存进度","设置","修改器","退出游戏"])
	await capture("04-system")
	key(KEY_UP)
	expect("退出游戏")
	key(KEY_ENTER)
	check(app.overlay.has_node("QuitConfirm/Cancel"), "quit confirmation")
	key(KEY_ESCAPE)
	expect("退出游戏")
	key(KEY_UP)
	key(KEY_UP)
	key(KEY_KP_ENTER)
	check(app.overlay.has_node("SoundSettings"),"single settings layer")
	expect("音乐开")
	key(KEY_RIGHT)
	expect("音乐关")
	key(KEY_ENTER)
	expect("音乐关")
	check(not app.sound.music_enabled,"music disabled")
	key(KEY_DOWN)
	var old: float = app.sound.master
	key(KEY_LEFT)
	check(app.sound.master < old, "volume step")
	key(KEY_RIGHT)
	key(KEY_ESCAPE)
	expect("设置")
	key(KEY_ENTER)
	expect("音乐关")
	key(KEY_LEFT)
	key(KEY_ENTER)
	check(app.sound.music_enabled, "music enabled")
	mouse(MOUSE_BUTTON_RIGHT, Vector2(90,100))
	expect("设置")
	key(KEY_ESCAPE)
	expect("系统")
	key(KEY_ESCAPE)
	check(not app.menu_open and vm.snapshot() == initial, "cancel without state changes")
	if failed:
		return
	await save_flow()
	if failed:
		return
	await multiple_casters()


func _open_slots(saving: bool) -> void:
	key(KEY_ESCAPE)
	key(KEY_UP)
	key(KEY_ENTER)
	if saving:
		key(KEY_DOWN)
	key(KEY_ENTER)


func save_flow() -> void:
	key(KEY_ESCAPE)
	key(KEY_UP)
	key(KEY_ENTER)
	key(KEY_DOWN)
	expect("保存进度")
	vm.runtime().save_enabled = false
	key(KEY_ENTER)
	check(not app.overlay.has_node("SaveBrowser") and app.toast_text == "此时不能存档","save restriction")
	check(app.overlay.has_node("SystemMenu"),"blocked save keeps system context")
	vm.runtime().save_enabled = true
	key(KEY_ENTER)
	key(KEY_UP)
	check(root.gui_get_focus_owner().name == "Slot3", "wrap through three slots")
	key(KEY_RIGHT)
	check(root.gui_get_focus_owner().name == "Slot3", "horizontal input ignored by slots")
	key(KEY_DOWN)
	key(KEY_ESCAPE)
	expect("保存进度")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	_open_slots(true)
	key(KEY_DOWN)
	check(root.gui_get_focus_owner().name == "Slot2", "choose second slot")
	var balance := int(vm.state.currency)
	key(KEY_ENTER)
	check(not app.menu_open and app.saves.modified_at(2)>0, "new save via keyboard")
	for i in 8:
		app._process(.1)
	check(app.notice.visible and app.toast_time > 0., "recent save visible after 800 ms")
	vm.state.currency = balance+1
	_open_slots(true)
	key(KEY_DOWN)
	key(KEY_ENTER)
	expect("取消")
	check(not app.notice.visible and app.toast_time <= 0., "overwrite hides previous save success")
	await capture("05-confirm")
	key(KEY_F5)
	check(app.saves.modified_at(1) <= 0 and app.overlay.has_node("SaveConfirm"), "no quick overwrite behind confirmation")
	key(KEY_ESCAPE)
	check(root.gui_get_focus_owner().name == "Slot2", "cancel keeps slot")
	key(KEY_ENTER)
	key(KEY_RIGHT)
	expect("确认覆盖")
	key(KEY_ENTER)
	check(not app.menu_open and vm.state.currency == balance+1, "overwrite")
	check(app.notice.visible and app.toast_time > 0., "new overwrite success appears")
	vm.state.currency = balance+2
	_open_slots(false)
	key(KEY_DOWN)
	key(KEY_ENTER)
	expect("取消")
	check(not app.notice.visible and app.toast_time <= 0., "read prompt hides previous save success")
	key(KEY_F9)
	check(not app.notice.visible and app.overlay.has_node("SaveConfirm"), "no quick load behind slot confirmation")
	key(KEY_ENTER)
	check(vm.state.currency == balance+2 and root.gui_get_focus_owner().name == "Slot2","cancel read")
	key(KEY_ENTER)
	key(KEY_RIGHT)
	expect("确认读取")
	key(KEY_ENTER)
	check(not app.menu_open and vm.state.currency == balance+1,"restore second slot")
	_open_slots(false)
	key(KEY_ESCAPE)
	expect("读取存档")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(not app.menu_open,"back via source")
	key(KEY_F5)
	var recorded: Dictionary = app.saves.load_slot(1,"fmj-chapter1-candidate",app.content.identity)
	check(recorded.ok, "new quick save")
	vm.state.currency += 20
	for hotkey in [KEY_F5,KEY_F9]:
		key(hotkey)
		expect("取消")
		key(KEY_ENTER,true)
		check(app.overlay.has_node("SaveConfirm"),"echo blocked on quick action")
		key(KEY_ESCAPE)
		check(not app.menu_open and vm.state.currency == balance+21,"quick cancel")
	check(app.saves.load_slot(1,"fmj-chapter1-candidate",app.content.identity).value.currency==balance+1, "no silent quick save")
	vm.state.currency -= 20


	# Copy the actual backup into an empty scratch store. Simulate the
	# loss of the primary file without damaging either of the two saves.
	var scratch: String = app.replay_directory.path_join("recovery")
	if DirAccess.make_dir_recursive_absolute(scratch) != OK:
		check(false, "create isolated recovery folder")
		return
	var retry := SaveStore.new(scratch)
	var src: String = app.saves._slot_path(2) + ".bak"
	check(DirAccess.copy_absolute(src, retry._slot_path(2) + ".bak") == OK, "previous slot exists")
	var saved := retry.load_slot(2, "fmj-chapter1-candidate", app.content.identity)
	check(saved.ok and saved.get("recovered", false), "load previous backup without primary")
	if saved.ok:
		check(app._restore_save(saved.value).ok and vm.state.currency == balance, "backup is pre-overwrite balance")
		app._execute_slot(2, false)
		check(vm.state.currency == balance + 1, "current slot unaffected")
		print("SLOT_BACKUP previous=", balance, " current=", vm.state.currency)


func multiple_casters() -> void:
	for id in ["3:1:2", "3:1:3"]:
		vm.state.party.append(id)
		vm.state.actors[id] = app.content.actors[id].duplicate(true)
	key(KEY_ESCAPE)
	await process_frame
	var button := app.overlay.get_node_or_null("SystemMenu/Main1") as Button
	check(button != null, "magic mouse target")
	if not button:
		return
	mouse(MOUSE_BUTTON_LEFT, button.get_global_rect().get_center())
	check(app.item_menu.actor_slot==0,"caster leader")
	key(KEY_R)
	check(app.item_menu.actor_slot==1,"next caster")
	await capture("06-casters")
	pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(app.item_menu.actor_slot==2,"third caster")
	pad(JOY_BUTTON_LEFT_SHOULDER)
	check(app.item_menu.actor_slot==1,"previous caster")
	pad(JOY_BUTTON_B)
	expect("术法")
	key(KEY_ESCAPE)


	key(KEY_B)
	check(app.overlay.has_node("InventoryBrowser"), "B shortcut")
	key(KEY_B)
	check(not app.menu_open, "B closes")
	key(KEY_M)
	check(app.overlay.has_node("MapBrowser"), "M shortcut")
	key(KEY_M)
	check(not app.menu_open, "M closes")
	key(KEY_M)
	key(KEY_J)
	check(app.overlay.has_node("QuestJournal"), "journal from map")
	key(KEY_ESCAPE)
	check(app.overlay.has_node("MapBrowser"),"journal back to map")
	key(KEY_ESCAPE)
	check(not app.menu_open,"close direct map")


	app.pages.journal()
	key(KEY_ESCAPE)
	check(not app.menu_open, "direct journal closes to field")
	await inns()


func inns() -> void:
	var entrances := {"2:2:21": ["1:5:1", 409], "2:2:22": ["1:7:1", 368], "2:2:26": ["1:10:1", 470]}
	var first := true
	app.toast_time = 0.
	for id in app.content.maps:
		vm.state.world.map_id = id
		app._refresh_notice()
		check((app._context_key.visible and "投宿" in app._context_key.text) == (id in entrances), "HD shortcut " + id)
	for id in entrances:
		vm._start_script(entrances[id][0])
		vm._jump(entrances[id][1])
		check(vm.pump().ok and vm.ready() and vm.state.world.map_id == id, "inn entrance " + id)
		app._process(.4)
		app.toast_time = 0.
		app._refresh_notice()
		check(app._context_key.visible and "投宿" in app._context_key.text, "inn shortcut visible " + id)
		if first:
			await capture("11-inn-arrival")
		key(KEY_ESCAPE)
		check_menu(["人物","术法","行囊","任务","地图","术法图鉴","客栈投宿","系统"])
		await click_command("Extra3")
		check(app.overlay.has_node("Inn"), "direct mouse inn " + id)
		key(KEY_ESCAPE)
		expect("客栈投宿")
		key(KEY_TAB)
		expect("人物")
		key(KEY_UP)
		key(KEY_ENTER)
		key(KEY_UP)
		expect("退出游戏")
		check_menu(["读取存档","保存进度","设置","修改器","退出游戏"])
		if first:
			await capture("08-inn-system")
		pad(JOY_BUTTON_RIGHT_SHOULDER)
		expect("客栈投宿")
		check_menu(["人物","术法","行囊","任务","地图","术法图鉴","客栈投宿","系统"])
		if first:
			await capture("09-inn-menu")
		pad(JOY_BUTTON_A)
		check(app.overlay.has_node("Inn"), "inn from system " + id)
		var price: Label = app.overlay.get_node("Inn/RoomRate")
		check(price.text == "%d 两" % ChapterSession.ROOM_RATE, "HD rate marked " + id)
		if first:
			await capture("10-inn")
			first = false
		pad(JOY_BUTTON_B)
		expect("客栈投宿")
		key(KEY_DOWN)
		expect("系统")
		key(KEY_ESCAPE)
		key(KEY_R)
		check(app.overlay.has_node("Inn"), "inn shortcut " + id)
		key(KEY_ESCAPE)
		check(not app.menu_open, "direct inn shortcut returns to field")
	print("FIELD_MENU_HD maps=", app.content.maps.size(), " inns=", ChapterSession.INNS.size())
