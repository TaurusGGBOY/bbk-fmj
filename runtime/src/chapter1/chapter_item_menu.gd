extends RefCounted
## Shared browse → inspect → act UI. Browsing never mutates the session.
const Details = preload("res://src/chapter1/chapter_item_details.gd")
const Cell = preload("res://src/chapter1/chapter_item_cell.gd")
const Icons = preload("res://src/chapter1/chapter_item_icons.gd")
const BagDrop = preload("res://src/chapter1/chapter_item_drop.gd")
const PAGE_SIZE := 20
var app: Control
var category := "装备"
var selected := ""
var accessory_slot := 0
var target_slot := 0
var actor_slot := 0
var rows: Array = []
var current_mode := ""
var detail: Control
var list: Container
var gear_rows: Array = []
var gear_buttons: Array[Button] = []
var scroll: ScrollContainer
var page := 0
var browser_token := 0
var page_label: Label
var previous_page: Button
var next_page: Button
var trade_quantity := 0
var trade_selecting := false

func _init(owner_app: Control) -> void:
	app = owner_app

func _inventory_tabs() -> Dictionary:
	return {"装备":[1,2,3,4,5,6,7], "药品":[9,10,11], "特殊物品":[8,12,13,14], "术法":[]}

func inventory() -> void:
	current_mode = "inventory"
	var during_battle: bool = not app.session.runtime().get("combat", {}).is_empty()
	if during_battle: category = "装备"
	actor_slot = clampi(actor_slot,0,app.session.state.party.size()-1)
	target_slot = clampi(target_slot,0,app.session.state.party.size()-1)
	app.menu_open = true
	var p := _inventory_shell()
	var groups := _inventory_tabs()
	var tabs := ["装备"] if during_battle else groups.keys()
	var gap := mini(100, 404 / tabs.size())
	for i in tabs.size():
		var tab: String = tabs[i]
		var b: Button = app._button(p, "特殊" if tabs.size() > 4 and tab == "特殊物品" else tab, Rect2(310 + i * gap, 80, gap - 3, 38), func(): category = tab; selected = ""; page = 0; inventory())
		b.toggle_mode = true
		b.set_meta("tab", tab)
		b.add_theme_font_size_override("font_size",16)
		b.button_pressed = category == tab
	_actor_selector(p)
	rows = []
	gear_rows = []
	var actor := _actor()
	for slot in [7,5,2,3,4,6,0,1]:
		var id: String = actor.equipment_ids[slot]
		gear_rows.append({"key": "slot:%d" % slot, "id": id, "slot": slot, "worn": true,
			"label": "%s · %s" % [Details.slot_name(slot), "空位" if id.is_empty() else app.content.goods[id].name]})
	for id in app.session.state.inventory:
		if int(app.session.state.inventory[id]) <= 0: continue
		var goods: Dictionary = app.content.goods[id]
		var kind := int(goods.type)
		if kind in groups[category]:
			rows.append({"key": id, "id": id, "label": "%s × %d" % [goods.name, app.session.state.inventory[id]]})
	if category == "术法":
		for id in _known_spells(actor):
			var spell: Dictionary = app.content.magics[id]
			rows.append({"key": id, "id": id, "magic": true, "label": "%s · 真气 %d" % [spell.name, int(spell.get("cost_mp",0))]})
	_equipment_columns(p)
	_fill_rows()
	app._label(p,"方向键选择    Enter 查看或确认    Esc 返回    ·    双击或拖动穿脱装备",Vector2(312,584),16,Color("a6bdb0"))
	if during_battle:
		app._label(p,"换装不消耗行动",Vector2(418,88),18,Color("b6cabe"))
		app._button(p,"返回战斗指令",Rect2(24,580,266,40),app._close_inventory)
	else:
		app._button(p,"返回菜单",Rect2(24,580,266,40),app._menu)
	_bind_keys(p)


# Bind input to this panel's lifetime. A tab switch or a completed action can
# rebuild the panel, so consume events before dispatch and never reuse old focus.
class MenuKeys:
	extends Node
	var route: Callable

	func _input(event: InputEvent) -> void:
		if get_parent().is_visible_in_tree():
			route.call(event)


func _bind_keys(panel: Panel) -> void:
	var keys := MenuKeys.new()
	keys.route = _menu_input.bind(panel)
	panel.add_child(keys)
	_focus_entry()


func _menu_input(event: InputEvent, panel: Panel) -> void:
	var key: Key = KEY_NONE
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		key = KEY_ESCAPE
	elif app.has_method("_battle_key"):
		key = app._battle_key(event)
	elif event is InputEventKey and event.pressed:
		key = KEY_ENTER if event.keycode in [KEY_KP_ENTER,KEY_SPACE,KEY_E] else event.keycode
	if key not in [KEY_ENTER,KEY_ESCAPE,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN]:
		return
	var viewport := panel.get_viewport()
	var focus := viewport.gui_get_focus_owner()
	if focus != null and not panel.is_ancestor_of(focus):
		return
	viewport.set_input_as_handled()
	if event is InputEventKey and event.echo and key in [KEY_ENTER,KEY_ESCAPE]:
		return
	if key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		_scroll_details(160 if key == KEY_PAGEDOWN else -160)
	elif current_mode != "inventory":
		_trade_key(key, focus)
	elif focus != null and detail.is_ancestor_of(focus):
		_detail_key(key, focus)
	elif focus != null and focus.has_meta("entry_key"):
		_card_key(key, focus)
	else:
		_header_key(key, focus, panel)


func _focus_entry() -> void:
	for b in list.get_children() + gear_buttons:
		if b.get_meta("entry_key", "") == selected and b is Button:
			b.grab_focus()
			return


func _scroll_details(amount: int) -> void:
	var body := detail.get_node_or_null("ItemDetails") as RichTextLabel
	if body: body.get_v_scroll_bar().value += amount


