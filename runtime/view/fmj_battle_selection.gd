extends Panel
## Local preview only. The session receives one command on explicit confirmation.
const Ink = preload("res://view/fmj_ink.gd")
const Details = preload("res://src/chapter1/chapter_item_details.gd")
const PartyStrip = preload("res://view/fmj_battle_party_strip.gd")
const ENEMY := Color("ffae87")
const ALLY := Color("95ebc9")
const ROOT_RECT := Rect2(0, 0, 1120, 720)
const BOOK := Rect2(403, 62, 314, 461)
const BAR := Rect2(18, 542, 1084, 164)
const PAGE_SIZE := 8
const ROW_H := 44
const ROW_GAP := 1
const MAGIC_TABS := [
	{"id": "all", "label": "全部"},
	{"id": "attack", "label": "攻击"},
	{"id": "heal", "label": "恢复"},
	{"id": "buff", "label": "增益"},
	{"id": "revive", "label": "复活"},
]
const ITEM_TABS := [
	{"id": "all", "label": "全部"},
	{"id": "heal", "label": "恢复"},
	{"id": "revive", "label": "复活"},
	{"id": "throw", "label": "投掷"},
	{"id": "other", "label": "其他"},
]

var app
var magic: bool
var physical: bool
var cooperative: bool
var options: Dictionary
var combat: Dictionary
var old_effects: bool
var caster: Dictionary
var rows: Array[String] = []
var visible_indices: Array[int] = []
var row := -1
var side := ""
var eligible: Array[int] = []
var slot := -1
var group := false
var aiming := false
var scroll: ScrollContainer
var list: VBoxContainer
var count_label: Label
var title: Label
var description: RichTextLabel
var scope: Label
var hint: Label
var back: Button
var send: Button
var book := Panel.new()
var bar := Panel.new()
var party_strip: Control
var target_name: Label
var cost_label: Label
var target_health: Label
var _reason := ""
var _ally := 0
var _enemy := -1
var _category := "all"
var _tab_buttons: Array[Button] = []
var _empty_label: Label
var _last_mouse_pos := Vector2(-9999, -9999)
var _mouse_moved := false
var _underlay: TextureRect
var _scroll_return := 0
var _browsing := false


func open(host, kind: String) -> void:
	app = host
	name = "BattleSelection"
	position = ROOT_RECT.position
	size = ROOT_RECT.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	app.overlay.add_child(self)
	magic = kind == "magic"
	cooperative = kind == "coop"
	physical = kind == "attack" or cooperative
	options = app.session.combat_actions()
	combat = app.session.runtime().combat
	old_effects = combat.get("physical_rules", 0) != 1 or combat.options.get("balance_version", 0) == 1
	caster = combat.party[options.actor]
	_ally = options.actor
	_enemy = app.battle_target

	# The actor never changes position while the command changes shape.
	bar.name = "BottomBar"
	bar.position = BAR.position
	bar.size = BAR.size
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	PartyStrip.floor_shade(bar)
	party_strip = PartyStrip.new()
	bar.add_child(party_strip)
	party_strip.setup(app,combat,options.actor)

	title = Ink.label(bar,"",Rect2(397,0,243,43),25,Ink.LIGHT,Ink.SERIF)
	scope = Ink.label(bar,"",Rect2(642,3,145,37),16,Ink.SPIRIT,Ink.BODY,HORIZONTAL_ALIGNMENT_RIGHT)
	cost_label = Ink.label(bar,"",Rect2(398,41,386,31),17,Ink.SPIRIT)
	description = app._rich(bar,"",Rect2(398,77,390,82),16)
	description.add_theme_font_override("normal_font",Ink.BODY)
	description.add_theme_constant_override("line_separation",3)
	target_name = Ink.label(bar,"",Rect2(398,76,390,44),24,Ink.LIGHT,Ink.SERIF)
	target_health = Ink.label(bar,"",Rect2(398,119,390,32),18,Ink.LIGHT)
	count_label = Ink.number(bar,"",Rect2(818,2,254,34),16,Ink.JADE)
	hint = app._hint(bar,Rect2(818,37,258,56),"","","")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back = app._button(bar,"返回",Rect2(806,102,90,50),cancel)
	send = app._button(bar,"确认",Rect2(901,102,178,50),confirm)
	Ink.unboxed(back,18,false,18)
	Ink.button(send,false,"primary")
	for b in [back,send]:
		b.focus_mode = Control.FOCUS_NONE

	book.name = "Book"
	book.position = BOOK.position
	book.size = BOOK.size
	book.mouse_filter = Control.MOUSE_FILTER_STOP
	Ink.clear(book)
	add_child(book)
	if physical:
		book.hide()
		side = "enemies"
		eligible.assign(options.enemy_targets)
		slot = _enemy if _enemy in eligible else (-1 if eligible.is_empty() else eligible[0])
		if slot<0:
			_reason = "暂无有效目标"
		title.text = "攻击"
		cost_label.text = "不消耗真气"
		if cooperative:
			var spell_id: String = options.coop_magic_id
			title.text = "合击" if spell_id.is_empty() else "合击 · " + app.content.magics[spell_id].name
			if not spell_id.is_empty():
				var amount := int(app.content.magics[spell_id].cost_mp)
				cost_label.text = cost_preview(app,caster,amount,true)
		aiming = true
		_paint()
	else:
		_open_book()


