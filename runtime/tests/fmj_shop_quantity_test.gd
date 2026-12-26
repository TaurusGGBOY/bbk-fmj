extends "res://tests/fmj_m2_story_test.gd"
## Exercise the live shop and pawnshop panels. Pass a capture directory after
## -- with a graphical driver to save the same previews used by these checks.

const BLADE := "6:7:19"
var trades: Array = []


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(output) != OK:
			quit(1)
			return
	var folder := "/tmp/codextmp/fmj-shop-%d" % OS.get_process_id()
	app = APP.instantiate()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	app.started = true
	vm = app.session
	data = app.content
	vm.start_new(32419)
	vm.state.party = ["3:1:1"]
	vm.state.actors["3:1:1"] = data.actors["3:1:1"].duplicate(true)
	vm.state.world.x = 4
	vm.state.world.y = 9
	vm.recorded.connect(func(record: Dictionary):
		if record.command.kind in ["shop_buy", "shop_sell"]:
			trades.append(record.command))
	vm.state.inventory = {"6:14:1": 1}
	vm.state.currency = 32768
	await open_counter(true)
	var available: bool = app.item_menu.detail.has_node("TradeQuantity")
	check(available, "missing shop quantity controls")
	if available:
		await transactions()
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(watch)
	failures.append_array(watch.errors)
	for problem in failures:
		push_error(problem)
	print("SHOP transactions=", trades)
	print("FMJ_SHOP_QUANTITY_PASS" if failures.is_empty() else "FMJ_SHOP_QUANTITY_FAIL")
	quit(0 if failures.is_empty() else 1)


func open_counter(buy: bool) -> void:
	app.item_menu.selected = BLADE
	vm.state.world.map_id = "2:2:17" if buy else "2:2:19"
	vm.runtime().scene_name = "武器店" if buy else "当铺"
	checkpoint("1:7:3" if buy else "1:7:5", 157 if buy else 132, "shop" if buy else "sale")
	check(app.overlay.has_node("ShopBrowser" if buy else "SaleBrowser"), "shop panel")
	await process_frame


func click_control(id: String) -> void:
	var control: Control = app.item_menu.detail.get_node(id)
	var at := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func balance(money: int, held: int, records: int) -> void:
	check(vm.state.currency == money, "balance %d" % money)
	check(vm.state.inventory.get(BLADE, 0) == held, "stock %d" % held)
	check(trades.size() == records, "expected %d transactions" % records)