func _header_key(key: Key, focus: Control, panel: Panel) -> void:
	# The desktop view adds an optional second row of equipment filters.
	var tabs: Array[Button] = []
	var filters: Array[Button] = []
	var actor := panel.get_node_or_null("PartyActor") as OptionButton
	for child in panel.get_children():
		if not child is Button or not child.toggle_mode or child == actor or child in gear_buttons:
			continue
		if child.has_meta("tab"):
			tabs.append(child)
		else:
			filters.append(child)
	if key == KEY_ESCAPE:
		_focus_entry()
	elif key == KEY_ENTER or key == KEY_DOWN:
		if focus is Button and focus != actor and not focus.disabled:
			focus.pressed.emit()
		else:
			_focus_entry()
	elif key == KEY_UP:
		var line := filters if focus in tabs and not filters.is_empty() else tabs
		for b in line:
			if b.button_pressed: b.grab_focus()
	elif actor and focus == actor:
		var index := clampi(actor_slot + (-1 if key == KEY_LEFT else 1),0,actor.item_count-1)
		if index != actor_slot:
			actor.item_selected.emit(index)
			scroll.get_parent().get_node("PartyActor").grab_focus()
	elif focus in tabs or focus in filters:
		var line := tabs if focus in tabs else filters
		var i := line.find(focus) + (-1 if key == KEY_LEFT else 1)
		if i < 0 and actor and focus in tabs:
			actor.grab_focus()
		elif i >= 0 and i < line.size():
			line[i].grab_focus()


func _card_key(key: Key, focus: Control) -> void:
	if key == KEY_ESCAPE:
		if app.session.runtime().get("combat", {}).is_empty(): app._menu()
		else: app._close_inventory()
		return
	if key == KEY_ENTER:
		_focus_detail()
		return
	var panel := scroll.get_parent() as Panel
	var slot := gear_buttons.find(focus)
	var columns: int = list.columns
	if slot >= 0:
		var line := slot % 4
		if key == KEY_UP and line == 0:
			if panel.has_node("PartyActor"): panel.get_node("PartyActor").grab_focus()
			else: _header_key(KEY_UP,focus,panel)
		elif key == KEY_RIGHT and slot >= 4:
			if rows.size(): list.get_child(mini(line * columns,rows.size()-1-page*PAGE_SIZE)).grab_focus()
			else: _header_key(KEY_UP,focus,panel)
		elif key == KEY_LEFT and slot >= 4: gear_buttons[slot-4].grab_focus()
		elif key == KEY_RIGHT: gear_buttons[slot+4].grab_focus()
		elif key == KEY_DOWN and line < 3: gear_buttons[slot+1].grab_focus()
		elif key == KEY_UP: gear_buttons[slot-1].grab_focus()
		return
	var index := page * PAGE_SIZE + focus.get_index()
	if key == KEY_LEFT and index % columns == 0:
		gear_buttons[4 + focus.get_index()/columns].grab_focus()
		return
	if key == KEY_UP and index < columns:
		_header_key(KEY_UP,focus,panel)
		return
	var step: int = {KEY_UP:-columns,KEY_DOWN:columns,KEY_LEFT:-1,KEY_RIGHT:1}[key]
	if key == KEY_DOWN and (index/columns+1)*columns >= rows.size(): return
	var target := mini(index + step,rows.size()-1)
	if target / PAGE_SIZE != page:
		selected = rows[target].key
		inventory()
	else:
		list.get_child(target % PAGE_SIZE).grab_focus()


func _focus_detail(choose := true) -> void:
	if choose:
		for b in detail.get_children():
			if b is Button and b.toggle_mode and b.button_pressed:
				b.grab_focus()
				return
	var action := detail.get_node_or_null("ItemAction") as Button
	if action and not action.disabled:
		action.grab_focus()
	elif detail.has_node("ItemDetails"):
		detail.get_node("ItemDetails").grab_focus()


func _detail_key(key: Key, focus: Control) -> void:
	var choices: Array[Button] = []
	for child in detail.get_children():
		if child is Button and child.toggle_mode: choices.append(child)
	if key == KEY_ESCAPE:
		if focus.name == "Discard": _focus_detail(false)
		elif focus in choices or choices.is_empty(): _focus_entry()
		else: _focus_detail()
	elif focus in choices:
		if key in [KEY_LEFT,KEY_RIGHT]:
			var i := choices.find(focus) + (-1 if key == KEY_LEFT else 1)
			if i >= 0 and i < choices.size(): choices[i].pressed.emit()
		elif key == KEY_UP:
			_focus_entry()
		elif key == KEY_DOWN or not detail.get_node("ItemAction").disabled:
			_focus_detail(false)
	elif key == KEY_ENTER:
		if focus is Button and not focus.disabled: focus.pressed.emit()
		else: _focus_entry()
	elif key == KEY_LEFT:
		if focus.name == "Discard": _focus_detail(false)
		else: _focus_entry()
	elif key == KEY_RIGHT and detail.has_node("Discard"):
		detail.get_node("Discard").grab_focus()
	elif key in [KEY_UP,KEY_DOWN]:
		_scroll_details(-42 if key == KEY_UP else 42)


func shop(request: Dictionary) -> void:
	current_mode = "shop"
	gear_rows = []
	var p := _shell(str(app.session.runtime().get("scene_name","商店")), "ShopBrowser")
	rows = []
	for id in request.goods:
		var goods: Dictionary = app.content.goods[id]
		rows.append({"key": id, "id": id, "label": "%s · %d 两" % [goods.name,goods.buy_price]})
	_trade_list(p)

func sale(_request: Dictionary) -> void:
	current_mode = "sale"
	gear_rows = []
	var p := _shell(str(app.session.runtime().get("scene_name","商店")) + " · 出售", "SaleBrowser")
	rows = []
	for id in app.session.state.inventory:
		var goods: Dictionary = app.content.goods[id]
		var quantity := int(app.session.state.inventory[id])
		if quantity <= 0 or not app.session.can_sell(id): continue
		rows.append({"key":id,"id":id,"label":"%s × %d · %d 两" % [goods.name,quantity,int(goods.sell_price)]})
	_trade_list(p)

func _trade_list(panel: Panel) -> void:
	trade_selecting = false
	trade_quantity = 0
	var hint: Label = app._label(panel,"",Vector2(24,100),18,Color("b6cabe"))
	hint.name = "TradeHint"
	var leave: Button = app._button(panel,"离开商店",Rect2(24,570,1008,40),_trade_back)
	leave.name = "TradeBack"
	_fill_rows()
	_bind_keys(panel)
	if rows.is_empty(): leave.grab_focus()


func _trade_back() -> void:
	if not trade_selecting:
		app._respond()
		return
	trade_selecting = false
	trade_quantity = 0
	_adjust_trade(0)
	_focus_entry()


func _trade_key(key: Key, focus: Control) -> void:
	if key == KEY_ESCAPE:
		_trade_back()
	elif trade_selecting:
		# 1.3 GAM 0x3675b adjusts the player's projected inventory.
		# Up buys one or undoes a sale, Down sells one or undoes a buy.
		if key == KEY_ENTER:
			_confirm_trade()
		elif key in [KEY_UP, KEY_DOWN]:
			_adjust_trade(1 if (key == KEY_UP) == (current_mode == "shop") else -1)
	elif focus == null:
		_focus_entry()
	elif focus.has_meta("entry_key"):
		if key == KEY_ENTER:
			_confirm_trade()
		elif key in [KEY_UP, KEY_DOWN]:
			var index := focus.get_index() + (-1 if key == KEY_UP else 1)
			if index >= 0 and index < rows.size(): list.get_child(index).grab_focus()
	elif key == KEY_ENTER and focus is Button:
		focus.pressed.emit()
	elif key == KEY_UP: _focus_entry()


func _trade_detail(goods: Dictionary, text: String) -> void:
	var price := int(goods.buy_price if current_mode == "shop" else goods.sell_price)
	if current_mode == "sale" and int(goods.type) == 14:
		text = "此卡与支线交换有关，出售会失去卡片。\n\n" + text
	var body: RichTextLabel = app._rich(detail, "%s   ·   单价 %d 两\n\n%s" % [goods.name,price,text],
		Rect2(0,0,detail.size.x,208),20)
	body.name = "ItemDetails"
	body.scroll_active = true
	if current_mode == "sale":
		# Keep this outside the normal confirmation target and the keyboard
		# focus chain. It is available only for an explicit, nonzero loss.
		var original: Button = app._button(detail, "", Rect2(0,164,detail.size.x,44), _original_sale)
		original.name = "OriginalSale"
		original.hide()
		original.focus_mode = Control.FOCUS_NONE
		original.add_theme_font_size_override("font_size", 17)
		original.add_theme_color_override("font_color", Color("ffbb90"))
		var chord := InputEventKey.new()
		chord.keycode = KEY_Y
		chord.shift_pressed = true
		original.shortcut = Shortcut.new()
		original.shortcut.events = [chord]
	var count: Label = app._label(detail,"",Vector2(218,231),19,Color("e6c786"))
	count.name = "TradeQuantity"
	count.size.x = 172
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step in [["Minimum","最少",0,-99], ["LessTen","-10",74,-10], ["LessOne","-1",148,-1],
			["AddOne","+1",392,1], ["AddTen","+10",466,10], ["Maximum","最多",540,99]]:
		var button: Button = app._button(detail,step[1],Rect2(step[2],222,68,40),_adjust_trade.bind(step[3]))
		button.name = step[0]
		button.focus_mode = Control.FOCUS_NONE
	var balance: Label = app._label(detail,"",Vector2(0,282),19,Color("e6c786"))
	balance.name = "TradeBalance"
	var reason: RichTextLabel = app._rich(detail,"",Rect2(0,320,detail.size.x,40),16)
	reason.name = "ActionReason"
	var action: Button = app._button(detail,"",Rect2(0,366,detail.size.x,42),_confirm_trade)
	action.name = "ItemAction"
	trade_selecting = false
	trade_quantity = 0
	_adjust_trade(0)


