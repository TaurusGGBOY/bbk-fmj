extends "res://tests/fmj_m2_story_test.gd"
## Use the same actual route, GUT checkpoints, keyboard injection and error
## logger as M2. Never change the player's save or unlock fixtures in game.
const Fonts = preload("res://tests/fmj_m4_font_test.gd")
var captures := 0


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
	var folder := "/tmp/codextmp/bbk-m4/ui-%d" % OS.get_process_id()
	app = APP.instantiate()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.sound.settings_path = folder.path_join("audio.cfg")
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	data = app.content
	var coverage := Fonts.audit()
	check(coverage.errors.is_empty(), "missing glyphs")
	check_dialogue_layout()
	await shoot("00-title")
	click("退出游戏")
	check(app.overlay.has_node("QuitConfirm"), "title exit")
	check(root.gui_get_focus_owner() == app.overlay.get_node("QuitConfirm/Cancel"), "safe quit focus")
	await key(KEY_ESCAPE)
	check(app.overlay.get_node("NewGame").has_focus(), "cancel restores focus")
	await title_settings()
	await key(KEY_ENTER)
	tick(.04)
	check(vm.request().get("kind") == "prologue", "initial request")
	settle("dialogue")
	tick(.07)
	var line: RichTextLabel = app.overlay.get_node("Dialogue/Text")
	app._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(not app.overlay.has_node("QuitConfirm/SaveFirst"), "no saving in dialogue")
	click("取消")
	check(line.is_visible_in_tree(), "cancel restores dialogue")
	check(line.visible_ratio < 1., "progressive text")
	await key(KEY_E)
	check(line.visible_ratio == 1., "instant reveal")
	await shoot("01-dialogue")
	settle()
	tick(.5)
	check(vm.ready() and app.party_hud.portraits.size() == 1, "single HUD")
	await shoot("02-solo")
	await journey()
	if failures.is_empty():
		await atlas()
	if failures.is_empty():
		await party()
		await inventory()
	if failures.is_empty():
		await services_m4()
	if failures.is_empty():
		await saves()
	if failures.is_empty():
		await sample(coverage.total)
	check(app.world.diagnostics.is_empty(), str(app.world.diagnostics))
	check(app.stage.cast.catalog.errors.is_empty(), "resources")
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(watch)
	failures.append_array(watch.errors)
	for error in failures:
		push_error(error)
	if failures.is_empty():
		print("FMJ_M4_UI_PASS screenshots=", captures)
	quit(0 if failures.is_empty() else 1)


func mouse_click(path: String, button := MOUSE_BUTTON_LEFT) -> void:
	var target := app.overlay.get_node_or_null(path) as Button
	check(target != null, "missing " + path)
	if not target:
		return
	var at := target.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func focused_button() -> String:
	var button := root.gui_get_focus_owner() as Button
	return button.text if button else ""


func title_settings() -> void:
	var audio = app.sound
	audio.voice_level = .39
	audio.set_levels(.72,.24,.57)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	check(focused_button()=="设置","third title command")
	await key(KEY_ENTER)
	var sliders: Array = app.overlay.find_children("*","HSlider",true,false)
	check(sliders.size()==4 and focused_button()=="音乐开", "direct title mixer")
	check(not app.overlay.has_node("TitleSettings"),"no redundant submenu")
	await shoot("00-settings")
	await key(KEY_UP)
	check(focused_button()=="返回","settings back reachable")
	await key(KEY_DOWN)
	await key(KEY_RIGHT)
	await key(KEY_TAB)
	check(not sliders.is_empty() and root.gui_get_focus_owner()==sliders[0],"mixer keyboard navigation")
	await key(KEY_LEFT)
	check(is_equal_approx(audio.master,.71),"keyboard mixer volume")
	await key(KEY_ESCAPE)
	check(focused_button()=="设置" and not app.menu_open,"escape to title settings")
	await mouse_click("Settings")
	await mouse_click("SoundSettings/MusicOff")
	check(app.overlay.has_node("SoundSettings"), "toggle in place")
	var saved := ConfigFile.new()
	check(saved.load(audio.settings_path)==OK,"read isolated mixer preferences")
	check(not saved.get_value("audio","music_enabled",true),"music switch saved")
	var levels := {"master":.71,"music":.24,"effects":.57,"voice":.39}
	for channel in levels:
		check(is_equal_approx(saved.get_value("audio",channel,-1.),levels[channel]),channel)
	await mouse_click("SoundSettings/Back")
	check(focused_button()=="设置","mouse back to title settings")
	await key(KEY_ENTER)
	var off := app.overlay.get_node_or_null("SoundSettings/MusicOff") as Button
	check(off and off.button_pressed and off.has_focus(),"retained toggle")
	await key(KEY_LEFT)
	await key(KEY_ENTER)
	check(audio.music_enabled and app.overlay.has_node("SoundSettings"),"confirm music on")
	await mouse_click("SoundSettings/MusicOn",MOUSE_BUTTON_RIGHT)
	check(focused_button()=="设置","right click settings back")
	await key(KEY_UP)
	await key(KEY_UP)


