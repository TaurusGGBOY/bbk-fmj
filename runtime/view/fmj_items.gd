extends "res://src/chapter1/chapter_item_menu.gd"
## The field, party portrait and battle status all address the same equipment.
## A highlighted item never writes back. The session owns every transaction.
const Ink = preload("res://view/fmj_ink.gd")
const PARTS := [4,7,5,6,2,3,0,1]
const PART_KIND := [6,6,5,3,7,2,4,1]
const TABS := ["药品","装备","暗器","特殊物品","任务","术法"]
const TINT := Color("d3dbe6")
const WARNING := Color("ffb69d")
const GAIN := Color("8ee3cb")
var group := 0
var prior_tab := {}
var section_memory := {}
var spent := ""
var combat := false
var tabs: Array[Button] = []
var filters: Array[Button] = []
var last_slot := 4
var last_piece := ""
var selected_line := 0
var _restore_scroll := 0
var _active_tab: Button
var _status_line: Label
var _action: Button
var _selector: Array[Button] = []
var _at_counter := false


func open(tab: String, actor: int, id: String) -> void:
	prior_tab.clear()
	section_memory.clear()
	spent = ""
	selected = id
	actor_slot = actor
	target_slot = actor
	category = tab
	last_slot = int(id.get_slice(":",1)) if id.begins_with("slot:") else 4
	last_piece = "" if id.begins_with("slot:") else id
	accessory_slot = last_slot if last_slot in [0,1] else 0
	selected_line = 0
	group = 0
	_restore_scroll = 0
	inventory()


func _inventory_tabs() -> Dictionary:
	return {
		"装备": [[1,2,3,4,5,6,7],[7],[1,2,3,4,5],[6]][group],
		"药品": [9,10,11], "暗器": [8], "特殊物品": [12,13], "任务": [14], "术法": []
	}


func _known_spells(actor: Dictionary) -> Array:
	return app.session._combat_driver()._known_magics(actor)


func _save_context() -> Dictionary:
	return {"tab":category,"actor":actor_slot,"target":target_slot,"id":selected,"group":group,
		"line":selected_line,"part":last_slot,"accessory":accessory_slot,"piece":last_piece,
		"y":scroll.scroll_vertical if is_instance_valid(scroll) else 0}


func _restore_context(c: Dictionary) -> void:
	category = c.tab
	selected = c.id
	actor_slot = c.actor
	target_slot = c.target
	group = c.group
	last_slot = c.part
	last_piece = c.piece
	accessory_slot = c.accessory
	selected_line = c.line
	_restore_scroll = c.y
	spent = ""
	inventory()


func _switch_tab(tab: String) -> void:
	if tab == category:
		_focus_entry()
		return
	var c := _save_context()
	section_memory[category] = c
	prior_tab = c if tab == "装备" else {}
	if section_memory.has(tab):
		_restore_context(section_memory[tab])
		return
	category = tab
	selected = ""
	spent = ""
	selected_line = 0
	group = 0
	_restore_scroll = 0
	inventory()


func _back() -> void:
	if category == "装备" and not prior_tab.is_empty():
		var c := prior_tab
		prior_tab = {}
		section_memory[category] = _save_context()
		_restore_context(c)
	else:
		app._close_inventory()


func _filter(index: int) -> void:
	if group != index:
		group = index
		spent = ""
		selected = ""
		selected_line = 0
		_restore_scroll = 0
		inventory()
	else:
		_focus_entry()


func _switch_actor(index: int) -> void:
	if app.session.state.party.size() == 1:
		return
	_restore_scroll = scroll.scroll_vertical
	actor_slot = posmod(index,app.session.state.party.size())
	if category != "装备" and category != "术法":
		target_slot = actor_slot
	if category == "术法" and selected not in _known_spells(_actor()):
		selected = ""
		selected_line = 0
		_restore_scroll = 0
	inventory()


func _slot_for(id: String) -> int:
	var kind := int(app.content.goods[id].type)
	return accessory_slot if kind == 6 else PART_KIND.find(kind)