func contains_ui_point(point: Vector2) -> bool:
	return (book.visible and book.get_global_rect().has_point(point)) or bar.get_global_rect().has_point(point)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _last_mouse_pos.x > -9000 and event.position.distance_squared_to(_last_mouse_pos) > 4.0:
			_mouse_moved = true
		_last_mouse_pos = event.position


func _tabs() -> Array:
	return MAGIC_TABS if magic else ITEM_TABS


func _item_category(data: Dictionary) -> String:
	var kind := int(data.type)
	if magic:
		match kind:
			1, 5:
				return "attack"
			3:
				return "heal"
			2:
				return "buff"
			4:
				return "revive"
			_:
				return "attack"
	else:
		match kind:
			9:
				return "heal"
			10:
				return "revive"
			7, 8:
				return "throw"
			_:
				return "other"



func _scope_short(data: Dictionary) -> Array:
	var kind := int(data.type)
	var friendly := kind in [2, 3, 4] if magic else kind in [9, 10, 11, 12]
	var is_all := Details._for_all(data)
	var text := ("友全" if is_all else "友单") if friendly else ("敌全" if is_all else "敌单")
	return [text, ALLY if friendly else ENEMY]


func _open_book() -> void:
	# Keep both formations visible. A short list floats close to the cost readout.
	_underlay = app._wash(book,Rect2(-32,-7,378,440),[Color("10142800"),Color("101428d7"),
		Color("101428ec"),Color("101428eb"),Color("101428eb"),Color("101428ed"),Color("101428ec"),
		Color("101428d7"),Color("10142800")])
	var tabs := _tabs()
	for i in tabs.size():
		var tab: Dictionary = tabs[i]
		var tb: Button = app._button(book,tab.label,Rect2(2+i*62,2,61,44),_select_category.bind(tab.id))
		tb.name = "Tab_%s" % tab.id
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size",16)
		_tab_buttons.append(tb)
	Ink.label(book,"术法" if magic else "道具",Rect2(22,48,143,34),15,Ink.JADE)
	Ink.label(book,"目标",Rect2(151,48,68,34),15,Ink.JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	Ink.label(book,"耗气" if magic else "持有",Rect2(231,48,54,34),15,Ink.JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_RIGHT)
	scroll = ScrollContainer.new()
	list = VBoxContainer.new()
	scroll.position = Vector2(3,85)
	scroll.size = Vector2(308,PAGE_SIZE*(ROW_H+ROW_GAP)-ROW_GAP)
	scroll.follow_focus = false
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	book.add_child(scroll)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",ROW_GAP)
	scroll.add_child(list)
	_empty_label = Ink.label(book,"",Rect2(3,82,306,52),17,Ink.JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	_empty_label.hide()
	var ids: Array = app.session._combat_driver()._known_magics(caster) if magic else app.session.state.inventory.keys()
	for id in ids:
		var data: Dictionary = app.content.magics[id] if magic else app.content.goods[id]
		if not magic and (app.session.state.inventory[id] <= 0 or int(data.type) not in [7, 8, 9, 10, 11, 12]):
			continue
		var index := rows.size()
		rows.append(id)
		var b: Button = app._button(list,"",Rect2(0,0,286,ROW_H),aim.bind(index))
		b.custom_minimum_size = Vector2(286,ROW_H)
		b.name = "Entry%d" % index
		b.set_meta("cat",_item_category(data))
		b.focus_entered.connect(browse.bind(index))
		b.mouse_entered.connect(_on_row_hover.bind(index))
		var usable: bool = id in (options.magic_ids if magic else options.goods_ids)
		var cur := Ink.Needle.new()
		cur.name = "Cursor"
		cur.tint = Ink.GOLD
		cur.size = Vector2(18,ROW_H)
		cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cur)
		cur.hide()
		var nm := Ink.label(b,data.name,Rect2(21,0,127,ROW_H),19,Ink.LIGHT if usable else Color("efc5bc"),Ink.SERIF)
		Ink.fitted(nm,127,14)
		var sc_info := _scope_short(data)
		Ink.label(b,sc_info[0],Rect2(148,0,68,ROW_H),15,sc_info[1],Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
		var val_text := str(int(data.cost_mp)) if magic else "×%d" % int(app.session.state.inventory[id])
		if not usable:
			val_text = "封魔" if magic and caster.status.has("seal") else ("缺 "+str(maxi(0,int(data.cost_mp)-int(caster.mp)))) if magic else "已选"
		var val := Ink.number(b,val_text,Rect2(216,0,66,ROW_H),16,Ink.SPIRIT if usable else Color("ffc0a9"))
		Ink.fitted(val,66,13)
		b.tooltip_text = Details.magic_text(data, combat.ruleset, not combat.has("enemy_rules"), old_effects) if magic else Details.goods_text(data, combat.ruleset)

	_apply_category_filter("all", true)


func _on_row_hover(index: int) -> void:
	if not _mouse_moved or aiming or index < 0 or index >= rows.size():
		return
	var btn := list.get_child(index) as Button
	if btn and btn.visible:
		_mouse_moved = false
		btn.grab_focus()


func _select_category(cat_id: String) -> void:
	if aiming or cat_id == _category:
		return
	_apply_category_filter(cat_id, true)


func _apply_category_filter(cat_id: String, focus_first: bool) -> void:
	_category = cat_id
	visible_indices.clear()
	var tabs := _tabs()
	for i in _tab_buttons.size():
		var active: bool = tabs[i].id == _category
		var tb := _tab_buttons[i]
		tb.add_theme_stylebox_override("normal", Ink.button_style("pressed" if active else "normal"))
		tb.add_theme_color_override("font_color", Ink.LIGHT if active else Ink.JADE)
		tb.add_theme_font_size_override("font_size",18 if active else 16)
	for i in rows.size():
		var btn := list.get_child(i) as Button
		var match_cat: bool = _category == "all" or str(btn.get_meta("cat")) == _category
		btn.visible = match_cat
		btn.focus_mode = Control.FOCUS_ALL if match_cat else Control.FOCUS_NONE
		if match_cat:
			visible_indices.append(i)
	var height := clampi(visible_indices.size(),1,PAGE_SIZE)*(ROW_H+ROW_GAP)-ROW_GAP
	scroll.size.y = height
	scroll.visible = not visible_indices.is_empty()
	book.size.y = 96+height
	book.position.y = BOOK.end.y - book.size.y
	_underlay.size.y = book.size.y+14
	_mouse_moved = false
	if visible_indices.is_empty():
		row = -1
		side = ""
		group = false
		eligible.clear()
		slot = -1
		_reason = "该分类暂无条目"
		_empty_label.text = ("尚未习得术法" if magic else "暂无可用道具") if rows.is_empty() else ("该分类暂无可用" + ("术法" if magic else "道具"))
		_empty_label.show()
		title.text = "术法" if magic else "道具"
		description.text = ""
		cost_label.text = ""
		count_label.text = "0 / 0" if rows.is_empty() else "0 / %d" % rows.size()
		back.focus_mode = Control.FOCUS_ALL
		back.grab_focus()
		_paint()
		return
	_empty_label.hide()
	var target_idx := visible_indices[0]
	if not focus_first and row in visible_indices:
		target_idx = row
	scroll.scroll_vertical = 0
	var target_btn := list.get_child(target_idx) as Button
	if target_btn.has_focus():
		browse(target_idx)
	else:
		target_btn.grab_focus()


func browse(index: int) -> void:
	if _browsing or index not in visible_indices:
		return
	_browsing = true
	aiming = false
	if not list.get_child(index).has_focus():
		list.get_child(index).grab_focus()
	row = index
	var id := rows[index]
	var data: Dictionary = app.content.magics[id] if magic else app.content.goods[id]
	var kind := int(data.type)
	var friendly := kind in [2, 3, 4] if magic else kind in [9, 10, 11, 12]
	side = "party" if friendly else "enemies"
	group = Details._for_all(data)
	var revive := kind == (4 if magic else 10)
	eligible.clear()
	for i in combat[side].size():
		var down: bool = combat[side][i].hp <= 0
		if down == revive or (not magic and kind in [11, 12]):
			eligible.append(i)
	slot = _ally if friendly else _enemy
	if slot not in eligible:
		slot = -1 if eligible.is_empty() else eligible[0]
	_reason = ""
	if eligible.is_empty():
		_reason = "没有倒地的队友" if revive else "暂无有效目标"
	elif magic and id not in options.magic_ids:
		_reason = "封魔中" if caster.status.has("seal") else "真气不足"
	elif not magic and id not in options.goods_ids:
		_reason = "已由队友选用"
	title.text = data.name
	if magic:
		var cost := int(data.cost_mp)
		var locked := bool(app.session.trainer.get("lock_mp",false))
		var remain := int(caster.mp) - (0 if locked else cost)
		cost_label.text = cost_preview(app,caster,cost)
		cost_label.add_theme_color_override("font_color", Ink.SPIRIT if remain >= 0 else Color("ffb49c"))
	else:
		cost_label.text = "持有 %d    本次消耗 1" % int(app.session.state.inventory[id])
		cost_label.add_theme_color_override("font_color",Ink.JADE)
	description.text = str(data.get("description", "")).strip_edges()
	if magic:
		description.text = Details.magic_description(data, combat.ruleset, not combat.has("enemy_rules"), old_effects)
	if description.text.is_empty():
		if magic:
			var effects: Array[String] = []
			if kind == 1:
				Details._append_damage(effects, data, true)
			Details._append_modifiers(effects, data, -1 if kind == 1 else 1)
			if Details._mask(data):
				effects.append(Details._statuses(Details._mask(data)))
			description.text = " ".join(effects) if not effects.is_empty() else Details.magic_text(data, combat.ruleset, not combat.has("enemy_rules"), old_effects)
		else:
			description.text = Details.goods_kind_name(data)
	if not magic and kind == 7:
		description.text = "投掷将消耗这件武器。" + description.text
	description.tooltip_text = list.get_child(row).tooltip_text
	description.scroll_to_line(0)
	var vis_pos := visible_indices.find(index)
	if _category == "all":
		count_label.text = "%d / %d" % [index + 1, rows.size()]
	else:
		count_label.text = "%d / %d · 总 %d" % [maxi(1, vis_pos + 1), visible_indices.size(), rows.size()]
	for b in list.get_children():
		b.get_node("Cursor").visible = b.get_index() == index
	var top := maxi(0,vis_pos)*(ROW_H+ROW_GAP)
	var y := clampi(scroll.scroll_vertical,maxi(0,top+ROW_H-int(scroll.size.y)),top)
	scroll.scroll_vertical = y
	if scroll.scroll_vertical != y:
		scroll.set_deferred("scroll_vertical",y)
	_browsing = false
	_paint()


static func fighter_name(team: Array, index: int) -> String:
	var label: String = team[index].name
	for i in team.size():
		if i != index and team[i].name == label:
			return label + " " + str(index + 1)
	return label


func marked(team: String, index: int) -> bool:
	return aiming and side == team and slot == index


func previewed(team: String, index: int) -> bool:
	return not aiming and send != null and not send.disabled and side == team and index in eligible and group


static func cost_preview(host,actor: Dictionary,cost: int,joint := false) -> String:
	if bool(host.session.trainer.get("lock_mp",false)):
		return "真气锁定    余 %d" % actor.mp
	# An accessory-triggered joint spell uses the original game's 16-bit subtraction.
	var remain := int(actor.mp)-cost
	if joint:
		remain &= 0xffff
	return ("耗真气 %d    施放后余 %d" % [cost,remain]) if remain>=0 else ("耗真气 %d    还差 %d" % [cost,-remain])


func _paint() -> void:
	book.visible = not aiming
	target_name.visible = aiming and slot>=0
	target_health.visible = target_name.visible
	description.visible = not aiming
	var tint := ALLY if side=="party" else ENEMY
	var team := "我方" if side=="party" else "敌方"
	var empty := not aiming and visible_indices.is_empty()
	scope.text = "" if empty else team + ("全体 · %d人" % eligible.size() if group else "单体")
	scope.add_theme_color_override("font_color",tint)
	back.text = "重选" if aiming and not physical else "返回"
	back.focus_mode = Control.FOCUS_ALL if empty or (aiming and slot<0) else Control.FOCUS_NONE
	send.disabled = not _reason.is_empty() or empty
	send.focus_mode = Control.FOCUS_ALL if aiming and not send.disabled else Control.FOCUS_NONE
	var verb := "合击" if cooperative else "攻击" if physical else "施法" if magic else "使用" if side=="party" else "投掷"
	var tips := ["","",""]
	if aiming and slot>=0:
		var f: Dictionary = combat[side][slot]
		target_name.text = fighter_name(combat[side],slot)
		target_name.add_theme_color_override("font_color",tint)
		target_health.text = "生命  %d / %d" % [f.hp,f.max_hp] if f.hp>0 else "已倒地"
		count_label.text = "%d / %d" % [eligible.find(slot)+1,eligible.size()]
		var action := "确认" + verb
		if eligible.size()>1:
			tips = ["方向键或 Q / R 切换目标\n回车"+action,"方向键或肩键切换目标\nA "+action,"轻触角色选人，再点同一人确认"]
		else:
			tips.fill("唯一目标    "+action)
		send.text = action
		send.grab_focus()
	elif empty or slot<0 and aiming:
		tips = ["Q / R 切换分类    Esc 返回","肩键切换分类    B 返回","点上方分类或返回"] if empty else ["Esc 返回","B 返回","点返回"]
		send.text = "暂无可用" if empty else _reason
		back.grab_focus()
	else:
		var action := "确认后选择目标"
		if group:
			action = "确认即对%s全体%s" % [team,verb]
		if send.disabled:
			action = _reason
		tips = ["上下选行    Q / R 分类\n"+action,"上下选行    肩键分类\n"+action,"点选上方条目\n"+action]
		send.text = "无法"+verb if send.disabled else "全体"+verb if group else "选择目标"
	send.add_theme_font_size_override("font_size",19)
	hint.set_meta("commands",tips)
	hint.text = tips[app._device_index()]
	hint.add_theme_color_override("font_color",Color("ffc5ae") if send.disabled and not empty else Ink.JADE)
	Ink.fitted(title,243,17)
	party_strip.update_state(combat,options.actor,side,eligible,slot if aiming else -1,group,not send.disabled)
	app.stage.queue_redraw()


func _direct() -> bool:
	# Single-target spells and goods always expose their one selected recipient.
	return group


func aim(index: int) -> void:
	if aiming or index not in visible_indices:
		return
	if row != index:
		browse(index)
	if send.disabled:
		return
	if _direct():
		confirm()
		return
	app._ui_epoch += 1
	_scroll_return = scroll.scroll_vertical
	_mouse_moved = false
	aiming = true
	_paint()


func choose(index: int) -> void:
	if not aiming or index not in eligible:
		return
	slot = index
	_paint()


func confirm() -> void:
	if not is_inside_tree() or send.disabled or slot not in eligible:
		return
	if not aiming and not _direct():
		aim(row)
		return
	var command := {"type": "coop" if cooperative else "attack", "target": slot}
	if not physical:
		command.type = "magic" if magic else "item" if side == "party" else "throw"
		command["magic_id" if magic else "goods_id"] = rows[row]
	if side == "enemies" and not group:
		app.battle_target = slot
	app._do_combat(command)


func cancel() -> void:
	if aiming and not physical:
		app._ui_epoch += 1
		aiming = false
		_mouse_moved = false
		book.show()
		var target_btn := list.get_child(row) as Button
		if target_btn.has_focus():
			browse(row)
		else:
			target_btn.grab_focus()
		scroll.scroll_vertical = _scroll_return
	elif magic or physical:
		app._options(false)
	else:
		app.token = ""
		app._refresh()


func navigate(key: Key, echo: bool) -> bool:
	if key == KEY_ESCAPE:
		if not echo:
			cancel()
	elif key == KEY_ENTER:
		if not echo:
			if back.has_focus():
				cancel()
			else:
				confirm()
	elif key in [KEY_LEFT, KEY_RIGHT, KEY_Q, KEY_R] and not aiming:
		var tabs := _tabs()
		var cur_tab := 0
		for i in tabs.size():
			if tabs[i].id == _category:
				cur_tab = i
				break
		var step := 1 if key in [KEY_RIGHT, KEY_R] else -1
		var next_tab := posmod(cur_tab + step, tabs.size())
		_apply_category_filter(tabs[next_tab].id, true)
	elif key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_Q, KEY_R]:
		if not aiming and visible_indices.is_empty():
			return true
		var step := 1 if key in [KEY_RIGHT, KEY_DOWN, KEY_R] else -1
		if aiming:
			if eligible.is_empty():
				return true
			choose(eligible[posmod(eligible.find(slot) + step, eligible.size())])
		else:
			var pos := visible_indices.find(row)
			var next_pos := clampi(pos + step, 0, visible_indices.size() - 1) if magic else posmod(pos + step, visible_indices.size())
			var next_idx := visible_indices[next_pos]
			var btn := list.get_child(next_idx) as Button
			if btn.has_focus():
				browse(next_idx)
			else:
				btn.grab_focus()
	elif key in [KEY_PAGEUP, KEY_PAGEDOWN] and not aiming:
		if Input.is_key_pressed(KEY_SHIFT):
			var dbar := description.get_v_scroll_bar()
			dbar.value += dbar.page * (1 if key == KEY_PAGEDOWN else -1)
		elif not visible_indices.is_empty():
			var pos := visible_indices.find(row)
			var step := PAGE_SIZE if key == KEY_PAGEDOWN else -PAGE_SIZE
			var next_pos := clampi(pos + step, 0, visible_indices.size() - 1)
			var next_idx := visible_indices[next_pos]
			var btn := list.get_child(next_idx) as Button
			if btn.has_focus():
				browse(next_idx)
			else:
				btn.grab_focus()
	else:
		return false
	return true