func _adjust_trade(delta: int) -> void:
	var goods: Dictionary = app.content.goods[selected]
	var buy := current_mode == "shop"
	var price := int(goods.buy_price if buy else goods.sell_price)
	var held := int(app.session.state.inventory.get(selected,0))
	var money := int(app.session.state.currency)
	var limit: int = app.session.inventory_room(selected) if buy else mini(ChapterSession.STACK_LIMIT,held)
	if buy and price > 0:
		limit = mini(limit, money / price)
	# A mouse click on a step button enters the same quantity selector.
	if delta != 0:
		trade_selecting = true
	# A previous receipt can otherwise contradict the next quote for 3.5s.
	if not buy and trade_selecting and app.toast_time > 0:
		app.toast_time = 0.
		app.toast_text = ""
		app.notice.hide()
	trade_quantity = clampi(trade_quantity + delta,0,limit)
	var total := trade_quantity * price
	var balance := money-total if buy else money+total
	var after := held+trade_quantity if buy else held-trade_quantity
	var loss := 0
	var reason := ""
	if not limit:
		reason = "银两不足。"
		if held >= ChapterSession.STACK_LIMIT: reason = "已达持有上限 99 件。"
		elif not held and not app.session.inventory_room(selected): reason = "背包已满 200 种物品。"
	elif not buy and money > ChapterSession.PAWN_LIMIT:
		reason = "现有银两已超过当铺上限 99999 两，请先消费。"
		balance = money
		after = held
	elif not buy and balance > ChapterSession.PAWN_LIMIT:
		loss = balance - ChapterSession.PAWN_LIMIT
		balance = ChapterSession.PAWN_LIMIT
		var fits := (balance - money) / price
		reason = "超出上限 %d 两，最多可售 %d 件收全款。" % [loss,fits] if fits else "无法收全款。可取消后先消费，或按原版结算。"
	if not buy:
		var original: Button = detail.get_node("OriginalSale")
		var body: RichTextLabel = detail.get_node("ItemDetails")
		if loss > 0 and not original.visible:
			original.set_meta("body_height", body.size.y)
			body.size.y = 154
		elif loss == 0 and original.visible:
			body.size.y = original.get_meta("body_height")
		original.visible = loss > 0
		original.disabled = loss == 0
		original.set_meta("loss", loss)
		original.text = "按原版出售 %d 件    实收 %d 两    放弃 %d 两    Shift+Y" % [trade_quantity,total-loss,loss] if loss else ""
	var panel := detail.get_parent()
	var hint := "上下选择商品    Enter 选择数量    Esc 离开"
	if trade_selecting:
		hint = "↑ 增加    ↓ 减少    Enter 确认购买    Esc 取消" if buy else "↓ 增加    ↑ 减少    Enter 确认出售    Esc 取消"
	if loss:
		hint = "普通出售已暂停    ↑ 减少数量    Esc 取消    点击原版出售或按 Shift+Y 接受损失"
	panel.get_node("TradeHint").text = hint
	panel.get_node("TradeBack").text = "取消选择" if trade_selecting else "离开商店"
	detail.get_node("TradeQuantity").text = "数量  %d / %d" % [trade_quantity,limit]
	detail.get_node("TradeBalance").text = "持有  %d  →  %d       银两  %d  →  %d" % [held,after,money,balance]
	for name in ["Minimum","LessTen","LessOne"]:
		detail.get_node(name).disabled = trade_quantity == 0
	for name in ["AddOne","AddTen","Maximum"]:
		detail.get_node(name).disabled = trade_quantity >= limit or (not trade_quantity and not reason.is_empty())
	detail.get_node("ActionReason").text = reason
	var action: Button = detail.get_node("ItemAction")
	action.disabled = not reason.is_empty()
	if loss:
		action.text = "未出售，按 Enter 不会扣除物品"
	elif not trade_selecting:
		action.text = "选择购买数量" if buy else "选择出售数量"
	elif trade_quantity == 0:
		action.text = "返回商品选择"
	else:
		action.text = ("确认购买" if buy else "确认出售") + " %d 件 · %d 两" % [trade_quantity,total]


func _original_sale() -> void:
	if current_mode != "sale" or not trade_selecting or trade_quantity < 1: return
	var original := detail.get_node_or_null("OriginalSale") as Button
	if not original or original.disabled or not original.is_visible_in_tree(): return
	_confirm_trade(int(original.get_meta("loss")))


func _confirm_trade(accepted_loss := 0) -> void:
	var action: Button = detail.get_node("ItemAction")
	if action.disabled and accepted_loss == 0: return
	if not trade_selecting:
		trade_selecting = true
		_adjust_trade(0)
		action.grab_focus()
		return
	if trade_quantity == 0:
		_trade_back()
		return
	var buy := current_mode == "shop"
	var id := selected
	var quantity := trade_quantity
	var goods: Dictionary = app.content.goods[id]
	var result: Dictionary = app.session.shop_buy(id,quantity) if buy else app.session.shop_sell(id,quantity,accepted_loss)
	if not result.ok:
		app._toast(app._action_failure_message(str(result.error)))
	elif buy:
		app._toast("已购买 %s × %d，花费 %d 两" % [goods.name,quantity,int(goods.buy_price)*quantity])
	elif accepted_loss:
		app._toast("按原版出售 %s × %d，实收 %d 两，放弃 %d 两" % [goods.name,quantity,int(goods.sell_price)*quantity-accepted_loss,accepted_loss])
	else:
		app._toast("已出售 %s × %d，银两 %d" % [goods.name,quantity,app.session.state.currency])
	if buy:
		shop(app.session.request())
	else:
		sale(app.session.request())


func battle(kind: String) -> void:
	target_slot = clampi(target_slot,0,app.session.runtime().combat.party.size()-1)
	current_mode = kind
	gear_rows = []
	var p := _shell("战斗 · 术法" if kind == "magic" else "战斗 · 道具", "BattleSelection")
	app._label(p,"选择后查看效果与目标；确认才消耗行动。",Vector2(24,100),18,Color("b6cabe"))
	rows = []
	var options: Dictionary = app.session.combat_actions()
	var ids: Array = _known_spells(app.session.runtime().combat.party[int(options.actor)]) if kind == "magic" else app.session.state.inventory.keys()
	for id in ids:
		var definition: Dictionary = app.content.magics[id] if kind == "magic" else app.content.goods[id]
		if kind != "magic" and (int(app.session.state.inventory[id]) <= 0 or int(definition.type) not in [7,8,9,10,11,12]): continue
		rows.append({"key": id, "id": id, "magic": kind == "magic", "label": "%s · %s" % [definition.name, "真气 %d" % int(definition.get("cost_mp",0)) if kind == "magic" else "× %d" % int(app.session.state.inventory[id])]})
	_fill_rows()
	app._button(p,"返回战斗指令",Rect2(24,570,1008,40),func(): app.token = ""; app._refresh())

func _shell(title: String, node_name: String) -> Panel:
	app._clear_overlay()
	gear_buttons.clear()
	var p: Panel = app._panel(Rect2(32,32,1056,626))
	p.name = node_name
	app._label(p,title,Vector2(24,18),28,Color("e6c786"))
	var actor := _actor()
	app._label(p,"%s · 等级 %d   银两 %d" % [actor.name,actor.level,app.session.state.currency],Vector2(265,24),18,Color("c4cbb7"))
	app._label(p,"生命  %d / %d   真气  %d / %d" % [actor.hp,actor.max_hp,actor.mp,actor.max_mp],Vector2(660,24),18,Color("c4dbb2"))
	app._label(p,"攻击 %d   防御 %d   身法 %d   灵力 %d   吉运 %d" % [actor.attack,actor.defense,actor.speed,actor.lingli,actor.get("luck",0)],Vector2(24,62),18,Color("b6cabe"))
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.position = Vector2(24,148)
	scroll.size = Vector2(376,400)
	p.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",6)
	scroll.add_child(list)
	detail = Control.new()
	detail.position = Vector2(424,148)
	detail.size = Vector2(608,400)
	p.add_child(detail)
	return p

func _inventory_shell() -> Panel:
	app._clear_overlay()
	app.pending_move = Vector2i.ZERO
	gear_buttons.clear()
	var p: Panel = app._panel(Rect2(24,20,1072,644))
	p.name = "InventoryBrowser"
	browser_token = p.get_instance_id()
	var backdrop: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	backdrop.bg_color = Color("122c32")
	p.add_theme_stylebox_override("panel",backdrop)
	app._label(p,"行 囊",Vector2(24,18),28,Color("e6c786"))
	app._label(p,"银两  %d" % int(app.session.state.currency),Vector2(738,26),19,Color("e6c786"))
	app._button(p,"关闭  B",Rect2(932,18,112,38),app._close_inventory)
	_section(p,Rect2(16,72,282,486))
	_section(p,Rect2(304,128,410,430))
	_section(p,Rect2(724,72,332,486))
	app._label(p,"物品详情",Vector2(740,90),20,Color("e6c786"))
	scroll = BagDrop.new()
	scroll.name = "BagGrid"
	scroll.position = Vector2(314,140)
	scroll.size = Vector2(390,344)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.accept_drop = _can_drop
	scroll.apply_drop = func(data: Variant, slot: int): _drop.call_deferred(data,slot)
	p.add_child(scroll)
	list = GridContainer.new()
	list.columns = 5
	list.add_theme_constant_override("h_separation",6)
	list.add_theme_constant_override("v_separation",6)
	scroll.add_child(list)
	detail = Control.new()
	detail.position = Vector2(740,130)
	detail.size = Vector2(300,414)
	p.add_child(detail)
	previous_page = app._button(p,"上一页",Rect2(316,508,86,34),func(): _change_page(-1))
	previous_page.name = "PreviousPage"
	next_page = app._button(p,"下一页",Rect2(610,508,86,34),func(): _change_page(1))
	next_page.name = "NextPage"
	page_label = app._label(p,"",Vector2(408,514),16,Color("d6d5b9"))
	page_label.size.x = 196
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return p

func _equipment_columns(p: Panel) -> void:
	var actor := _actor()
	app._label(p,"%s  ·  等级 %d" % [actor.name,actor.level],Vector2(32,132),19,Color("e6c786"))
	var portrait := TextureRect.new()
	portrait.name = "EquipmentPortrait"
	portrait.position = Vector2(100,220)
	portrait.size = Vector2(114,172)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture = load("res://assets/chapter3/native/yuan_south_1.png" if str(actor.id) == "3:1:3" else "res://assets/chapter2/native/xiaomei_south_0.png" if str(actor.id) == "3:1:2" else "res://assets/chapter1/native/hero_south_0.png")
	p.add_child(portrait)
	for i in range(gear_rows.size()):
		var row: Dictionary = gear_rows[i]
		var b := _card(row,Vector2(64,66))
		b.name = "EquipmentSlot%d" % int(row.slot)
		b.position = Vector2(28 if i < 4 else 220,166+(i%4)*72)
		p.add_child(b)
		gear_buttons.append(b)
	var bars: Array = [["生命",actor.hp,actor.max_hp,"739e79"],["真气",actor.mp,actor.max_mp,"618dba"]]
	for i in bars.size():
		var values: Array = bars[i]
		var bar := ProgressBar.new()
		bar.position = Vector2(163,471+i*26)
		bar.max_value = maxi(1,int(values[2]))
		bar.value = int(values[1])
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var track := StyleBoxFlat.new()
		track.bg_color = Color("10292a")
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(values[3])
		bar.add_theme_stylebox_override("background",track)
		bar.add_theme_stylebox_override("fill",fill)
		p.add_child(bar)
		bar.size = Vector2(121,7)
		var label: Label = app._label(p,"%s  %d / %d" % [values[0],values[1],values[2]],Vector2(34,463+i*26),14,Color("f1e9ce"))
		label.add_theme_color_override("font_outline_color",Color("081f27"))
		label.add_theme_constant_override("outline_size",3)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app._label(p,"攻击 %d   防御 %d   身法 %d" % [actor.attack,actor.defense,actor.speed],Vector2(30,509),15,Color("d4d7be"))
	app._label(p,"灵力 %d   吉运 %d" % [actor.lingli,actor.get("luck",0)],Vector2(30,531),15,Color("a8c4b2"))

func _card(row: Dictionary, dimensions: Vector2) -> Button:
	var b := Cell.new()
	b.entry = row
	b.owner_token = browser_token
	b.activate = _activate_card
	b.accept_drop = _can_drop
	b.apply_drop = func(data: Variant, slot: int): _drop.call_deferred(data,slot)
	b.custom_minimum_size = dimensions
	b.size = dimensions
	b.toggle_mode = true
	b.set_meta("entry_key",row.key)
	b.tooltip_text = row.label
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("203b3b")
	normal.border_color = Color("4b6e62")
	normal.set_border_width_all(1)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("304b44")
	hover.border_color = Color("d9ba7c")
	var pressed: StyleBoxFlat = hover.duplicate()
	pressed.set_border_width_all(2)
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",pressed)
	b.add_theme_stylebox_override("hover_pressed",pressed)
	b.add_theme_stylebox_override("focus",pressed)
	var id := str(row.id)
	var worn := bool(row.get("worn",false))
	var magic := bool(row.get("magic",false))
	var definition: Dictionary = (app.content.magics[id] if magic else app.content.goods[id]) if not id.is_empty() else {}
	var kind := int(definition.get("type",{7:1,5:2,3:3,6:4,2:5,0:6,1:6,4:7}.get(int(row.get("slot",-1)),0)))
	b.icon_texture = Icons.texture(kind,magic,str(definition.get("name","")))
	var icon := TextureRect.new()
	icon.texture = b.icon_texture
	icon.position = Vector2((dimensions.x-40)/2,6)
	icon.size = Vector2(40,40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if id.is_empty(): icon.modulate = Color(1,1,1,0.23)
	b.add_child(icon)
	var label := Label.new()
	label.text = Details.slot_name(int(row.slot)) if worn else str(definition.get("name",""))
	label.position = Vector2(3,dimensions.y-23)
	label.size = Vector2(dimensions.x-6,20)
	label.add_theme_font_size_override("font_size",13 if worn or label.text.length() > 4 else 14)
	label.add_theme_color_override("font_color",Color("dcd9bf"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(label)
	if not worn and not magic:
		var quantity: Label = app._label(b,str(int(app.session.state.inventory.get(id,0))),Vector2(dimensions.x-27,1),13,Color("f5e4b6"))
		quantity.size.x = 22
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func(): _select_card(row))
	b.focus_entered.connect(func():
		if selected != row.key: _select_card(row))
	return b

func _select_card(row: Dictionary) -> void:
	selected = row.key
	if bool(row.get("worn",false)) and int(row.slot) in [0,1]: accessory_slot = int(row.slot)
	_update_selection()
	_show_detail(row)

func _activate_card(row: Dictionary) -> void:
	_select_card(row)
	# Medicines and magic retain explicit target/confirmation; double-click only wears gear.
	if bool(row.get("magic",false)) or str(row.id).is_empty(): return
	if int(app.content.goods[row.id].type) not in range(1,8): return
	var action := detail.get_node_or_null("ItemAction") as Button
	if action != null and not action.disabled: action.pressed.emit()

func _can_drop(data: Variant, slot: int) -> bool:
	if not data is Dictionary or int(data.get("inventory_owner",0)) != browser_token: return false
	if not app.overlay.has_node("InventoryBrowser") or app.overlay.get_node("InventoryBrowser").get_instance_id() != browser_token: return false
	var row: Dictionary = data.get("entry",{})
	var id := str(row.get("id",""))
	if id.is_empty() or not app.content.goods.has(id) or int(app.content.goods[id].type) not in range(1,8): return false
	if bool(row.get("worn",false)):
		return slot == -1 and str(_actor().equipment_ids[int(row.slot)]) == id and bool(Details.equipment_preview(app.content,_actor(),app.session.state.inventory,"",int(row.slot)).ok)
	return slot >= 0 and bool(Details.equipment_preview(app.content,_actor(),app.session.state.inventory,id,slot).ok)

func _drop(data: Variant, slot: int) -> void:
	if not _can_drop(data,slot): return
	var row: Dictionary = data.entry
	var removing := bool(row.get("worn",false))
	var actual_slot := int(row.slot) if removing else slot
	var result: Dictionary = app.session.equip("" if removing else str(row.id),actual_slot,actor_slot)
	if result.ok:
		selected = str(row.id) if removing else "slot:%d" % actual_slot
		app._toast(("已卸下 " if removing else "已装备 ")+str(app.content.goods[row.id].name))
		inventory()
	else: app._toast(app._action_failure_message(str(result.error)))

func _change_page(delta: int) -> void:
	var target := clampi(page+delta,0,maxi(0,ceili(float(rows.size())/PAGE_SIZE)-1))
	if target == page: return
	page = target
	selected = str(rows[page*PAGE_SIZE].key)
	inventory()

func _section(parent: Control, rect: Rect2) -> void:
	var background := Panel.new()
	background.position = rect.position
	background.size = rect.size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("183b3c")
	style.border_color = Color("3b6460")
	style.set_border_width_all(1)
	background.add_theme_stylebox_override("panel",style)
	parent.add_child(background)
	parent.move_child(background,0)

func _update_selection() -> void:
	for child in list.get_children() + gear_buttons:
		if child is Button and child.has_meta("entry_key"): child.set_pressed_no_signal(child.get_meta("entry_key") == selected)

func _fill_rows() -> void:
	var found := false
	for row in rows + gear_rows:
		if row.key == selected: found = true
	if not found: selected = str(rows[0].key) if not rows.is_empty() else str(gear_rows[0].key) if not gear_rows.is_empty() else ""
	if current_mode == "inventory":
		page = clampi(page,0,maxi(0,ceili(float(rows.size())/PAGE_SIZE)-1))
		for i in rows.size():
			if rows[i].key == selected: page = i / PAGE_SIZE
		for i in PAGE_SIZE:
			var index := page*PAGE_SIZE+i
			if index < rows.size():
				var row: Dictionary = rows[index]
				var b := _card(row,Vector2(72,80))
				b.name = "Entry%d" % index
				list.add_child(b)
				if row.key == selected: _show_detail(row)
			else:
				var blank := Panel.new()
				blank.custom_minimum_size = Vector2(72,80)
				blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var style := StyleBoxFlat.new()
				style.bg_color = Color("173334")
				style.border_color = Color("2b4c47")
				style.set_border_width_all(1)
				blank.add_theme_stylebox_override("panel",style)
				list.add_child(blank)
		page_label.text = "%d / %d 页 · %d 种" % [page+1,maxi(1,ceili(float(rows.size())/PAGE_SIZE)),rows.size()]
		previous_page.disabled = page == 0
		next_page.disabled = (page+1)*PAGE_SIZE >= rows.size()
		_update_selection()
		for row in gear_rows:
			if row.key == selected: _show_detail(row)
		if rows.is_empty(): app._label(scroll.get_parent(),"此分类暂无物品",Vector2(436,486),15,Color("a8bcb0"))
		return
	for row in rows:
		var b := Button.new()
		b.text = row.label
		b.name = "Entry%d" % list.get_child_count()
		b.set_meta("entry_key",row.key)
		b.custom_minimum_size = Vector2(scroll.size.x - 24,48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.button_pressed = row.key == selected
		b.pressed.connect(func():
			selected = row.key
			_update_selection()
			_show_detail(row))
		b.focus_entered.connect(func():
			if selected != row.key:
				selected = row.key
				_update_selection()
				_show_detail(row))
		list.add_child(b)
		if row.key == selected:
			_show_detail(row)
			scroll.call_deferred("ensure_control_visible",b)
	_update_selection()
	for row in gear_rows:
		if row.key == selected: _show_detail(row)
	if rows.is_empty() and gear_rows.is_empty(): app._label(detail,"这个分类暂无物品。",Vector2(0,0),21,Color("c4cbb7"))

func _show_detail(row: Dictionary) -> void:
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	var id := str(row.id)
	if id.is_empty():
		app._rich(detail,"%s · 空位\n\n在背包格子里选择装备，查看替换效果。" % Details.slot_name(int(row.slot)),Rect2(0,0,detail.size.x,250),21)
		return
	var magic := bool(row.get("magic",false))
	var definition: Dictionary = app.content.magics[id] if magic else app.content.goods[id]
	var kind := int(definition.type)
	var text: String = Details.magic_text(definition) if magic else Details.goods_text(definition)
	if not magic:
		text += "\n\n行囊数量：%d" % int(app.session.state.inventory.get(id,0))
		if kind in range(1,8): text += "\n" + Details.usable_actors_text(app.content,definition)
	var action := ""
	var enabled := true
	var reason := ""
	var invoke := Callable()
	if current_mode == "inventory" and not magic and kind in range(1,8):
		var removing := bool(row.get("worn",false))
		var slot := int(row.slot) if removing else (accessory_slot if kind == 6 else -1)
		var preview: Dictionary = Details.equipment_preview(app.content,_actor(),app.session.state.inventory,"" if removing else id,slot)
		var note := Details.gear_note(definition)
		var title := "卸下预览" if removing else "替换预览"
		if not note.is_empty():
			text = text.trim_prefix(note + "\n")
			title = note + "\n" + title
		text = title + "\n" + str(preview.get("text","")) + "\n\n物品说明\n" + text
		enabled = bool(preview.ok)
		if not enabled: reason = app._action_failure_message(str(preview.get("error","")))
		if kind == 6 and not removing:
			for i in range(2):
				var choice: Button = app._button(detail,"佩饰 %d%s" % [i+1," · 已选" if accessory_slot == i else ""],Rect2(i*(detail.size.x+8)/2,290,(detail.size.x-8)/2,34),func():
					accessory_slot = i
					_show_detail(row)
					_focus_detail())
				choice.name = "Accessory%d" % i
				choice.toggle_mode = true
				choice.button_pressed = accessory_slot == i
		action = "卸下装备" if removing else "装备到此位置"
		invoke = func():
			var result: Dictionary = app.session.equip("" if removing else id,slot,actor_slot)
			if result.ok: selected = id if removing else "slot:%d" % preview.slot
			app._toast(("已卸下 " if removing else "已装备 ")+str(definition.name) if result.ok else app._action_failure_message(str(result.error)))
			inventory()
	elif current_mode == "inventory" and not magic and kind == 13:
		enabled = app.content.event_address(app.session.runtime().script,255) > 0
		action = "使用"+str(definition.name)
		reason = "" if enabled else "此处无法使用该道具。"
		text += "\n\n可从设有归途的迷宫离开。" if enabled else "\n\n此处无法使用。"
		invoke = func():
			var result: Dictionary = app.session.field_use(id)
			if result.ok: app._close_inventory()
			else: app._toast(app._action_failure_message(str(result.error)))
	elif current_mode == "inventory":
		var field_allowed := kind in [3,4] if magic else kind in [9,10,11]
		action = "施展术法" if magic else "使用 1 件"
		if field_allowed:
			var preview := _field_preview(id,magic)
			enabled = bool(preview.ok)
			reason = str(preview.reason)
			text += ("\n\n施法者："+str(_actor().name) if magic else "") + "\n\n"+str(preview.text)
			invoke = func():
				var before := _party().duplicate(true)
				var result: Dictionary = app.session.field_magic(id,target_slot,actor_slot) if magic else app.session.field_use(id,target_slot)
				app._toast(str(definition.name)+"："+_vital_changes(before,_party()) if result.ok else app._action_failure_message(str(result.error)))
				inventory()
			_targets(row,false)
		else:
			enabled = false
			reason = "剧情物品由剧情使用，可在这里查看说明。" if kind == 14 else "此物品有特殊用途，探索时不能直接使用。" if kind == 13 else "战斗中使用；进入战斗后在指令菜单选择。"
	elif current_mode in ["shop", "sale"]:
		_trade_detail(definition, text)
		return
	else:
		var options: Dictionary = app.session.combat_actions()
		var help := kind in [2,3,4] if magic else kind in [9,10,11,12]
		var actor: Dictionary = app.session.runtime().combat.party[int(options.actor)]
		enabled = id in options.magic_ids if magic else id in options.goods_ids
		if magic and not enabled: reason = "封魔中，无法施法。" if actor.status.has("seal") else "真气不足。"
		elif not magic and not enabled: reason = "本轮剩余物品已由其他队员选用。"
		var target: Dictionary = app.session.runtime().combat.party[target_slot] if help else app.session.runtime().combat.enemies[app.battle_target]
		text += "\n\n当前目标：%s · 生命 %d / %d" % [target.name,target.hp,target.max_hp]
		if magic: text += "\n施法者真气：%d / %d" % [actor.mp,actor.max_mp]
		if not magic and kind == 7: text += "\n投掷会消耗行囊中的这件武器。"
		action = "确认施法" if magic else "确认使用" if help else "确认投掷"
		invoke = func():
			var command := {"type":"magic" if magic else "item" if help else "throw","target":target_slot if help else app.battle_target}
			command["magic_id" if magic else "goods_id"] = id
			app._do_combat(command)
		_targets(row,not help)
	var is_grid := current_mode == "inventory"
	if is_grid:
		var icon := TextureRect.new()
		icon.texture = Icons.texture(kind,magic,str(definition.get("name","")))
		icon.position = Vector2(0,0)
		icon.size = Vector2(48,48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		detail.add_child(icon)
		app._label(detail,str(definition.name),Vector2(60,0),22,Color("e8cd94"))
		app._label(detail,"术法" if magic else Details.goods_kind_name(definition),Vector2(60,30),15,Color("9fb9ab"))
	var body: RichTextLabel = app._rich(detail,("" if is_grid else str(definition.name)+"\n\n")+text,Rect2(0,62 if is_grid else 0,detail.size.x,216 if is_grid else 278),17 if is_grid else 20)
	body.name = "ItemDetails"
	body.scroll_active = true
	if is_grid:
		body.focus_mode = Control.FOCUS_ALL
		body.add_theme_constant_override("line_separation",4)
	var explanation: RichTextLabel = app._rich(detail,reason,Rect2(0,326,detail.size.x,46),16)
	explanation.name = "ActionReason"
	if is_grid:
		explanation.add_theme_constant_override("line_separation",2)
		explanation.add_theme_font_size_override("normal_font_size",15)
	var button: Button = app._button(detail,action,Rect2(0,376,detail.size.x,40),func(): if invoke.is_valid(): invoke.call())
	button.name = "ItemAction"
	button.disabled = not enabled

func _targets(row: Dictionary, enemies: bool) -> void:
	var party: Array = app.session.runtime().combat.enemies if enemies else (_party() if current_mode == "inventory" else app.session.runtime().combat.party)
	if party.size() <= 1: return
	var width := (detail.size.x - 8 * (party.size()-1)) / party.size()
	for i in range(party.size()):
		if enemies and int(party[i].hp) <= 0: continue
		var chosen: bool = (app.battle_target if enemies else target_slot) == i
		var b: Button = app._button(detail,("◆ " if chosen else "")+str(party[i].name),Rect2(i*(width+8),290,width,34),func():
			if enemies: app.battle_target = i
			else: target_slot = i
			_show_detail(row)
			_focus_detail())
		b.name = "Target%d" % i
		b.toggle_mode = true
		b.button_pressed = chosen
		b.add_theme_font_size_override("font_size",16)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _actor_selector(p: Panel) -> void:
	if app.session.state.party.size() <= 1:
		app._label(p,"身上装备",Vector2(30,94),20,Color("e6c786"))
		return
	var choice := OptionButton.new()
	choice.name = "PartyActor"
	choice.position = Vector2(30,82)
	choice.size = Vector2(254,32)
	choice.add_theme_font_size_override("font_size",18)
	choice.get_popup().add_theme_font_size_override("font_size",18)
	for actor in _party(): choice.add_item(str(actor.name))
	choice.select(actor_slot)
	choice.item_selected.connect(func(index: int):
		actor_slot = index
		target_slot = index
		if not selected.begins_with("slot:"): selected = ""
		inventory())
	p.add_child(choice)

func _actor() -> Dictionary:
	if current_mode in ["magic","item"]: return app.session.runtime().combat.party[int(app.session.combat_actions().actor)]
	return app.session.state.actors[app.session.state.party[clampi(actor_slot,0,app.session.state.party.size()-1)]]

func _party() -> Array:
	var party: Array = []
	for id in app.session.state.party: party.append(app.session.state.actors[id])
	return party

func _known_spells(actor: Dictionary) -> Array:
	var driver = preload("res://src/chapter1/chapter_combat.gd").new()
	driver.configure({"magic_chains_by_id":app.content.data.magic_chains_by_id})
	return driver._known_magics(actor)

func _field_preview(id: String, magic: bool) -> Dictionary:
	var driver = app.session._combat_driver()
	var party := _party()
	target_slot = clampi(target_slot,0,party.size()-1)
	var result: Dictionary = driver.use_field_magic(party,actor_slot,id,target_slot) if magic else driver.use_field_item(party,app.session.state.inventory,id,target_slot)
	if not result.ok: return {"ok":false,"reason":app._action_failure_message(str(result.error)),"text":"当前目标："+str(party[target_slot].name)}
	var text := _vital_changes(party,result.party)
	var effective := false
	for i in range(party.size()):
		for key in ["hp","max_hp","max_mp","attack","defense","speed","lingli","luck","status"] + ([] if magic else ["mp"]):
			if party[i].get(key,{} if key == "status" else 0) != result.party[i].get(key,{} if key == "status" else 0): effective = true
	return {"ok":effective,"reason":"" if effective else "当前目标无需此效果，未消耗物品或真气。","text":"使用预览 · "+str(party[target_slot].name)+"\n"+text}

func _vital_changes(before: Array, after: Array) -> String:
	var changes: Array[String] = []
	for i in range(before.size()):
		for pair in [["hp","生命"],["mp","真气"],["max_hp","生命上限"],["max_mp","真气上限"],["attack","攻击"],["defense","防御"],["speed","身法"],["lingli","灵力"],["luck","吉运"]]:
			if int(before[i].get(pair[0],0)) != int(after[i].get(pair[0],0)): changes.append("%s%s %d → %d" % [(str(before[i].name)+" · ") if before.size() > 1 else "",pair[1],before[i].get(pair[0],0),after[i].get(pair[0],0)])
		for status in before[i].get("status",{}):
			if not after[i].get("status",{}).has(status): changes.append("解除"+str({"poison":"中毒","seal":"封魔","sleep":"睡眠","confusion":"混乱"}.get(status,status)))
	return "；".join(changes) if not changes.is_empty() else "当前状态无需恢复。"