func inventory() -> void:
	current_mode = "inventory"
	_at_counter = false
	combat = not app.session.runtime().get("combat",{}).is_empty()
	if combat:
		category = "装备"
		prior_tab.clear()
	actor_slot = clampi(actor_slot,0,app.session.state.party.size()-1)
	target_slot = clampi(target_slot,0,app.session.state.party.size()-1)
	var gear := category == "装备"
	var magic := category == "术法"
	var a := _actor()
	rows = []
	gear_rows = []
	gear_buttons.clear()
	tabs.clear()
	filters.clear()
	_active_tab = null
	_action = null
	_selector.clear()
	if gear:
		for part in PARTS:
			var id: String = a.equipment_ids[part]
			gear_rows.append({"key":"slot:%d"%part,"id":id,"slot":part,"worn":true,"label":Details.slot_name(part)})
	if magic:
		for id in _known_spells(a):
			var spell: Dictionary = app.content.magics[id]
			rows.append({"key":id,"id":id,"magic":true,"label":spell.name})
	else:
		var groups := _inventory_tabs()
		for id in app.session.state.inventory:
			if int(app.session.state.inventory[id]) <= 0:
				continue
			var item: Dictionary = app.content.goods[id]
			if int(item.type) in groups[category]:
				rows.append({"key":id,"id":id,"label":item.name})
	var p: Panel = app.pages._page("InventoryBrowser")
	browser_token = p.get_instance_id()
	if gear or magic:
		Ink.shade(p,[Color("0f1227d4"),Color("171e30d4"),Color("11172be4"),Color("11162aea"),Color("151727eb"),Color("171931f9")])
		var art: TextureRect = app.pages._portrait(p,a.id,Rect2(81,67,264,264) if gear else Rect2(-105,93,473,473))
		art.name = "EquipmentPortrait" if gear else "Caster"
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://view/fmj_portrait_fade.gdshader")
		mat.set_shader_parameter("fade_y",Vector2(99,161) if gear else Vector2(198,324))
		mat.set_shader_parameter("edge",art.size.x)
		art.material = mat
	else:
		Ink.shade(p,[Color("11162cec"),Color("11182bdf"),Color("121a2bc9"),Color("241e2edc"),Color("1b1726eb"),Color("171a31ed")])
	Ink.shade(p,[Color("14152b00"),Color("11152af6")],true,Rect2(0,480,1120,240))
	var heading := "换装" if gear else "术法" if magic else "行囊"
	Ink.label(p,heading,Rect2(42,19,158,72),41,Ink.LIGHT,Ink.BRUSH)
	if combat:
		Ink.label(p,"战斗中换装不消耗行动",Rect2(218,31,532,47),19,TINT)
	else:
		for i in TABS.size():
			var tab := str(TABS[i])
			var b: Button = app._button(p,"特殊" if i==3 else tab,Rect2(218+79*i,35,75,45),_switch_tab.bind(tab))
			b.name = "Tab%d" % i
			b.set_meta("tab",tab)
			b.toggle_mode = true
			b.set_pressed_no_signal(category==tab)
			if category == tab:
				_active_tab = b
			tabs.append(b)
	if gear or magic:
		app.pages.actor_tabs(p,actor_slot,Vector2(709,34),_switch_actor)
	elif not magic:
		Ink.number(p,"%d 两" % app.session.state.currency,Rect2(830,25,231,61),24,Ink.LIGHT)
	if gear:
		_equipment_columns(p)
		_columns(p,Rect2(344,166,269,431),Rect2(645,105,430,507))
	elif magic:
		Ink.label(p,a.name,Rect2(36,387,290,78),40,Ink.LIGHT,Ink.SERIF)
		app.pages._vitals(p,a,Vector2(40,476),228,50)
		Ink.label(p,"已习得   %d 招" % rows.size(),Rect2(342,107,218,44),19,TINT)
		Ink.number(p,"真气",Rect2(512,107,87,44),17,TINT)
		_columns(p,Rect2(335,158,279,426),Rect2(649,112,427,501))
	else:
		Ink.label(p,category,Rect2(46,110,263,46),23,TINT,Ink.SERIF)
		Ink.number(p,"持有",Rect2(311,113,94,42),16,TINT)
		_columns(p,Rect2(34,162,392,426),Rect2(486,109,585,502))
	_fill_rows()
	var caption := "返回行囊" if not prior_tab.is_empty() else "返回战斗" if combat else "返回"
	app.pages._back_button(p,_back,caption,924,623)
	var keyboard := "上下选择    Tab 换类    回车查看    PgUp / PgDn 读说明    Esc 返回"
	var pad := "方向键选择    A 查看    B 返回"
	if gear:
		keyboard = "左右切换穿戴与行囊    上下选择    Q / R 换人    回车预览    Esc 返回"
		pad = "左右切换穿戴与行囊    肩键换人    A 预览    B 返回"
	elif magic:
		keyboard = "上下选择    Q / R 换人    回车选对象    PgUp / PgDn 读说明    Esc 返回"
		pad = "方向键选择    肩键换人    A 选对象    B 返回"
	_status_line = app._hint(p,Rect2(40,630,875,38),keyboard,pad,"点选装备查看变化，可拖动或双击穿脱" if gear else "点选后查看详情，滑动阅读长说明")
	_bind_keys(p)
	if not spent.is_empty() or selected.is_empty():
		if _active_tab:
			_active_tab.grab_focus()
		else:
			p.get_node("Back").grab_focus()





func _equipment_columns(p: Panel) -> void:
	Ink.label(p,_actor().name,Rect2(38,132,170,49),24,Ink.LIGHT,Ink.SERIF)
	for i in gear_rows.size():
		var row: Dictionary = gear_rows[i]
		var b := _card(row,Vector2(286,47))
		b.name = "EquipmentSlot%d" % row.slot
		b.position = Vector2(29,223+48*i)
		gear_buttons.append(b)
		p.add_child(b)
	for i in 4:
		var b: Button = app._button(p,["全部","武器","防具","佩饰"][i],Rect2(341+i*68,109,65,43),_filter.bind(i))
		b.name = "Group%d" % i
		b.toggle_mode = true
		b.set_pressed_no_signal(i==group)
		b.add_theme_font_size_override("font_size",17)
		filters.append(b)


func _columns(p: Panel, left: Rect2, right: Rect2) -> void:
	scroll = BagDrop.new()
	scroll.name = "Items"
	scroll.accept_drop = _can_drop
	scroll.apply_drop = func(data: Variant,slot: int): _drop.call_deferred(data,slot)
	scroll.position = left.position
	scroll.size = left.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	p.add_child(scroll)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation",1)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	detail = Control.new()
	detail.name = "Preview"
	detail.position = right.position
	detail.size = right.size
	p.add_child(detail)