func check_dialogue_layout() -> void:
	# Include the long Zhuque speech. Use the narrower portrait column for
	# every line, and include the speaker prefix for a conservative fit.
	var host := Control.new()
	app.overlay.add_child(host)
	var count := 0
	var tallest := 0
	for script in data.scripts.values():
		for op in script.instructions:
			if op.name not in ["SAY", "MESSAGE"]:
				continue
			var text: String = op.args[1] if op.name == "SAY" else op.args[0]
			var body: RichTextLabel = app._dialogue_text(host, text, 280., 716., true)
			var height := body.get_content_height()
			tallest = maxi(tallest, height)
			check(height > 0 and height <= body.size.y, "clipped line in " + script.id)
			body.free()
			count += 1
	host.free()
	check(count == 678, "all dialogue lines measured")
	print("M4 dialogue count=", count, " tallest=", tallest)


func shoot(file: String) -> void:
	if file in ["07-outline", "08-wuji", "09-bridge"]:
		return
	await process_frame
	if output.is_empty():
		return
	await super(file)
	captures += 1


func click(title: String) -> void:
	for control in app.overlay.find_children("*", "Button", true, false):
		if control.text == title and control.is_visible_in_tree() and not control.disabled:
			control.pressed.emit()
			return
	check(false, "missing button " + title)


func clear_toast() -> void:
	app.toast_time = 0.
	app._refresh_notice()


func atlas() -> void:
	await key(KEY_M)
	var map = app.overlay.get_node("MapBrowser")
	check(
		(
			map.global_canvas.visible
			and map.render_ready
			and not app.map_journal.data.edges.is_empty()
		),
		"world routes"
	)
	await shoot("03-routes")
	click("区域地图")
	await process_frame
	check(
		(
			map.detail_canvas.visible
			and map.selected_key == app.map_journal.current_key
			and map.render_ready
		),
		"regional map"
	)
	await shoot("04-region")
	click("任务")
	check(
		not app.pages.notes.is_empty() and app.overlay.has_node("QuestJournal"), "triggered clues"
	)
	await shoot("05-quest")
	var bottom := 0.
	for child in app.overlay.get_node("QuestJournal").get_children():
		if child is Label and child.autowrap_mode != TextServer.AUTOWRAP_OFF:
			check(
				child.position.x + child.size.x <= 1020 and child.position.y >= bottom,
				"clue layout"
			)
			bottom = child.position.y + child.size.y
	check(bottom > 0 and bottom < 548, "journal bounds")
	app.overlay.get_node("QuestJournal/Notes").pressed.emit()
	click("全部")
	if app.pages.notes.size()>7:
		click("下页")
		click("上页")
	await key(KEY_ESCAPE)
	check(app.overlay.has_node("QuestJournal"),"notes back to active goal")
	await key(KEY_ESCAPE)
	check(app.overlay.has_node("MapBrowser") and app.overlay.get_node("MapBrowser").detail_canvas.visible,"back to regional map")
	await key(KEY_ESCAPE)
	print("M4 routes=", app.map_journal.data.edges.size(), " notes=", app.pages.notes.size())


