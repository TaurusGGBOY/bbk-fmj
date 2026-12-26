extends "res://tests/fmj_m2_story_test.gd"
## Exercise the actual buttons with viewport events. Optional capture directory after --.

const SWORD := "6:7:2"
const CHARM := "6:6:1"
const HERB := "6:9:1"
const HERO := "3:1:1"
const MEI := "3:1:2"


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		output = args[0]
		if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(output) != OK:
			quit(1)
			return
	var folder := "/tmp/codextmp/fmj-item-input-%d" % OS.get_process_id()
	app = APP.instantiate()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	data = app.content
	app._new_game()
	vm.runtime().request = {}
	vm._start_script("1:2:1")
	vm._jump(339)
	vm.state.world.x = 4
	vm.state.world.y = 3
	vm.state.party = [HERO, MEI]
	for id in vm.state.party:
		vm.state.actors[id] = data.actors[id].duplicate(true)
	check(vm.pump().ok and vm.ready(), "field setup")
	vm.state.inventory = {SWORD: 1, CHARM: 1, HERB: 3}
	tick(.4)
	await process_frame
	await key(KEY_B)
	check(app.item_menu.category == "药品", "medicine first")
	await key(KEY_TAB)
	check(app.item_menu.category == "装备", "equipment from bag")
	expect_focus("Entry0")
	await key(KEY_ENTER)
	expect_focus("ItemAction")
	check(vm.state.inventory.get(SWORD) == 1, "preview only")
	if failures.is_empty():
		await equipment()
		await medicine()
		await field_spell()
		await browse()
	await key(KEY_B)
	await pawnshop()
	if failures.is_empty(): await battle_gear()
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(watch)
	failures.append_array(watch.errors)
	for problem in failures:
		push_error(problem)
	print("FMJ_ITEM_INPUT_PASS" if failures.is_empty() else "FMJ_ITEM_INPUT_FAIL")
	quit(0 if failures.is_empty() else 1)


func expect_focus(id: String) -> void:
	var focus := root.gui_get_focus_owner()
	check(focus != null and focus.name == id, "expected %s, got %s" % [id, focus.name if focus else "none"])


func equipment() -> void:
	var echo := InputEventKey.new()
	echo.keycode = KEY_ENTER
	echo.pressed = true
	echo.echo = true
	root.push_input(echo,true)
	check(vm.state.inventory.get(SWORD) == 1, "held confirm does not equip")
	await key(KEY_ESCAPE)
	expect_focus("Entry0")
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	expect_focus("EquipmentSlot4")
	check(vm.state.actors[HERO].equipment_ids[4] == SWORD, "equipped iron sword")
	await key(KEY_ENTER)
	await key(KEY_ESCAPE)
	check(vm.state.actors[HERO].equipment_ids[4] == SWORD, "cancel removal")
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	check(vm.state.actors[HERO].equipment_ids[4] == "", "removed")
	check(app.item_menu.selected == SWORD,"follow moved sword by id")
	await key(KEY_HOME)
	if app.item_menu.selected != CHARM:
		await key(KEY_DOWN)
	check(app.item_menu.selected == CHARM, "return to charm")
	await key(KEY_ENTER)
	expect_focus("Accessory0")
	await key(KEY_RIGHT)
	expect_focus("Accessory1")
	await shoot("01-accessory")
	await key(KEY_ENTER)
	expect_focus("ItemAction")
	check(vm.state.inventory.get(CHARM) == 1, "slot choice is a preview")
	await key(KEY_ENTER)
	expect_focus("EquipmentSlot1")
	check(vm.state.actors[HERO].equipment_ids[1] == CHARM, "second charm slot")
	await key(KEY_UP)
	expect_focus("EquipmentSlot0")
	await key(KEY_R)
	check(app.item_menu.actor_slot == 1, "switch character")
	expect_focus("EquipmentSlot0")
	await key(KEY_Q)
	await key(KEY_HOME)
	expect_focus("EquipmentSlot4")
	await key(KEY_RIGHT)
	expect_focus("Entry0")