func _card(row: Dictionary, dimensions: Vector2) -> Button:
	var b := Cell.new()
	b.entry = row
	b.owner_token = browser_token
	b.custom_minimum_size = dimensions
	b.size = dimensions
	b.toggle_mode = true
	b.set_meta("entry_key",row.key)
	Ink.button(b,false,"line")
	var worn := bool(row.get("worn",false))
	var magic := bool(row.get("magic",false))
	var item: Dictionary = app.content.magics[row.id] if magic else app.content.goods.get(row.id,{})
	var kind := int(item.get("type",PART_KIND[int(row.get("slot",0))]))
	var n := str(item.get("name","空位"))
	b.icon_texture = Icons.texture(kind,magic,n)
	var width := dimensions.x
	var h := dimensions.y
	var img := Ink.picture(b,b.icon_texture,Rect2(9,(h-34)/2,34,34))
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if row.id.is_empty():
		img.modulate.a = .42
	if worn:
		Ink.label(b,Details.slot_name(row.slot),Rect2(54,0,79,h),16,TINT)
		var title := Ink.row(b,n,Rect2(122,0,width-136,h),18,Ink.LIGHT if not row.id.is_empty() else Ink.JADE)
		Ink.fitted(title,width-135)
		b.accept_drop = _can_drop
		b.apply_drop = func(data: Variant,slot: int): _drop.call_deferred(data,slot)
	else:
		var hold := int(app.session.state.inventory.get(row.id,0))
		var suffix := str(int(item.get("cost_mp",0))) if magic else "× %d" % hold
		if _at_counter:
			Ink.number(b,str(hold),Rect2(width-174,0,67,h),17,TINT)
			suffix = "%d" % int(item.buy_price if current_mode=="shop" else item.sell_price)
		var space := width-(233 if _at_counter else 142)
		var title := Ink.row(b,n,Rect2(56,0,space,h),20)
		Ink.fitted(title,space)
		Ink.number(b,suffix,Rect2(width-94,0,80,h),17,Ink.SPIRIT if magic else TINT)
		if not _at_counter and not magic and kind in range(1,8):
			b.accept_drop = _can_drop
			b.apply_drop = func(data: Variant,slot: int): _drop.call_deferred(data,slot)
		if magic:
			var field := kind in [3,4]
			var status := "战斗" if not field else "可施展"
			if field and int(_actor().mp)<int(item.get("cost_mp",0)) and not app.session.trainer.get("lock_mp",false):
				status = "不足"
			elif field and _actor().get("status",{}).has("seal"):
				status = "封魔"
			elif field and int(_actor().hp) <= 0:
				status = "倒地"
			if title.get_theme_font("font").get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,title.get_theme_font_size("font_size")).x < width-177:
				Ink.label(b,status,Rect2(width-122,0,63,h),15,Ink.SPIRIT if status=="可施展" else TINT if status=="战斗" else WARNING)
	if not _at_counter:
		b.activate = _activate_card
	b.pressed.connect(func():
		if b.is_inside_tree() and b.is_visible_in_tree() and not b.disabled:
			if selected != row.key:
				_select_card(row)
			b.set_pressed_no_signal(true)
	)
	b.focus_entered.connect(func():
		if not b.disabled and selected != row.key:
			_select_card(row)
	)
	return b


func _select_card(row: Dictionary) -> void:
	if not is_instance_valid(detail) or not detail.is_inside_tree():
		return
	spent = ""
	if row.get("worn",false):
		last_slot = int(row.slot)
	else:
		selected_line = rows.find(row)
		_reveal_line()
		if not _at_counter and category == "装备":
			last_piece = row.id
			last_slot = _slot_for(row.id)
	super(row)


func _fill_rows() -> void:
	var found: Dictionary = {}
	for row in rows + gear_rows:
		if row.key == selected:
			found = row
			break
	if found.is_empty() and spent.is_empty():
		if not rows.is_empty():
			found = rows[clampi(selected_line,0,rows.size()-1)]
		elif not gear_rows.is_empty():
			found = gear_rows[0]
	selected = str(found.get("key",""))
	var h := 53 if _at_counter or category == "装备" else 60
	var width := scroll.size.x-14
	for i in rows.size():
		var b := _card(rows[i],Vector2(width,h))
		b.name = "Entry%d" % i
		list.add_child(b)
	if rows.is_empty() and spent.is_empty():
		var word := "没有可出售的物品" if _at_counter else "此人尚未习得术法" if category == "术法" else "暂无此类物品"
		var parent := scroll.get_parent()
		Ink.label(parent,word,Rect2(scroll.position.x+11,scroll.position.y,scroll.size.x,55),19,TINT,Ink.SERIF)
	if not found.is_empty():
		_select_card(found)
	elif not spent.is_empty():
		Ink.label(detail,spent,Rect2(0,86,detail.size.x,88),33,Ink.LIGHT,Ink.SERIF)
		Ink.label(detail,"行囊中已无此物。重新选择后才能继续。",Rect2(0,186,detail.size.x,72),18,TINT,Ink.BODY,HORIZONTAL_ALIGNMENT_LEFT,true)
	elif not _at_counter:
		var note := "切换队员查看已学会的术法。术法图鉴收录全部招式。" if category == "术法" else "切换上方分类，查看其他随身物品。"
		Ink.label(detail,note,Rect2(0,142,detail.size.x-8,100),20,TINT,Ink.SERIF,HORIZONTAL_ALIGNMENT_LEFT,true)
	if not rows.is_empty():
		var origin := browser_token
		var offset := _restore_scroll
		var value := selected
		scroll.get_tree().process_frame.connect(func(): _restore_position(origin,offset,value),CONNECT_ONE_SHOT)
	_restore_scroll = 0


func _restore_position(token: int, offset: int, value: String) -> void:
	if token != browser_token or not is_instance_valid(scroll) or not scroll.is_inside_tree() or selected != value:
		return
	scroll.scroll_vertical = offset
	if not value.is_empty() and not value.begins_with("slot:"):
		_reveal_line()


func _reveal_line() -> void:
	# ScrollContainer.ensure_control_visible works in global coordinates,
	# which do not match the 1120-wide overlay on a scaled viewport.
	if rows.is_empty() or selected_line<0 or selected_line>=list.get_child_count():
		return
	var b: Control = list.get_child(selected_line)
	var top := roundi(b.position.y)
	var bottom := roundi(b.position.y+b.size.y-scroll.size.y)
	scroll.scroll_vertical = clampi(scroll.scroll_vertical,maxi(0,bottom),top)


func _focus_entry() -> void:
	if not spent.is_empty() and _active_tab and not _active_tab.has_focus():
		_active_tab.grab_focus()
		return
	if selected.is_empty():
		if not rows.is_empty():
			list.get_child(clampi(selected_line,0,rows.size()-1)).grab_focus()
		elif _active_tab and not _at_counter:
			_active_tab.grab_focus()
		return
	super()


func _body(text: String, top: int, height: int, px := 17, id := "ItemDetails") -> RichTextLabel:
	var body: RichTextLabel = app._rich(detail,text,Rect2(0,top,detail.size.x,height),px)
	body.name = id
	body.language = "zh"
	body.add_theme_font_override("normal_font",Ink.BODY)
	body.add_theme_color_override("default_color",TINT)
	body.add_theme_constant_override("line_separation",3)
	var line := Ink.BODY.get_height(px)+3.
	body.size.y = floorf((height+3.)/line)*line-3.
	body.scroll_active = true
	body.focus_mode = Control.FOCUS_NONE
	return body


func _reason(text: String, top := 394) -> void:
	var label := _body(text,top,54,16,"ActionReason")
	label.add_theme_color_override("default_color",WARNING)


func _title(item: Dictionary, descriptor: String, magic := false) -> void:
	var icon := Ink.picture(detail,Icons.texture(int(item.type),magic,item.name),Rect2(0,1,61,61))
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var head := Ink.label(detail,item.name,Rect2(79,-4,detail.size.x-79,55),33,Ink.LIGHT,Ink.SERIF)
	Ink.fitted(head,detail.size.x-83,20)
	Ink.label(detail,descriptor,Rect2(81,49,detail.size.x-83,31),16,Ink.SPIRIT)


func _show_detail(row: Dictionary) -> void:
	_selector.clear()
	_action = null
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	if _at_counter:
		var item: Dictionary = app.content.goods[row.id]
		_trade_detail(item,Details.goods_text(item))
	elif category == "装备":
		_gear_detail(row)
	else:
		_field_detail(row)


func _buttons(id: String, word: String, enabled: bool, invoke: Callable, discard: bool) -> void:
	var extent := detail.size.x
	var w := extent-142 if discard else extent
	var button: Button = app._button(detail,word,Rect2(0,451,w,53),invoke)
	button.name = "ItemAction"
	Ink.button(button,false,"primary" if enabled else "")
	button.disabled = not enabled
	_action = button
	if discard:
		var drop: Button = app._button(detail,"丢弃",Rect2(extent-119,451,119,53),_ask_discard.bind(id))
		Ink.unboxed(drop,19,false,30,true)
		drop.name = "Discard"


func _ask_discard(id: String) -> void:
	_restore_scroll = scroll.scroll_vertical
	app.pages.confirm_discard(id)


func _selectors(row: Dictionary, labels: Array, index: int, prefix: String, top: float) -> void:
	var w := minf((detail.size.x+6)/labels.size(),196.)
	for i in labels.size():
		var choice: Button = app._button(detail,labels[i],Rect2(i*w,top,w-6,47),_choose.bind(row,i))
		choice.name = prefix+str(i)
		choice.add_theme_font_size_override("font_size",18)
		choice.toggle_mode = true
		choice.set_pressed_no_signal(i == index)
		_selector.append(choice)


func _choose(row: Dictionary, i: int) -> void:
	if category == "装备":
		accessory_slot = i
		last_slot = i
	else:
		target_slot = i
	_show_detail(row)
	_selector[i].grab_focus()


func _compatible() -> int:
	for i in rows.size():
		if int(app.content.goods[rows[i].id].type) == PART_KIND[last_slot]:
			return i
	return -1


func _to_bag(matching: bool) -> void:
	if rows.is_empty():
		if not filters.is_empty():
			filters[group].grab_focus()
		return
	var index := _compatible() if matching else -1
	if index < 0:
		index = clampi(selected_line,0,rows.size()-1)
	list.get_child(index).grab_focus()


func _gear_detail(row: Dictionary) -> void:
	var worn := bool(row.get("worn",false))
	var id := str(row.id)
	if id.is_empty():
		var name := Details.slot_name(last_slot)
		var index := _compatible()
		Ink.label(detail,name,Rect2(0,9,312,62),31,Ink.LIGHT,Ink.SERIF)
		Ink.label(detail,"当前未穿戴",Rect2(0,93,365,40),22,TINT)
		if index >= 0:
			_body("可比较「%s」与当前属性。按右键也可浏览行囊。" % rows[index].label,166,140)
			_buttons("","查看可穿戴物品",true,_to_bag.bind(true),false)
		else:
			_body("本分类中没有对应的装备。切换分类或查看其他部位。",152,160)
		return
	var item: Dictionary = app.content.goods[id]
	var slot := int(row.slot) if worn else _slot_for(id)
	var actor := _actor()
	var preview: Dictionary = Details.equipment_preview(app.content,actor,app.session.state.inventory,"" if worn else id,slot)
	_title(item,("已穿戴   ·   " if worn else "行囊   ·   ")+Details.slot_name(slot))
	var note := Details.usable_actors_text(app.content,item)
	var names := Ink.label(detail,note,Rect2(0,86,427,31),16,TINT)
	Ink.fitted(names,425)
	var old_id := str(actor.equipment_ids[slot])
	var old := str(app.content.goods.get(old_id,{}).get("name","空位"))
	var caption := "%s   %s   →   %s" % [actor.name,old,"空位" if worn else item.name]
	var swap := Ink.label(detail,caption,Rect2(0,123,detail.size.x,43),21,Ink.LIGHT,Ink.SERIF)
	Ink.fitted(swap,detail.size.x-2)
	var y := 170
	if int(item.type) == 6 and not worn:
		_selectors(row,["佩饰一","佩饰二"],accessory_slot,"Accessory",y)
		y += 55
	var extra: Array[String] = []
	if preview.ok:
		var changes: Array = preview.changes
		if changes.is_empty():
			Ink.label(detail,"基础属性不变",Rect2(0,y,360,31),17,TINT)
			y += 35
		for i in changes.size():
			var change: Dictionary = changes[i]
			var tint := GAIN if int(change.delta)>0 else WARNING
			var stat: String = Details.STAT_NAMES[change.stat]
			if y > 290:
				extra.append("%s   %d → %d   (%+d)" % [stat,change.before,change.after,change.delta])
				continue
			Ink.label(detail,stat,Rect2(0,y,143,31),17,TINT)
			Ink.number(detail,str(change.before),Rect2(152,y,72,31),18,Ink.LIGHT)
			Ink.label(detail,"→",Rect2(245,y,35,31),16,TINT)
			Ink.number(detail,str(change.after),Rect2(271,y,70,31),18,Ink.LIGHT)
			Ink.number(detail,"%+d" % change.delta,Rect2(348,y,80,31),18,tint)
			y += 32
		for line in str(preview.text).split("\n"):
			if line.begins_with("当前") or line.begins_with("免疫") or line.begins_with("攻击附加") or line.begins_with("此存档"):
				extra.append(line)
	var text := Details.goods_text(item).replace("\n类型："+Details.goods_kind_name(item),"")
	var info := _body("\n".join(extra+[text]),y+7,(434 if preview.ok else 389)-y)
	info.set_meta("preview",preview.text)
	if not preview.ok:
		_reason(str(preview.error))
	var word := ("卸下" if worn else "换上") if preview.ok else ("无法卸下" if worn else "不可穿戴")
	_buttons(id,word,bool(preview.ok),_equip.bind(id,worn,slot),not combat and not worn and app.session.can_discard(id))


func _equip(id: String, worn: bool, slot: int) -> void:
	_restore_scroll = scroll.scroll_vertical
	var result: Dictionary = app.session.equip("" if worn else id,slot,actor_slot)
	if result.ok:
		selected = id if worn else "slot:%d" % slot
		last_slot = slot
	inventory()
	app._toast(("已卸下 " if worn else "已装备 ")+str(app.content.goods[id].name) if result.ok else app._action_failure_message(str(result.error)))


func _field_detail(row: Dictionary) -> void:
	var id := str(row.id)
	var magic := bool(row.get("magic",false))
	var item: Dictionary = app.content.magics[id] if magic else app.content.goods[id]
	var kind := int(item.type)
	var legal := kind in [3,4] if magic else kind in [9,10,11]
	var all := Details._for_all(item)
	var a := _actor()
	var desc := Details.goods_kind_name(item)
	var word := "使用一件"
	if magic:
		var cost := int(item.cost_mp)
		desc = "真气 %d   ·   消耗 %d" % [a.mp,cost]
		if app.session.trainer.get("lock_mp",false):
			desc += "   ·   已锁定"
		elif int(a.mp)>=cost:
			desc += "   ·   余 %d" % (int(a.mp)-cost)
		else:
			desc += "   ·   缺 %d" % (cost-int(a.mp))
		word = "施展术法"
	else:
		desc += "   ·   持有 %d" % app.session.state.inventory.get(id,0)
	_title(item,desc,magic)
	var description := Details.magic_text(item) if magic else Details.goods_text(item)
	description = description.replace("\n类型："+Details.goods_kind_name(item),"")
	if magic:
		description = description.replace("\n真气消耗：%d" % item.get("cost_mp",0),"").trim_suffix("\n施法者须存活、未被封魔且真气足够。")
	var enabled := false
	var reason := ""
	var action := _use.bind(id,magic)
	if legal:
		var preview := _field_preview(id,magic)
		enabled = preview.ok
		reason = preview.reason
		if magic:
			if int(a.hp) <= 0:
				reason = "施法者已倒地。"
			elif a.get("status",{}).has("seal"):
				reason = "封魔中，暂时无法施法。"
			elif int(a.mp) < int(item.cost_mp) and not app.session.trainer.get("lock_mp",false):
				reason = "真气不足，还需 %d 点。" % (int(item.cost_mp)-int(a.mp))
		_body(description,92,119,16)
		var party := _party()
		Ink.label(detail,"对我方全体生效" if all else "施展对象" if magic else "使用对象",Rect2(0,211,252,38),17,Ink.SPIRIT)
		if not all:
			_selectors(row,party.map(func(actor): return actor.name),target_slot,"Target",254)
		for i in party.size():
			var actor: Dictionary = party[i]
			var w := minf((detail.size.x+6)/party.size(),196.)
			if all:
				Ink.label(detail,actor.name,Rect2(i*w,254,w-6,47),18,Ink.LIGHT,Ink.SERIF,HORIZONTAL_ALIGNMENT_CENTER)
			var mp := int(item.get("mp_effect",0)) != 0 and int(item.get("hp_effect",0)) == 0
			var caption := ("真气 %d / %d" % [actor.mp,actor.max_mp] if mp else "生命 %d / %d" % [actor.hp,actor.max_hp]) if actor.hp > 0 else "倒地"
			Ink.label(detail,caption,Rect2(i*w,305,w-6,32),15,TINT,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
		if enabled:
			var changes := str(preview.text).split("\n",true,1)
			var label := _body(changes[-1],345,94,16,"Changes")
			label.add_theme_color_override("default_color",GAIN)
			word = "对全体施展" if magic and all else "全体使用一件" if all else word
		else:
			_reason(reason,350)
	else:
		_body(description,101,233,18)
		if not magic and kind == 13:
			enabled = app.content.event_address(app.session.runtime().script,255) > 0
			word = "使用" + str(item.name)
			action = _use_special.bind(id)
			reason = "此处无法使用该道具。" if not enabled else "使用后将触发本地的归途事件。"
		elif not magic and kind == 14:
			reason = "由剧情使用，在这里可以查看说明。"
			word = "剧情使用"
		else:
			word = "战斗中施展" if magic else "战斗中使用"
			reason = "战斗时选择「术法」后施展。" if magic else "只能在战斗中使用。"
		_reason(reason,355)
	_buttons(id,word,enabled,action,not magic and app.session.can_discard(id))


func _use_special(id: String) -> void:
	var result: Dictionary = app.session.field_use(id)
	if result.ok:
		app.pages.reset()
		app._close_inventory()
	else:
		app._toast(app._action_failure_message(str(result.error)))


func _use(id: String, magic: bool) -> void:
	if selected != id:
		return
	var before := _party().duplicate(true)
	var result: Dictionary = app.session.field_magic(id,target_slot,actor_slot) if magic else app.session.field_use(id,target_slot)
	var label := str(app.content.magics[id].name if magic else app.content.goods[id].name)
	var receipt: String = label + "  " + _vital_changes(before,_party()) if result.ok else app._action_failure_message(str(result.error))
	after_consuming(id)
	if result.ok and _action and not _action.disabled:
		_action.grab_focus()
	app._toast(receipt)


func after_consuming(id: String) -> void:
	if is_instance_valid(scroll) and scroll.is_inside_tree():
		_restore_scroll = scroll.scroll_vertical
	if category != "术法" and not app.session.state.inventory.get(id,0):
		spent = str(app.content.goods[id].name)
		selected = ""
	inventory()


func _menu_input(event: InputEvent, panel: Panel) -> void:
	if not panel.is_inside_tree():
		return
	if _at_counter and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		panel.get_viewport().set_input_as_handled()
		_original_sale()
		return
	var key: Key = KEY_ESCAPE if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT else app._battle_key(event)
	if key not in [KEY_ENTER,KEY_ESCAPE,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN,KEY_TAB,KEY_Q,KEY_R,KEY_HOME,KEY_END]:
		return
	var view := panel.get_viewport()
	var focus := view.gui_get_focus_owner()
	if focus and not panel.is_ancestor_of(focus):
		return
	view.set_input_as_handled()
	if event is InputEventKey and event.echo and key not in [KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN]:
		return
	if key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		_scroll_details(112 if key==KEY_PAGEDOWN else -112)
	elif _at_counter:
		_trade_key(key,focus)
	elif key == KEY_TAB and not combat:
		var step := -1 if event is InputEventKey and event.shift_pressed else 1
		_switch_tab(TABS[posmod(TABS.find(category)+step,TABS.size())])
	elif key in [KEY_Q,KEY_R]:
		_switch_actor(actor_slot+(-1 if key==KEY_Q else 1))
	elif focus and detail.is_ancestor_of(focus):
		_detail_key(key,focus)
	elif key == KEY_ESCAPE:
		_back()
	elif focus and focus.has_meta("entry_key"):
		_card_key(key,focus)
	else:
		_header_key(key,focus,panel)


func _header_key(key: Key, focus: Control, panel: Panel) -> void:
	if key==KEY_ENTER and focus is Button:
		focus.pressed.emit()
	elif key==KEY_DOWN:
		if focus in tabs and not filters.is_empty():
			filters[group].grab_focus()
		else:
			_focus_entry()
	elif key==KEY_UP and _active_tab:
		_active_tab.grab_focus()
	elif key in [KEY_LEFT,KEY_RIGHT]:
		var line := filters if focus in filters else tabs
		if line.size():
			line[posmod(line.find(focus)+(-1 if key==KEY_LEFT else 1),line.size())].grab_focus()
	elif key==KEY_HOME and panel.has_node("Tab0"):
		panel.get_node("Tab0").grab_focus()


func _card_key(key: Key, focus: Control) -> void:
	var worn := focus in gear_buttons
	var count := gear_buttons.size() if worn else rows.size()
	var i := gear_buttons.find(focus) if worn else focus.get_index()
	if key == KEY_ENTER:
		if worn and gear_rows[i].id.is_empty():
			_to_bag(true)
		else:
			_focus_detail()
	elif key == KEY_LEFT and not worn and not gear_buttons.is_empty():
		gear_buttons[maxi(0,PARTS.find(last_slot))].grab_focus()
	elif key == KEY_RIGHT and worn:
		_to_bag(true)
	elif key == KEY_LEFT and _active_tab:
		_active_tab.grab_focus()
	elif key == KEY_RIGHT:
		_focus_detail()
	elif key in [KEY_UP,KEY_DOWN,KEY_HOME,KEY_END]:
		var next := 0 if key==KEY_HOME else count-1 if key==KEY_END else i+(-1 if key==KEY_UP else 1)
		if next < 0:
			if not filters.is_empty():
				filters[group].grab_focus()
			elif _active_tab:
				_active_tab.grab_focus()
		elif next < count:
			if worn:
				gear_buttons[next].grab_focus()
			else:
				list.get_child(next).grab_focus()


func _focus_detail(choose := true) -> void:
	if choose and not _selector.is_empty():
		_selector[accessory_slot if category == "装备" else target_slot].grab_focus()
	elif _action and not _action.disabled:
		_action.grab_focus()
	elif detail.has_node("Discard") and _selector.is_empty():
		# Discard stays behind its own question, even for an unusable item.
		detail.get_node("Discard").grab_focus()


func _detail_key(key: Key, focus: Control) -> void:
	var discard := detail.get_node_or_null("Discard") as Button
	if key == KEY_ESCAPE:
		if focus not in _selector and not _selector.is_empty():
			_focus_detail()
		else:
			_focus_entry()
	elif focus in _selector:
		var i := _selector.find(focus)
		if key in [KEY_ENTER,KEY_DOWN] and _action and not _action.disabled:
			_action.grab_focus()
		elif key == KEY_DOWN and discard:
			discard.grab_focus()
		elif key in [KEY_LEFT,KEY_RIGHT,KEY_UP]:
			var next := i+(-1 if key == KEY_LEFT else 1)
			if key == KEY_UP or next < 0:
				_focus_entry()
			elif next<_selector.size():
				_selector[next].pressed.emit()
	elif key == KEY_ENTER and focus is Button and not focus.disabled:
		focus.pressed.emit()
	elif key == KEY_RIGHT and discard and focus != discard:
		discard.grab_focus()
	elif key == KEY_LEFT and focus==discard and _action and not _action.disabled:
		_action.grab_focus()
	elif key in [KEY_LEFT,KEY_UP]:
		if not _selector.is_empty():
			_focus_detail()
		else:
			_focus_entry()


# Trade still uses the source quantity, stack, payout and inventory checks.
# Only the receipt and, for irreversible losses, a separate question are new.
func _shell(title: String, node_name: String) -> Panel:
	app._clear_overlay()
	if not _at_counter:
		selected_line = 0
		_restore_scroll = 0
	_at_counter = true
	combat = false
	spent = ""
	gear_buttons.clear()
	_active_tab = null
	var p: Panel = app._panel(Ink.PAGE)
	p.name = node_name
	Ink.clear(p)
	browser_token = p.get_instance_id()
	Ink.shade(p,[Color("111528e6"),Color("111627e8"),Color("282434c9"),Color("15192ae2")])
	var buy := current_mode == "shop"
	var shop_name := title.trim_suffix(" · 出售").strip_edges()
	var n := Ink.label(p,shop_name if shop_name else "商店",Rect2(40,28,357,78),41,Ink.LIGHT,Ink.BRUSH)
	Ink.fitted(n,345,24)
	Ink.label(p,"买入" if buy else "出售",Rect2(42,110,123,40),21,Ink.SPIRIT,Ink.SERIF)
	Ink.number(p,"持有",Rect2(202,110,98,40),16,TINT)
	Ink.number(p,"单价 / 两",Rect2(306,110,95,40),16,TINT)
	Ink.shade(p,[Color("24263200"),Color("dcd8cfdc"),Color("f2f2eaf0")],false,Rect2(427,0,52,720))
	_columns(p,Rect2(31,161,391,431),Rect2(478,48,604,607))
	return p


func _trade_list(panel: Panel) -> void:
	trade_selecting = false
	trade_quantity = 0
	var hint: Label = app._hint(panel,Rect2(480,634,593,44),"上下选择商品    回车选择数量    Esc 离开","方向键选择    A 选择数量    B 离开","点选商品后调整数量",true)
	hint.name = "TradeHint"
	hint.add_theme_color_override("font_color",Ink.INDIGO)
	var leave: Button = app._button(panel,"离开商店",Rect2(15,611,236,67),_trade_back)
	leave.name = "TradeBack"
	Ink.unboxed(leave,21,false,33)
	_fill_rows()
	_bind_keys(panel)
	if rows.is_empty():
		leave.grab_focus()
		Ink.label(detail,"暂无可交易的物品",Rect2(37,202,535,85),29,Ink.INK,Ink.SERIF)
		Ink.label(detail,"身上穿戴的装备不会被卖出。",Rect2(38,287,555,62),18,Ink.INDIGO)
		hint.set_meta("commands",["Esc 离开商店","B 离开商店","轻触左下角离开商店"])
		app._sync_hints()


func _trade_detail(goods: Dictionary, text: String) -> void:
	var buy := current_mode == "shop"
	var price := int(goods.buy_price if buy else goods.sell_price)
	var icon := Ink.picture(detail,Icons.texture(int(goods.type),false,goods.name),Rect2(23,10,65,65))
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var title := Ink.label(detail,goods.name,Rect2(112,2,317,68),34,Ink.INK,Ink.SERIF)
	Ink.fitted(title,305,19)
	Ink.number(detail,"%d 两" % price,Rect2(416,9,164,58),26,Ink.BLUE)
	if not buy and int(goods.type) == 14:
		text = "与支线交换有关，出售会失去此卡。\n"+text
	if int(goods.type) in range(1,8):
		text = Details.usable_actors_text(app.content,goods)+"\n"+text
	var body := _body(text,94,148,17)
	body.position.x = 22
	body.size.x = 558
	body.add_theme_color_override("default_color",Ink.INDIGO)
	Ink.rect(detail,Rect2(23,254,554,1),Color("27364d51"))
	var count := Ink.label(detail,"",Rect2(211,273,178,53),19,Ink.INK,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	count.name = "TradeQuantity"
	for step in [["Minimum","最少",22,-99],["LessTen","-10",87,-10],["LessOne","-1",151,-1],
			["AddOne","+1",393,1],["AddTen","+10",457,10],["Maximum","最多",522,99]]:
		var b: Button = app._button(detail,step[1],Rect2(step[2],274,60,50),_adjust_trade.bind(step[3]))
		b.name = step[0]
		b.focus_mode = Control.FOCUS_NONE
		Ink.button(b,true,"line")
		b.add_theme_font_size_override("font_size",18)
	var balance := Ink.label(detail,"",Rect2(24,336,553,53),20,Ink.BLUE,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	balance.name = "TradeBalance"
	Ink.label(detail,"",Rect2(23,396,552,54),18,Ink.INDIGO,Ink.SERIF,HORIZONTAL_ALIGNMENT_CENTER).name = "SingleQuote"
	var reason := _body("",397,61,17,"ActionReason")
	reason.position.x = 23
	reason.size.x = 556
	reason.add_theme_color_override("default_color",Ink.RUST)
	if not buy:
		var loss: Button = app._button(detail,"",Rect2(21,460,562,52),_original_sale)
		loss.name = "OriginalSale"
		loss.hide()
		loss.focus_mode = Control.FOCUS_NONE
		Ink.danger(loss,true)
		loss.add_theme_font_size_override("font_size",17)
		var chord := InputEventKey.new()
		chord.keycode = KEY_Y
		chord.shift_pressed = true
		loss.shortcut = Shortcut.new()
		loss.shortcut.events = [chord]
	_action = app._button(detail,"",Rect2(21,522,562,55),_confirm_trade)
	_action.name = "ItemAction"
	Ink.button(_action,true,"primary")
	trade_selecting = false
	trade_quantity = 0
	_adjust_trade(0)


func _adjust_trade(delta: int) -> void:
	if not is_instance_valid(detail) or selected.is_empty() or not detail.is_inside_tree():
		return
	super(delta)
	var buy := current_mode == "shop"
	var hint := detail.get_parent().get_node("TradeHint") as Label
	var loss := detail.get_node_or_null("OriginalSale") as Button
	var unit: Label = detail.get_node("SingleQuote")
	unit.text = ""
	if not trade_selecting and not _action.disabled:
		var goods: Dictionary = app.content.goods[selected]
		var money := int(app.session.state.currency)
		var price := int(goods.buy_price if buy else goods.sell_price)
		if buy:
			unit.text = "若买一件，余银 %d 两" % (money-price)
		elif money+price<=ChapterSession.PAWN_LIMIT:
			unit.text = "若售一件，结余 %d 两" % (money+price)
		else:
			unit.text = "仅售一件也将损失 %d 两" % (money+price-ChapterSession.PAWN_LIMIT)
		detail.get_node("TradeBalance").text = "持有 %d 件       现银 %d 两" % [app.session.state.inventory.get(selected,0),money]
	var pad := "方向键选择    A 选择数量    B 离开"
	var finger := "轻触商品，点加减调整数量"
	var keyboard := "上下选择    回车选数量    PgUp / PgDn 读说明    Esc 离开"
	if trade_selecting:
		if app.toast_time>0:
			app.toast_time = 0.
			app.notice.hide()
		var direction := "上加下减" if buy else "下加上减"
		pad = direction+"    A 确认    B 取消"
		keyboard = direction+"    回车确认    Esc 取消"
		finger = "核对银两和持有数量后确认，点左下角取消"
	if loss and loss.visible:
		pad = "上键减少数量    Y 查看损失    B 取消"
		keyboard = "上键减少数量    Shift+Y 查看损失    Esc 取消"
		finger = "减少出售数量，或点上方提示查看损失"
	if _action.disabled:
		Ink.button(_action,true)
	else:
		Ink.button(_action,true,"primary")
	hint.set_meta("commands",[keyboard,pad,finger])
	hint.text = hint.get_meta("commands")[app._device_index()]


func _trade_back() -> void:
	if not trade_selecting:
		selected = ""
		selected_line = 0
		_restore_scroll = 0
	super()


func _confirm_trade(accepted_loss := 0) -> void:
	if not is_instance_valid(detail) or not detail.is_inside_tree() or selected.is_empty():
		return
	_restore_scroll = scroll.scroll_vertical
	var is_card := int(app.content.goods[selected].type) == 14
	if current_mode == "sale" and trade_quantity>0 and trade_selecting and (accepted_loss>0 or (is_card and not _action.disabled)):
		var item: Dictionary = app.content.goods[selected]
		var price := int(item.sell_price)*trade_quantity
		var question := "出售「%s」%d 件？" % [item.name,trade_quantity]
		var message := "实收 %d 两。" % (price-accepted_loss)
		if accepted_loss>0:
			message += "银两达到上限，另有 %d 两无法取回。" % accepted_loss
		if is_card:
			message += "这张卡与支线交换有关，售出后将失去它。"
		app._confirm("LossConfirm",question,message,"确认出售",
			_resume_sale.bind(selected,trade_quantity,accepted_loss,true),
			_resume_sale.bind(selected,trade_quantity,accepted_loss,false))
		return
	super(accepted_loss)


func _resume_sale(id: String, count: int, loss: int, accept: bool) -> void:
	if app.session.request().get("kind") != "sale":
		return
	selected = id
	sale(app.session.request())
	if selected != id:
		return
	_adjust_trade(count)
	var current: Button = detail.get_node("OriginalSale")
	if not accept or trade_quantity != count or loss != int(current.get_meta("loss",0)):
		return
	_commit_sale(loss)


func _commit_sale(loss: int) -> void:
	super._confirm_trade(loss)