func party() -> void:
	# Full-party / all-items test fixture. Prices, stats and actions remain live.
	for id in ["3:1:2", "3:1:3"]:
		vm.state.actors[id] = data.actors[id].duplicate(true)
		vm.state.party.append(id)
	vm.state.currency = 2816
	var hero: Dictionary = vm.state.actors["3:1:1"]
	hero.learned_extra_magic_ids = ["4:3:1"]
	hero.hp = 46
	# The route can spend MP. Check the spell at the actual cost boundary.
	var cost := int(data.magics["4:3:1"].cost_mp)
	hero.mp = cost - 1
	hero.experience = 7
	vm.state.actors["3:1:2"].mp = 25
	clear_toast()
	app._refresh()
	tick(.42)
	check(
		app.hud.visible and app.party_hud.portraits.size() == 3 and not app.notice.visible,
		"party HUD"
	)
	await shoot("06-party")
	var saved := vm.snapshot()
	await key(KEY_T)
	await key(KEY_T)
	check(app.stage.field.rain != null and vm.snapshot() == saved, "cosmetic rain")
	await shoot("07-rain")
	await key(KEY_T)
	clear_toast()
	await key(KEY_ESCAPE)
	check(app.overlay.has_node("SystemMenu") and not app.hud.visible, "menu")
	await shoot("08-menu")
	click("系统")
	click("退出游戏")
	check(app.overlay.has_node("QuitConfirm/SaveFirst"), "save before exit available")
	await key(KEY_F5)
	check(app.saves.modified_at(1) <= 0, "no quick save behind confirmation")
	click("前往存档")
	check(app.overlay.has_node("SaveBrowser"), "save browser from quit")
	click("返回")
	click("退出游戏")
	click("取消")
	check(app.overlay.get_node("SystemMenu").visible, "resume system menu")
	click("设置")
	check(app.overlay.find_children("*", "HSlider", true, false).size() == 4, "audio settings")
	await shoot("09-mixer")
	click("返回")
	await key(KEY_ESCAPE)
	click("术法图鉴")
	check(app.overlay.get_node("PartyBook").get_meta("count") == 107, "spell library")
	await shoot("10-book")
	var visited := {}
	var ids: Array = data.magics.keys()
	for page in ceili(ids.size()/float(app.pages.LIB_SIZE)):
		if page > 0:
			click("下页")
		for control in app.overlay.get_node("PartyBook").get_children():
			if control is Button and control.has_meta("number"):
				var id: String = ids[control.get_meta("number")]
				var spell: Dictionary = data.magics[id]
				var labels: Array = control.find_children("*","Label",false,false)
				check(labels.size()>=2 and labels[1].text==spell.name, "spell name "+id)
				visited[id] = true
	for id in ids:
		var entry: Dictionary = data.magics[id]
		check(visited.has(id) and "真气消耗：%d"%entry.cost_mp in ChapterItemDetails.magic_text(entry),id)
	click("上页")
	check(not app.overlay.has_node("PartyBook/Cast"),"reference only")
	await key(KEY_ESCAPE)
	var known: Array = app.item_menu._known_spells(hero)
	check(known.has("4:3:1"),"heal learned")
	click("人物")
	await shoot("11-stats")
	await key(KEY_ESCAPE)
	click("术法")
	app.pages.bag("术法",0,"4:3:1")
	check(not app.item_menu._field_preview("4:3:1",true).ok, "insufficient MP")
	hero.mp = cost
	app.item_menu.inventory()
	var mp := int(hero.mp)
	item_action()
	var after: Dictionary = vm.state.actors["3:1:1"]
	check(
		(
			after.hp > 46
			and after.mp == mp - int(data.magics["4:3:1"].cost_mp)
			and "培元术" in app.notice.text
		),
		"field heal"
	)
	await shoot("12-heal")
	await key(KEY_B)
	await key(KEY_ESCAPE)
	clear_toast()
	print(
		"M4 party=",
		vm.state.party,
		" spells=",
		data.magics.size(),
		" heal=",
		after.hp,
		"/",
		after.mp
	)


func item_action() -> void:
	var action: Button = app.item_menu.detail.get_node("ItemAction")
	check(not action.disabled, "item disabled " + action.text)
	if not action.disabled:
		action.pressed.emit()


func inventory() -> void:
	var items = app.item_menu
	var travel_bag: Dictionary = vm.state.inventory.duplicate(true)
	for id in data.goods:
		vm.state.inventory[id] = 2
	await key(KEY_B)
	var ids := {}
	for tab in ["特殊", "任务", "暗器", "药品", "装备"]:
		click(tab)
		for row in items.rows:
			check(not ids.has(row.id), "duplicate " + row.id)
			ids[row.id] = true
		if not items.rows.is_empty():
			await key(KEY_END)
			check(items.selected==items.rows.back().key,"last item reachable in "+tab)
			await key(KEY_HOME)
	check(ids.size() == 216 and ids.size() == data.goods.size(), "inventory categories")
	check(not vm.discard("6:14:1").ok and not vm.discard("unknown").ok, "protected")
	for group in ["佩饰", "防具", "武器"]:
		click(group)
		check(not items.rows.is_empty(), group)
		for row in items.rows:
			var t := int(data.goods[row.id].type)
			check(t in {"佩饰": [6], "防具": [1, 2, 3, 4, 5], "武器": [7]}[group], "equipment filters")
	app.pages.bag("装备", 0, "6:7:2")
	check("→" in items.detail.get_node("ItemDetails").get_meta("preview"),"live compare")
	var attack_before := int(vm.state.actors["3:1:1"].attack)
	await shoot("13-gear")
	check(items.gear_buttons.size()==8,"all worn positions")
	for slot in items.gear_buttons:
		check(slot.get_rect().end.y<620 and not slot.get_rect().intersects(items.scroll.get_rect()),"equipment slot clearance")
	item_action()
	check(vm.state.actors["3:1:1"].equipment_ids[4] == "6:7:2", "wear")
	check(int(vm.state.actors["3:1:1"].attack) > attack_before, "equipment effect")
	app.pages.bag("装备", 0, "slot:4")
	item_action()
	check(vm.state.actors["3:1:1"].equipment_ids[4] == "", "remove")
	clear_toast()
	app.pages.bag("药品", 0, "6:9:1")
	click("丢弃")
	await shoot("14-discard")
	await key(KEY_ESCAPE)
	check(vm.state.inventory["6:9:1"] == 2, "discard canceled")
	click("丢弃")
	click("确认丢弃")
	check(vm.state.inventory["6:9:1"] == 1, "discard")
	clear_toast()
	vm.state.actors["3:1:1"].hp = 1
	app.pages.bag("药品", 0, "6:9:1")
	await shoot("15-medicine")
	item_action()
	check(
		vm.state.actors["3:1:1"].hp > 1 and vm.state.inventory.get("6:9:1", 0) == 0, "use medicine"
	)
	await key(KEY_B)
	clear_toast()
	# The exhaustive catalog exceeds 1.3's 200-type bag limit. Restore
	# the actual travel inventory for subsequent trade and save checks.
	vm.state.inventory = travel_bag
	print("M4 categories=", ids.size(), " equip remove discard cancel consumable")


func services_m4() -> void:
	check(not vm.rest_at_inn().ok, "outdoor rest blocked")
	checkpoint("1:2:1", 355)
	check(vm._trigger(42) and vm.pump().ok, "shop")
	settle("shop")
	var id: String = vm.request().goods[0]
	var count := int(vm.state.inventory.get(id, 0))
	var money := int(vm.state.currency)
	check(app.overlay.has_node("ShopBrowser"), "shop interface")
	await shoot("16-shop")
	check(
		app.item_menu.scroll.position.y + app.item_menu.scroll.size.y < app.overlay.get_node("ShopBrowser/TradeBack").position.y, "shop exit clearance"
	)
	check(not is_instance_valid(app._place) or not app._place.visible, "shop title clear")
	check(app.item_menu.selected==id, "first item on entry after leaving bag")
	print("SHOP start ",id," selected ",app.item_menu.selected," held ",count," balance ",money)
	item_action()
	await key(KEY_UP)
	print("SHOP choose ",app.item_menu.trade_quantity," @ ",app.item_menu.selected)
	item_action()
	print("SHOP paid ",vm.state.currency," held ",vm.state.inventory.get(id,0))
	check(
		(
			int(vm.state.currency) == money - int(data.goods[id].buy_price)
			and vm.state.inventory[id] == count + 1
		),
		"buy"
	)
	app._respond()
	clear_toast()
	checkpoint("1:5:1", 393)
	check(vm._trigger(42) and vm.pump().ok, "pawnshop")
	settle("sale")
	money = int(vm.state.currency)
	app.item_menu.selected = id
	app.item_menu.sale(vm.request())
	await shoot("17-sale")
	check(
		app.item_menu.scroll.position.y + app.item_menu.scroll.size.y < app.overlay.get_node("SaleBrowser/TradeBack").position.y, "sale exit clearance"
	)
	check(not is_instance_valid(app._place) or not app._place.visible, "sale title clear")
	item_action()
	await key(KEY_DOWN)
	print("SALE choose ",app.item_menu.trade_quantity," @ ",app.item_menu.selected)
	item_action()
	print("SALE paid ",vm.state.currency," held ",vm.state.inventory.get(id,0))
	check(
		(
			int(vm.state.currency) == money + int(data.goods[id].sell_price)
			and int(vm.state.inventory.get(id, 0)) == count
		),
		"sell"
	)
	app._respond()
	clear_toast()
	checkpoint("1:7:1", 368)
	check(vm._trigger(45) and vm.pump().ok, "innkeeper")
	settle()
	vm.state.actors["3:1:2"].hp = 1
	vm.state.actors["3:1:1"].mp = 1
	money = int(vm.state.currency)
	vm.state.currency = 0
	check(not vm.rest_at_inn().ok and vm.state.actors["3:1:1"].mp == 1, "no credit")
	vm.state.currency = money
	await key(KEY_R)
	await shoot("18-inn")
	click("付费投宿")
	for member in vm.state.party:
		var a: Dictionary = vm.state.actors[member]
		check(a.hp == a.max_hp and a.mp == a.max_mp, member + " rest")
	check(
		not vm.rest_at_inn().ok and vm.state.currency == money - ChapterSession.ROOM_RATE,
		"no double payment"
	)
	clear_toast()
	checkpoint("1:6:1", 311)
	place(Vector2i(13, 12), 0)
	check(vm.interact().ok, "purse")
	settle("choice")
	tick(.34)
	check(app.overlay.has_node("Decision"), "choice")
	await shoot("19-choice")
	app.overlay.get_node("Decision/Choice1").pressed.emit()
	settle()
	check(vm.flag(1117), "choice branch")
	print("M4 shop sale inn choice")


func saves() -> void:
	var current: Dictionary = app._save_snapshot()
	await key(KEY_F5)
	check(app.saves.modified_at(1) > 0, "slot timestamp")
	vm.state.currency = 1
	app.pages.notes.clear()
	await key(KEY_F9)
	check(focused_button()=="取消","quick read safe default")
	click("确认读取")
	compare_save(current, "F5 F9")
	vm.add_playtime(7123000)
	clear_toast()
	await key(KEY_ESCAPE)
	click("系统")
	click("保存进度")
	app.overlay.get_node("SaveBrowser/Slot2").pressed.emit()
	check(app.saves.modified_at(2) > 0, "second slot")
	var third: Dictionary = app._save_snapshot()
	vm.add_playtime(132000)
	app._execute_slot(3, true)
	check(app.saves.modified_at(3) > 0, "third slot")
	app._execute_slot(2, false)
	compare_save(third, "load slot two")
	clear_toast()
	await key(KEY_ESCAPE)
	click("系统")
	click("读取存档")
	await shoot("20-saves")
	app.overlay.get_node("SaveBrowser/Slot1").pressed.emit()
	await shoot("21-confirm")
	click("确认读取")
	compare_save(current, "confirmed load")
	current.erase("travel_notes")
	check(app._restore_save(current).ok and app.pages.notes.is_empty(), "pre M4 snapshot")
	print("M4 slots F5 F9 confirm legacy")


func sample(total: int) -> void:
	clear_toast()
	var p: Panel = app.pages._book("Sample", "字样校阅", "内置三款字体   ·   系统回退关闭")
	for i in 3:
		var y := 100 + i * 152
		app._ink(
			p,
			["思源黑体  /  Noto Sans CJK SC", "思源宋体  /  Noto Serif CJK SC", "霞鹜文楷  /  LXGW WenKai"][i],
			Vector2(51, y),
			18,
			app.GOLD
		)
		app._ink(
			p,
			"伏魔记    柳清风   慕容小梅   袁萍芷   ·   三清宫   酆都   忘忧村",
			Vector2(50, y + 35),
			29,
			app.IVORY,
			Fonts.FACES[i]
		)
		app._ink(
			p,
			"剑气纵横，培元回春。   攻防 +12     真气  86 / 100     银两  0123456789",
			Vector2(51, y + 93),
			20,
			app.IVORY,
			Fonts.FACES[i]
		)
	app._ink(p, "正文与界面字符    %d 种    ·    三款字形逐字核验" % total, Vector2(51, 564), 20, app.GOLD)
	await shoot("22-fonts")