func medicine() -> void:
	vm.state.actors[MEI].hp = 1
	await key(KEY_ESCAPE)
	check(app.item_menu.selected==HERB, "original bag row")
	check(app.item_menu.category == "药品", "category from grid")
	await key(KEY_ENTER)
	expect_focus("Target0")
	check(app.item_menu.detail.get_node("ItemAction").disabled, "full health")
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB) == 3, "no effect")
	await key(KEY_RIGHT)
	expect_focus("Target1")
	await key(KEY_ENTER)
	expect_focus("ItemAction")
	await shoot("02-use-target")
	await key(KEY_ESCAPE)
	expect_focus("Target1")
	await key(KEY_ESCAPE)
	expect_focus("Entry0")
	check(vm.state.inventory.get(HERB) == 3 and vm.state.actors[MEI].hp == 1, "cancel use")
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB) == 2 and vm.state.actors[MEI].hp == 51, "only heal Mei")
	expect_focus("ItemAction")
	check(app.item_menu.selected==HERB and app.item_menu.target_slot==1, "continuous medicine keeps target")
	await key(KEY_RIGHT)
	expect_focus("Discard")
	await key(KEY_ENTER)
	check(app.overlay.has_node("Discard"), "discard confirmation")
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB) == 2, "discard defaults to cancel")
	check(app.item_menu.selected == HERB and app.item_menu.target_slot == 1, "cancel discard preserves item and target")
	vm.state.inventory["6:9:2"] = 2
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB,0) == 0 and vm.state.inventory["6:9:2"] == 2, "use last herb")
	check(app.item_menu.selected.is_empty() and not app.item_menu.detail.has_node("ItemAction"), "empty stack disarmed")
	expect_focus("Tab0")
	await key(KEY_ENTER)
	expect_focus("Entry0")
	check(vm.state.inventory["6:9:2"]==2,"return to browsing without using next item")
	await key(KEY_ESCAPE)
	check(not app.menu_open, "B opened directly, escape returns to exploration")
	vm.state.actors[MEI].hp = 51


func field_spell() -> void:
	app.pages.bag("术法")
	await key(KEY_E)
	expect_focus("Target0")
	await key(KEY_RIGHT)
	await key(KEY_KP_ENTER)
	expect_focus("ItemAction")
	check(vm.state.actors[HERO].mp == 100, "preview costs no MP")
	await key(KEY_SPACE)
	check(vm.state.actors[HERO].mp == 64 and vm.state.actors[MEI].hp == 126, "cast on second ally")


func browse() -> void:
	for id in data.goods:
		vm.state.inventory[id] = 1
	app.pages.bag("装备")
	for i in 20:
		await key(KEY_DOWN)
	expect_focus("Entry20")
	await key(KEY_UP)
	expect_focus("Entry19")
	var y: int = app.item_menu.scroll.scroll_vertical
	var chosen: String = app.item_menu.selected
	check(y>0,"scroll follows focus")
	await key(KEY_R)
	check(app.item_menu.selected==chosen and abs(app.item_menu.scroll.scroll_vertical-y)<3,"switching actors preserves row and scroll %s→%s, %d→%d" % [chosen,app.item_menu.selected,y,app.item_menu.scroll.scroll_vertical])
	await key(KEY_HOME)
	await key(KEY_UP)
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	check(app.item_menu.group == 1, "weapon filter")
	await shoot("03-weapons")


func pawnshop() -> void:
	vm.state.inventory = {HERB: 3}
	vm.state.currency = 100
	vm.state.world.map_id = "2:2:19"
	vm.runtime().scene_name = "当铺"
	checkpoint("1:7:5", 132, "sale")
	await process_frame
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB) == 3 and vm.state.currency == 100, "no sale on first Enter")
	if failures.size(): return
	expect_focus("ItemAction")
	await key(KEY_DOWN)
	await shoot("04-sale")
	await key(KEY_ESCAPE)
	expect_focus("Entry0")
	check(app.item_menu.trade_quantity == 0 and vm.state.currency == 100, "cancel quantity")
	await key(KEY_ENTER)
	expect_focus("ItemAction")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	check(vm.state.inventory.get(HERB) == 3 and vm.state.currency == 100, "batch preview only")
	await key(KEY_ENTER)
	check(vm.state.inventory.get(HERB) == 1 and vm.state.currency == 150, "sell two")
	await key(KEY_ESCAPE)
	check(vm.request().get("kind") != "sale", "leave pawnshop")


func battle_gear() -> void:
	vm.runtime().request = {}
	vm.runtime().active = false
	vm.state.inventory = {SWORD: 1, "6:4:14": 1}
	vm._presentation({"absolute_offset":0,"address":0}, "battle",
		{"random":true,"enemies":[6,7,8],"args":[],"loss":0,"win":0})
	check(vm.begin_battle().ok, "start battle")
	for i in 16: tick(.04)
	var original_actor: int = vm.combat_actions().actor
	app._gear(0)
	check(app.item_menu.group == 0, "battle uses all gear")
	await key(KEY_ENTER)
	expect_focus("ItemAction")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(app.overlay.has_node("BattleCommands"), "escape returns to battle")
	check(vm.runtime().combat.party[0].equipment_ids[4] != SWORD, "no wear on escape")
	for step in 2:
		app._gear(0)
		await key(KEY_ENTER)
		await key(KEY_ENTER)
		tick(1.0/60)
		var id := SWORD if step == 0 else "6:4:14"
		var slot := 4 if step == 0 else 6
		check(vm.runtime().combat.party[0].equipment_ids[slot] == id, "battle wear " + id)
		check(not app.stage.presentation_busy(), "no empty animation for " + id)
		check(vm.combat_actions().actor == original_actor, "no turn spent")
		await key(KEY_ESCAPE)
		check(app.overlay.has_node("BattleCommands"), "immediate return after " + id)
		if failures.size(): return
	check(vm.flag(2001) and vm.runtime().battle_log.back().type == "source_flag", "keep equipment events")