func pad(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_Y
	event.axis_value = value
	root.push_input(event, true)
	await process_frame


func transactions() -> void:
	var menu = app.item_menu
	# 1.3 GAM 0x3675b. Selection starts at 0. Zero + Enter and Esc both
	# dismiss selection with no sale. Only Up buys and only Down sells.
	check(menu.trade_quantity == 0, "browse without preset quantity")
	check("31268" in menu.detail.get_node("SingleQuote").text, "one-piece estimate before selecting")
	await key(KEY_ENTER)
	balance(32768, 0, 0)
	if not failures.is_empty(): return
	check(menu.trade_selecting and menu.trade_quantity == 0, "quantity begins at zero")
	await key(KEY_ENTER)
	check(not menu.trade_selecting and vm.request().kind == "shop", "zero returns to list")
	await key(KEY_DOWN)
	await key(KEY_UP)
	check(menu.selected == BLADE, "browse after zero cancel")
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_RIGHT)
	check(menu.trade_quantity == 0, "down at zero and unrelated key")
	await key(KEY_UP)
	await key(KEY_ESCAPE)
	check(not menu.trade_selecting and menu.trade_quantity == 0, "cancel purchase")
	balance(32768, 0, 0)
	await click_control("ItemAction")
	check(menu.trade_selecting and menu.trade_quantity == 0, "mouse quantity entry")
	await click_control("AddTen")
	await click_control("AddTen")
	await key(KEY_UP)
	await key(KEY_UP)
	check(menu.trade_quantity == 21 and "31500" in menu.detail.get_node("ItemAction").text, "21 at 1500")
	check("1268" in menu.detail.get_node("TradeBalance").text, "post-purchase preview")
	balance(32768, 0, 0)
	await shoot("01-buy-21")
	await key(KEY_ENTER)
	balance(1268, 21, 1)
	check(menu.detail.get_node("ItemAction").disabled, "cannot afford another blade")
	await key(KEY_ESCAPE)
	check(vm.request().get("kind") != "shop", "leave shop")
	await open_counter(false)
	check(menu.rows.size() == 1, "protected item excluded")
	await pad(JOY_BUTTON_A)
	await pad(JOY_BUTTON_DPAD_UP)
	check(menu.trade_selecting and menu.trade_quantity == 0, "gamepad opens sale at zero")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await stick(1.0)
	await stick(1.0)
	await stick(0.0)
	check(menu.trade_quantity == 2, "held stick changes quantity only once")
	await pad(JOY_BUTTON_B)
	check(not menu.trade_selecting and menu.trade_quantity == 0, "gamepad cancels sale")
	balance(1268, 21, 1)
	await click_control("Maximum")
	await key(KEY_UP)
	check("15000" in menu.detail.get_node("ItemAction").text, "20 at 750")
	await shoot("02-sell-20")
	await key(KEY_ESCAPE)
	balance(1268, 21, 1)
	check(vm.request().get("kind") == "sale", "cancel returns to pawn list")
	await click_control("Maximum")
	await click_control("ItemAction")
	balance(17018, 0, 2)
	check(menu.rows.is_empty(), "sold out")
	await key(KEY_ESCAPE)
	await open_counter(true)
	await pad(JOY_BUTTON_A)
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_A)
	balance(15518, 1, 3)
	await pad(JOY_BUTTON_B)
	vm.state.inventory[BLADE] = 97
	await open_counter(true)
	await click_control("Maximum")
	await click_control("ItemAction")
	balance(12518, 99, 4)
	check(menu.detail.get_node("ItemAction").disabled, "inventory cap")
	await key(KEY_ESCAPE)
	vm.state.currency = 99000
	await open_counter(false)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	var warning: String = menu.detail.get_node("ActionReason").text
	check("最多可售 1 件" in warning and "501" in warning, "silver cap warning")
	check(menu.detail.get_node("ItemAction").disabled, "no partial payout")
	check("99000  →  99999" in menu.detail.get_node("TradeBalance").text, "preview capped silver")
	var original := menu.detail.get_node_or_null("OriginalSale") as Button
	if not original:
		check(false, "missing explicit capped sale")
		return
	check(original.visible and original.focus_mode == Control.FOCUS_NONE and "实收 999" in original.text and "放弃 501" in original.text, "explicit net and loss")
	await shoot("03-pawn-limit")
	await key(KEY_ENTER)
	await key(KEY_RIGHT)
	await key(KEY_Y)
	await pad(JOY_BUTTON_A)
	balance(99000, 99, 4)
	await key(KEY_ESCAPE)
	check(not original.visible and not menu.trade_selecting, "cancel disarms loss")
	await capped_shortcut()
	balance(99000, 99, 4)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_UP)
	check(not original.visible, "normal quantity clears warning")
	check("99750" in menu.detail.get_node("TradeBalance").text, "reduce sale to fit")
	await key(KEY_ENTER)
	balance(99750, 98, 5)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	check(menu.detail.get_node("ItemAction").disabled, "no room for another full sale")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	vm.state.currency = 105000
	await open_counter(false)
	check(menu.detail.get_node("ItemAction").disabled, "battle winnings above pawn cap")
	await key(KEY_ENTER)
	balance(105000, 98, 5)
	await key(KEY_ESCAPE)
	vm.state.inventory = {}
	for id in data.goods:
		if id != BLADE: vm.state.inventory[id] = 1
		if vm.state.inventory.size() == 200: break
	await open_counter(true)
	check(menu.detail.get_node("ItemAction").disabled, "full bag cannot take new goods")
	check("200" in menu.detail.get_node("ActionReason").text, "full bag warning")
	await key(KEY_ENTER)
	balance(105000, 0, 5)
	check(trades.map(func(t): return t.quantity) == [21,21,1,2,1], "one command per trade")

	await key(KEY_ESCAPE)
	vm.state.inventory = {BLADE:3}
	vm.state.currency = 99000
	await open_counter(false)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await click_control("OriginalSale")
	balance(99000, 3, 5)
	check(app.overlay.has_node("LossConfirm") and root.gui_get_focus_owner().name == "Cancel","default safe on sale loss")
	await key(KEY_ENTER)
	balance(99000, 3, 5)
	check(menu.trade_quantity==2 and menu.selected==BLADE,"loss cancellation retains quote")
	await click_control("OriginalSale")
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	balance(99999, 1, 6)
	check(trades.back().price == 999 and trades.back().get("forfeited") == 501, "log actual amount")
	await shoot("04-pawn-receipt")
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	check(not app.notice.visible, "previous receipt hidden during new quote")
	balance(99999, 1, 6)
	var waive := menu.detail.get_node("OriginalSale") as Button
	check(waive.visible and "实收 0" in waive.text and "放弃 750" in waive.text, "zero payout disclosed")
	await shoot("05-pawn-full")
	await capped_shortcut()
	balance(99999, 1, 6)
	check(app.overlay.has_node("LossConfirm"),"keyboard loss confirmation")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	balance(99999, 0, 7)
	check(trades.back().price == 0 and trades.back().get("forfeited") == 750, "full waiver")
	await key(KEY_ESCAPE)
	vm.state.inventory = {BLADE:2}
	vm.state.currency = 105000
	await open_counter(false)
	await click_control("Maximum")
	await capped_shortcut()
	check(not menu.detail.get_node("OriginalSale").visible, "never cut existing balance")
	balance(105000, 2, 7)
	check(not vm.shop_sell(BLADE,2,6501).ok, "reject high balance despite waiver")
	balance(105000, 2, 7)
	vm.state.currency = 99001
	check(not vm.shop_sell(BLADE,2).ok, "default rejects overflow")
	check(not vm.shop_sell(BLADE,2,501).ok, "reject stale preview when price would cost one more silver")
	balance(99001, 2, 7)
	vm.state.currency = 98499
	check(not vm.shop_sell(BLADE,2,501).ok, "stale waiver cannot authorize a different full-price sale")
	check(vm.shop_sell(BLADE,2).ok, "exact cap still settles normally")
	balance(99999, 0, 8)

func capped_shortcut() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_Y
	event.shift_pressed = true
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame
