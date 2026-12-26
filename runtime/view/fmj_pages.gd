extends RefCounted
## Only presentations live here. No draft selection is serialized into a save.
const Ink = preload("res://view/fmj_ink.gd")
const Details = preload("res://src/chapter1/chapter_item_details.gd")
const Icons = preload("res://src/chapter1/chapter_item_icons.gd")
const Quests = preload("res://view/fmj_quests.gd")
const GOLD := Ink.GOLD
const JADE := Ink.JADE
const PAPER := Ink.LIGHT
const MAIN := ["人物","术法","行囊","系统"]
const PARTS := [4,7,5,6,2,3,0,1]
const STATS := ["attack","defense","speed","lingli","luck"]
const LIB_SIZE := 9
var app
var notes: Array = []
var trail: Array[Array] = []
var chapter := 0
var page_cursor := 0
var goal_cursor := 0
var group_index := 0
var return_to_map := ""


func _init(owner) -> void:
	app = owner


func reset() -> void:
	trail.clear()
	goal_cursor = 0
	group_index = 0
	return_to_map = ""


func remember(page: String, args := []) -> void:
	trail.append([page,args])


func back() -> void:
	if not trail.is_empty():
		var prior: Array = trail.pop_back()
		callv(prior[0],prior[1])
	elif app.started:
		app._resume_game()
	else:
		app._title(&"Continue")


func _page(id: String) -> Panel:
	app.pending_move = Vector2i.ZERO
	app.touch.cancel()
	app.menu_open = true
	app._clear_overlay()
	var p: Panel = app._panel(Ink.PAGE)
	p.name = id
	Ink.clear(p)
	return p


func _back_button(p: Control, cb: Callable = Callable(), caption := "返回", x := 931, y := 614, inset := 30) -> Button:
	var b: Button = app._button(p,caption,Rect2(x,y,163,56),cb if cb.is_valid() else back)
	b.name = "Back"
	Ink.unboxed(b,20,false,inset)
	return b


func _portrait(p: Control, id: String, rect: Rect2) -> TextureRect:
	var image := Ink.picture(p,app.stage.cast.portraits.portrait(id),rect)
	image.name = "Portrait" + id.right(1)
	return image


func _meter(p: Control, x: float, y: float, w: float, val: int, cap: int, color: Color) -> void:
	Ink.rect(p,Rect2(x,y,w,4),Color("99a5bc52"))
	if cap > 0 and val > 0:
		Ink.rect(p,Rect2(x,y,w*clampf(float(val)/cap,0.,1.),4),color)


func _vitals(p: Control, a: Dictionary, origin: Vector2, width: int, step := 41, exp := false) -> void:
	for i in (3 if exp else 2):
		var val: int = [a.hp,a.mp,a.get("experience",0)][i]
		var cap: int = [a.max_hp,a.max_mp,a.get("next_level_exp",0)][i]
		var y := origin.y + step*i
		var color: Color = [Ink.VITAL,Ink.SPIRIT,JADE][i]
		Ink.label(p,["生命","真气","经验"][i],Rect2(origin.x,y,60,31),16,JADE)
		Ink.number(p,"%d / %d" % [val,cap] if cap > 0 else "已满级" if i == 2 else str(val),Rect2(origin.x+55,y,width-55,31),18,PAPER)
		_meter(p,origin.x,y+32,width,val,cap,color)


func _overview(p: Control) -> void:
	var state: Dictionary = app.session.state
	var single: bool = state.party.size() == 1
	for i in state.party.size():
		var actor: Dictionary = state.actors[state.party[i]]
		var y: int = 153 if single else 61+i*121
		var x := 825 if single else 766
		_portrait(p,state.party[i],Rect2(501,67,308,308) if single else Rect2(623,y-3,124,124))
		var line := Ink.label(p,actor.name,Rect2(x,y,235,41),32 if single else 23,PAPER,Ink.SERIF)
		Ink.fitted(line,146)
		Ink.number(p,"%d 级" % int(actor.level),Rect2(x+155,y+4,80,36),17,JADE)
		_vitals(p,actor,Vector2(x,y+53 if single else y+38),235,46 if single else 36)
	var main: Dictionary = Quests.current(app.session)
	var other := Quests.side(app.session)
	var pos := 413 if single else 449
	Ink.label(p,"主线",Rect2(507,pos+4,64,37),17,Ink.SPIRIT)
	var name := Ink.label(p,main.title,Rect2(572,pos-6,494,53),28,PAPER,Ink.SERIF)
	name.name = "MainTitle"
	var text := Ink.label(p,main.action,Rect2(506,pos+47,555,64),19,PAPER,Ink.BODY,HORIZONTAL_ALIGNMENT_LEFT,true)
	text.name = "MainGoal"
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if not other.is_empty():
		var line := Ink.label(p,other[0].action,Rect2(570,pos+104,506,56),16,JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_LEFT,true)
		line.name = "SideGoal"
		Ink.label(p,"支线"+(" %d" % other.size() if other.size()>1 else ""),Rect2(506,pos+104,62,56),16,Ink.SPIRIT)
	var place := str(app.content.display_scene_name(state))
	Ink.label(p,place,Rect2(507,629,350,44),19,JADE,Ink.SERIF)
	Ink.number(p,"%d 两" % int(state.currency),Rect2(853,629,207,44),21,PAPER)


func menu() -> void:
	reset()
	_field_menu()


func _field_menu(section := -1, selected := 0) -> void:
	var p := _page("SystemMenu")
	p.set_meta("section",section)
	# A pair of local washes leaves an opening onto the paused world.
	Ink.shade(p,[Color("101325f6"),Color("101525e8"),Color("101524da"),Color("0e102353"),Color("0e122090"),Color("101427dd"),Color("10172ad0"),Color("121729d9"),Color("14182bdc"),Color("101326e6")])
	Ink.shade(p,[Color("13162800"),Color("12172962"),Color("0c1124df")],true,Rect2(0,336,1120,384))
	var system := section == 3
	Ink.label(p,"系统" if system else "行走江湖",Rect2(41,38,380,84),44,PAPER,Ink.BRUSH)
	_overview(p)
	var names := ["读取存档","保存进度","设置","修改器","退出游戏"] if system else ["人物","术法","行囊","任务","地图","术法图鉴","系统"]
	var shortcuts := ["F9","F5","","F10",""] if system else ["","","B","","M","",""]
	if not system:
		if app.session.state.world.map_id in ChapterSession.INNS:
			names.insert(6,"客栈投宿")
			shortcuts.insert(6,"R")
		elif app.session.can_return_to_plain():
			names.insert(6,"返回原野陌")
			shortcuts.insert(6,"")
	var rows: Array[Button] = []
	for i in names.size():
		var word := str(names[i])
		var y := 159 + i*72 if system else 143+i*51+(12 if i>=3 else 0)+(13 if word == "系统" else 0)
		var b: Button = app._button(p,word,Rect2(6,y,269,49 if not system else 58),_select_menu.bind(section,i,word))
		b.name = ("Action%d" % i) if system else ("Main%d" % MAIN.find(word) if word in MAIN else "Extra%d" % (i-3))
		Ink.unboxed(b,24 if word != "术法图鉴" else 22,false,42,word == "退出游戏")
		if word == "保存进度" and not app.session.runtime().save_enabled:
			b.disabled = true
			Ink.label(b,"此时不可用",Rect2(158,4,110,47),15,JADE)
		elif not str(shortcuts[i]).is_empty():
			var key: Label = app._hint(b,Rect2(185,0,65,b.size.y),shortcuts[i],"","")
			key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rows.append(b)
	var close := _back_button(p,_field_menu.bind(-1,_system_index()) if system else app._resume_game,"返回" if system else "返回江湖",7,579,42)
	close.size.x = 243

	p.set_meta("rows",rows)
	if system:
		app._hint(p,Rect2(48,632,412,39),"F5 / F9 使用存档 1      F12 截图","方向键选择    A 确认    B 返回")
	else:
		app._hint(p,Rect2(48,632,422,39),"Tab 切组    Esc 返回" + ("    T 天色" if app._outdoors() else ""),"肩键切组    A 确认    B 返回")
	rows[clampi(selected,0,rows.size()-1)].grab_focus()


func _system_index() -> int:
	return 7 if app.session.state.world.map_id in ChapterSession.INNS or app.session.can_return_to_plain() else 6


func _select_menu(section: int, index: int, word: String) -> void:
	if word == "保存进度" and not app.session.runtime().save_enabled:
		app._toast("此时不能存档")
		return
	if word == "退出游戏":
		app._ask_quit()
		return
	if word == "修改器":
		app.get_node("DebugModifier")._toggle()
		return
	if word == "系统":
		_field_menu(3)
		return
	if word == "返回原野陌":
		_return_to_plain()
		return
	remember("_field_menu",[section,index])
	match word:
		"人物": character()
		"术法": bag("术法")
		"行囊": bag("药品")
		"任务": journal()
		"地图": app._open_map()
		"术法图鉴": library()
		"客栈投宿": inn()
		"读取存档": app._save_menu(false)
		"保存进度": app._save_menu(true)
		"设置": app._settings()


func _menu_key(p: Panel, key: Key) -> bool:
	var rows: Array = p.get_meta("rows")
	var index := rows.find(app.get_viewport().gui_get_focus_owner())
	var system: bool = p.get_meta("section") == 3
	if key == KEY_ESCAPE:
		p.get_node("Back").pressed.emit()
		return true
	if key in [KEY_TAB,KEY_Q,KEY_R]:
		if system:
			_field_menu(-1,6 if app.session.state.world.map_id in ChapterSession.INNS else 3)
		elif index < 3:
			group_index = maxi(index,0)
			rows[3].grab_focus()
		else:
			rows[group_index].grab_focus()
		return true
	if key in [KEY_B,KEY_M]:
		var entry := "Main2" if key == KEY_B else "Extra1"
		if p.has_node(entry):
			p.get_node(entry).pressed.emit()
		return true
	return _rows(rows,key)


func _rows(rows: Array,key: Key) -> bool:
	if key not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_ENTER,KEY_TAB]:
		return false
	var active := rows.filter(func(row): return row.visible and not row.disabled and row.is_inside_tree())
	if active.is_empty():
		return false
	var i := active.find(app.get_viewport().gui_get_focus_owner())
	if i < 0:
		active[0].grab_focus()
	elif key == KEY_ENTER:
		active[i].pressed.emit()
	else:
		var step := -1 if key in [KEY_LEFT,KEY_UP] else 1
		active[posmod(i+step,active.size())].grab_focus()
	return true


func route_input(event: InputEvent) -> bool:
	if not app.menu_open or app._quit_panel:
		return false
	var right: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	var key: Key = KEY_ESCAPE if right else app._battle_key(event)
	if key == KEY_NONE:
		return false
	if event is InputEventKey and event.echo and key in [KEY_ENTER,KEY_ESCAPE,KEY_M,KEY_B,KEY_TAB]:
		return true
	if app.overlay.has_node("InventoryBrowser"):
		return false
	for id in ["SystemMenu","PartyBook","QuestJournal","Notebook","Inn","SaveBrowser","MapBrowser"]:
		var p: Panel = app.overlay.get_node_or_null(id)
		if not p:
			continue
		if id == "SystemMenu":
			return _menu_key(p,key)
		if id == "MapBrowser" and p.area_picker.get_popup().visible:
			return false
		if key == KEY_ESCAPE:
			p.get_node("Back").pressed.emit()
			return true
		match id:
			"PartyBook": return _book_key(p,key)
			"QuestJournal","Notebook": return _journal_key(p,key)
			"Inn": return app.controls.group(p,key)
			"SaveBrowser": return _slot_key(p,key)
			"MapBrowser": return p.navigate(key)
	return false


func bag(tab: String, actor := 0, id := "") -> void:
	app.item_menu.open(tab,actor,id)


func team(actor := 0, all_spells := false, index := 0) -> void:
	if all_spells:
		library(actor,index)
	else:
		character(actor)


func actor_tabs(p: Control, selected: int, at: Vector2, choose: Callable, light := false) -> void:
	var state: Dictionary = app.session.state
	if state.party.size() < 2:
		return
	for i in state.party.size():
		var tab: Button = app._button(p,state.actors[state.party[i]].name,Rect2(at.x+126*i,at.y,119,46),choose.bind(i))
		tab.name = "Actor%d" % i
		Ink.button(tab,light)
		tab.toggle_mode = true
		tab.set_pressed_no_signal(i == selected)
		tab.add_theme_font_size_override("font_size",18)


func character(actor := 0,slot := 4) -> void:
	var state: Dictionary = app.session.state
	chapter = clampi(actor,0,state.party.size()-1)
	var a: Dictionary = state.actors[state.party[chapter]]
	var p := _page("PartyBook")
	p.set_meta("people",true)
	p.set_meta("count",app.item_menu._known_spells(a).size())
	p.set_meta("actor",chapter)
	Ink.shade(p,[Color("13172b61"),Color("171e3171"),Color("11172cde"),Color("141927ed"),Color("151c2df2"),Color("11192ae1")])
	Ink.shade(p,[Color("10132600"),Color("16172a70"),Color("0c1023cf")],true,Rect2(0,245,1120,475))
	_portrait(p,a.id,Rect2(-109,107,523,523))
	app._wash(p,Rect2(-145,412,615,308),[Color("10152800"),Color("10152845"),Color("101528fa"),Color("101528e0")],true)
	Ink.label(p,a.name,Rect2(35,509,368,90),47,PAPER,Ink.BRUSH)
	Ink.label(p,"等级  %d" % a.level,Rect2(39,599,180,40),21,JADE)
	if state.party.size() > 1:
		Ink.shade(p,[Color("0b1529cf"),Color("0d1629ab"),Color("0c172500")],true,Rect2(0,-19,1120,187))
	actor_tabs(p,chapter,Vector2(28,41),_swap_character)
	Ink.label(p,"修为",Rect2(395,83,232,64),30,PAPER,Ink.SERIF)
	_vitals(p,a,Vector2(397,166),235,57,true)
	for i in STATS.size():
		var stat: String = STATS[i]
		Ink.label(p,Details.STAT_NAMES[stat],Rect2(397,364+i*46,140,42),18,JADE)
		Ink.number(p,str(int(a[stat])),Rect2(526,364+i*46,106,42),22,PAPER)
	Ink.label(p,"正在穿戴",Rect2(728,83,325,64),28,PAPER,Ink.SERIF)
	var rows: Array[Button] = []
	var worn: Array = a.get("equipment_ids",[])
	for i in PARTS.size():
		var part: int = PARTS[i]
		var item: Dictionary = app.content.goods.get(worn[part] if worn.size()>part else "",{})
		var b: Button = app._button(p,"",Rect2(693,157+55*i,387,54),_change_part.bind(actor,part))
		b.name = "EquipmentSlot%d" % part
		b.set_meta("slot",part)
		Ink.button(b,false,"line")
		var kind: int = [6,6,5,3,7,2,4,1][part]
		var art := Ink.picture(b,Icons.texture(kind,false,item.get("name","")),Rect2(24,10,34,34))
		if item.is_empty():
			art.modulate.a = .34
		Ink.label(b,Details.slot_name(part),Rect2(76,0,97,53),17,JADE)
		var current := Ink.label(b,item.get("name","空位"),Rect2(176,0,187,53),20,PAPER if not item.is_empty() else JADE,Ink.SERIF,HORIZONTAL_ALIGNMENT_RIGHT)
		Ink.fitted(current,185)
		rows.append(b)
		b.focus_entered.connect(_focus_part.bind(part))
	p.set_meta("parts",rows)
	_back_button(p)
	app._hint(p,Rect2(394,622,515,42),("Q / R 切人     " if state.party.size()>1 else "")+"上下选部位    回车换装    Esc 返回",("肩键切人     " if state.party.size()>1 else "")+"上下选部位    A 换装    B 返回","轻触装备部位进行换装")
	rows[maxi(0,PARTS.find(slot))].grab_focus()


func _swap_character(actor: int) -> void:
	character(actor,page_cursor)


func _focus_part(part: int) -> void:
	page_cursor = part


func _change_part(actor: int, part: int) -> void:
	remember("character",[actor,part])
	bag("装备",actor,"slot:%d" % part)


func library(actor := 0,index := 0) -> void:
	var state: Dictionary = app.session.state
	chapter = clampi(actor,0,state.party.size()-1)
	var a: Dictionary = state.actors[state.party[chapter]]
	var known: Array = app.item_menu._known_spells(a)
	var ids: Array = app.content.magics.keys()
	var p := _page("PartyBook")
	p.set_meta("people",false)
	p.set_meta("actor",chapter)
	p.set_meta("count",ids.size())
	page_cursor = clampi(index,0,ids.size()-1)
	Ink.shade(p,[Color("121a2df4"),Color("141a2ced"),Color("141931d4"),Color("141a2be3"),Color("15172bd4")])
	Ink.label(p,"术法图鉴",Rect2(47,34,372,76),41,PAPER,Ink.BRUSH)
	Ink.label(p,"仅供查阅",Rect2(249,48,190,48),18,Ink.SPIRIT)
	actor_tabs(p,chapter,Vector2(663,47),_swap_library)
	if ids.is_empty():
		Ink.label(p,"暂无收录的术法",Rect2(61,208,573,64),24,PAPER)
		_back_button(p).grab_focus()
		return
	var start := page_cursor / LIB_SIZE * LIB_SIZE
	for i in range(start,mini(start+LIB_SIZE,ids.size())):
		var magic: Dictionary = app.content.magics[ids[i]]
		var b: Button = app._button(p,"",Rect2(35,130+(i-start)*51,376,50),_library_line.bind(i))
		b.name = "Spell%d" % i
		b.set_meta("number",i)
		Ink.button(b,false,"line")
		Ink.number(b,"%03d" % (i+1),Rect2(9,0,51,49),15,JADE)
		Ink.label(b,magic.name,Rect2(86,0,189,49),20,PAPER,Ink.SERIF)
		if ids[i] in known:
			Ink.label(b,"已习得",Rect2(271,0,90,49),16,Ink.SPIRIT)
		if i == page_cursor:
			b.grab_focus()
	var previous: Button = app._button(p,"上页",Rect2(39,608,100,55),_library_line.bind(maxi(0,page_cursor-LIB_SIZE)))
	var next: Button = app._button(p,"下页",Rect2(296,608,100,55),_library_line.bind(mini(ids.size()-1,page_cursor+LIB_SIZE)))
	previous.disabled = start == 0
	next.disabled = start+LIB_SIZE >= ids.size()
	Ink.label(p,"%d / %d" % [start/LIB_SIZE+1,ceili(float(ids.size())/LIB_SIZE)],Rect2(138,608,158,55),19,PAPER,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	var current: Dictionary = app.content.magics[ids[page_cursor]]
	Ink.label(p,current.name,Rect2(495,173,490,90),42,PAPER,Ink.SERIF)
	Ink.label(p,"%s   ·   %s" % [a.name,"已习得" if ids[page_cursor] in known else "未习得"],Rect2(499,268,480,38),18,Ink.SPIRIT)
	var detail: RichTextLabel = app._rich(p,Details.magic_text(current),Rect2(499,329,538,260),19)
	detail.name = "SpellDetail"
	detail.add_theme_color_override("default_color",PAPER)
	detail.scroll_active = true
	detail.add_theme_constant_override("line_separation",6)
	_back_button(p)
	app._hint(p,Rect2(491,616,444,44),"上下选招    左右翻页    Esc 返回","上下选招    左右翻页    B 返回","轻触招式查看资料")


func _library_line(index: int) -> void:
	library(chapter,index)


func _swap_library(actor: int) -> void:
	library(actor,page_cursor)


func _book_key(p: Panel,key: Key) -> bool:
	var count: int = app.session.state.party.size()
	var delta := -1 if key in [KEY_UP,KEY_Q,KEY_LEFT,KEY_PAGEUP] else 1
	var actor := posmod(chapter + delta, count)
	if p.get_meta("people"):
		if key in [KEY_LEFT,KEY_RIGHT,KEY_TAB,KEY_Q,KEY_R]:
			if count > 1:
				_swap_character(actor)
			return true
		return _rows(p.get_meta("parts"),key)
	if key in [KEY_TAB,KEY_Q,KEY_R]:
		_swap_library(actor)
		return true
	if key in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_PAGEUP,KEY_PAGEDOWN]:
		var by := 1 if key in [KEY_UP,KEY_DOWN] else LIB_SIZE
		_library_line(clampi(page_cursor + delta * by,0,p.get_meta("count")-1))
		return true
	return key == KEY_ENTER


func _return_to_plain() -> void:
	var result: Dictionary = app.session.return_to_plain()
	app._resume_game()
	if not result.ok:
		app._toast(result.error)


func inn() -> void:
	var vm: ChapterSession = app.session
	var quote := vm.inn_quote()
	var p := _page("Inn")
	Ink.shade(p,[Color("251a22fa"),Color("211722e7"),Color("171423bb"),Color("20152843"),Color("1b182799"),Color("231b2be9"),Color("281b29ee")])
	Ink.shade(p,[Color("14132600"),Color("141326ec")],true,Rect2(0,329,1120,391))
	Ink.label(p,app.content.display_scene_name(vm.state),Rect2(52,78,480,52),22,JADE)
	Ink.label(p,"歇息一晚",Rect2(49,147,461,109),51,PAPER,Ink.BRUSH)
	Ink.label(p,"同行众人恢复全部生命与真气",Rect2(53,273,465,47),22,PAPER,Ink.SERIF)
	var cost := ChapterSession.ROOM_RATE
	for i in 3:
		Ink.label(p,["现有","房钱","投宿后"][i],Rect2(53,364+i*51,170,46),19,JADE)
		var amount: int = [vm.state.currency,cost,vm.state.currency-cost][i]
		var label := Ink.number(p,("%d 两" % amount) if amount >= 0 else "还差 %d 两" % -amount,Rect2(196,364+i*51,200,46),24,PAPER if amount >= 0 else Color("ffb090"))
		if i == 1:
			label.name = "RoomRate"
	var party: Array = vm.state.party
	for i in party.size():
		var actor: Dictionary = vm.state.actors[party[i]]
		var y := 270 - 83*(party.size()-1) + i*158
		_portrait(p,party[i],Rect2(634,y,138,138))
		Ink.label(p,actor.name,Rect2(795,y,263,40),23,PAPER,Ink.SERIF)
		_vitals(p,actor,Vector2(795,y+42),235)
	if not quote.ok:
		Ink.label(p,quote.error,Rect2(54,525,585,54),19,Color("ffbb9c"))
	var close := _back_button(p,back,"返回",22,603)
	var pay: Button = app._button(p,"付费投宿",Rect2(209,603,198,56),_pay)
	pay.name = "Rest"
	Ink.unboxed(pay,22)
	pay.disabled = not quote.ok
	close.grab_focus()


func _pay() -> void:
	var answer: Dictionary = app.session.rest_at_inn()
	if answer.ok:
		app._resume_game()
	else:
		inn()
	app._toast("歇息完毕，众人生命与真气已恢复" if answer.ok else answer.error)


func confirm_discard(id: String) -> void:
	var item: String = app.content.goods[id].name
	var stock := int(app.session.state.inventory.get(id,0))
	var message := "将丢弃 1 件，行囊中剩余 %d 件。丢弃后无法取回。" % maxi(0,stock-1)
	var commit := func():
		var result: Dictionary = app.session.discard(id)
		if result.ok and app.item_menu.has_method("after_consuming"):
			app.item_menu.after_consuming(id)
		else:
			app.item_menu.inventory()
		app._toast("已丢弃一件「%s」" % item if result.ok else result.error)
	app._confirm("Discard","丢弃「%s」？" % item,message,"确认丢弃",commit,app.item_menu.inventory)


func _read(slot: int) -> Dictionary:
	return app.saves.load_slot(slot,"fmj-chapter1-candidate",app.content.identity)


func _describe(slot: int, saved: Dictionary) -> Dictionary:
	var result := {"title":"空白存档","time":"","length":"","party":"","recovered":false}
	if not saved.ok:
		if saved.error != "not_found":
			result.title = "无法读取"
			result.party = app._save_failure_message(str(saved.error))
		return result
	var data: Dictionary = saved.value
	result.title = app.content.display_scene_name(data)
	result.recovered = saved.get("recovered",false)
	var stamp: int = app.saves.modified_at(slot,result.recovered)
	if stamp > 0:
		result.time = Time.get_datetime_string_from_unix_time(stamp + Time.get_time_zone_from_system().bias*60,true).left(16)
	else:
		result.time = "时间未知"
	var minutes := int(data.get("playtime_ms",0))/60000
	result.length = "%02d:%02d" % [minutes/60,minutes%60]
	var members := PackedStringArray()
	for id in data.party:
		var a: Dictionary = data.actors[id]
		members.append("%s %d级" % [a.name,a.level])
	result.party = "   ".join(members)
	return result


func slots(saving: bool,mode := "",selected := 1) -> void:
	var p := _page("SaveBrowser")
	p.set_meta("mode",mode)
	p.set_meta("saving",saving)
	Ink.shade(p,[Color("18172ad9"),Color("11162cf4"),Color("12162dec"),Color("11152ee1"),Color("121729e4"),Color("15172bc7")],true)
	var title := ("保存进度" if saving else "读取存档") if mode.is_empty() else mode
	Ink.label(p,title,Rect2(54,43,486,94),42,PAPER,Ink.BRUSH)
	var context := "选择存档位，再选择本机 JSON 文件" if mode == "导入存档" else "选择要导出的存档" if mode == "导出存档" else "F5 快存和 F9 快读使用存档 1"
	Ink.label(p,context,Rect2(535,62,516,45),18,JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var slot := i+1
		var saved := _read(slot)
		var summary := _describe(slot,saved)
		var b: Button = app._button(p,"",Rect2(38,151+i*142,1031,135),_select_slot.bind(p,slot))
		b.name = "Slot%d" % slot
		b.set_meta("summary",summary)
		Ink.button(b,false,"line")
		Ink.label(b,"%02d" % slot,Rect2(29,7,125,118),39,Ink.SPIRIT if saved.ok else JADE,Ink.SERIF)
		var scene := Ink.label(b,summary.title,Rect2(136,20 if saved.ok or saved.error != "not_found" else 42,377,52),25,PAPER if saved.ok else JADE,Ink.SERIF)
		Ink.fitted(scene,374)
		var party := Ink.label(b,summary.party,Rect2(137,72,572,42),17,JADE)
		Ink.fitted(party,560)
		if saved.ok:
			if summary.recovered:
				Ink.label(b,"从备份恢复",Rect2(515,18,187,52),16,Color("ffb497"))
			Ink.number(b,summary.length,Rect2(683,21,309,43),23,PAPER)
			Ink.number(b,summary.time,Rect2(685,71,307,46),17,JADE)
		if slot == selected:
			b.grab_focus()
	if not mode.is_empty():
		_back_button(p,slots.bind(saving,"",selected))
	else:
		if OS.has_feature("web"):
			var export_btn: Button = app._button(p,"导出存档",Rect2(28,613,210,56),slots.bind(saving,"导出存档",selected))
			var import_btn: Button = app._button(p,"导入存档",Rect2(267,613,204,56),slots.bind(saving,"导入存档",selected))
			Ink.unboxed(export_btn,20)
			Ink.unboxed(import_btn,20)
		else:
			app._hint(p,Rect2(62,623,769,39),"上下选择   回车确认   Esc 返回","上下选择    A 确认    B 返回","轻触存档位")
		_back_button(p)


func _slot_key(p: Panel,key: Key) -> bool:
	var rows: Array = p.get_children().filter(func(node): return node is Button)
	var focus = app.get_viewport().gui_get_focus_owner()
	if key in [KEY_TAB,KEY_Q,KEY_R]:
		rows[0 if rows.find(focus) >= 3 else 3].grab_focus()
		return true
	if rows.find(focus) < 3 and key in [KEY_LEFT,KEY_RIGHT]:
		return true
	return _rows(rows.slice(0,3) if rows.find(focus)<3 else rows.slice(3),key)


func _select_slot(p: Panel,slot: int) -> void:
	var mode: String = p.get_meta("mode")
	var saving: bool = p.get_meta("saving")
	if mode == "导出存档":
		app.saves.download(slot)
	elif mode == "导入存档":
		app.saves.choose(p,slot,saving)
	else:
		select_save(slot,saving)


func select_save(slot: int,saving: bool,quick := false) -> void:
	var saved := _read(slot)
	var description := _describe(slot,saved)
	if not saved.ok:
		if not saving or saved.error != "not_found":
			app._toast(app._save_failure_message(str(saved.error)))
			return
		app._execute_slot(slot,true)
		return
	if not saving and not app.started:
		app._execute_slot(slot,false)
		return
	var message := "%s    %s    %s\n" % [description.title,description.time,description.party]
	if saving:
		message += "当前进度将写入此处，原进度保留为上一份备份。"
	else:
		message += ("将使用备份恢复。" if description.recovered else "") + "当前未保存的进度将丢失。"
	var question := ("覆盖存档 %d？" if saving else "读取存档 %d？") % slot
	var cancel: Callable = app._resume_game if quick else slots.bind(saving,"",slot)
	app.menu_open = true
	app.pending_move = Vector2i.ZERO
	var p: Panel = app._confirm("SaveConfirm",question,message,"确认覆盖" if saving else "确认读取",app._execute_slot.bind(slot,saving),cancel)
	p.set_meta("saving",saving)
	p.set_meta("slot",slot)


# Test-only type specimen uses the same live fonts as the game.
func _book(id: String,title: String,subtitle: String,rect := Rect2(32,28,1056,630)) -> Panel:
	var p := _page(id)
	p.position = rect.position
	p.size = rect.size
	Ink.shade(p,[Color("171a30e8"),Color("1c2233ed")])
	Ink.label(p,title,Rect2(34,12,350,62),32,PAPER,Ink.SERIF)
	Ink.label(p,subtitle,Rect2(409,20,565,48),17,JADE)
	return p


func record(command: Dictionary) -> void:
	if command.kind == "new_game":
		notes.clear()
	if command.get("opcode", "") not in ["SAY", "MESSAGE", "LEARNMAGIC", "GAINGOODS"]:
		return
	var r: Dictionary = app.session.request()
	var text := str(r.get("text", "")).strip_edges()
	var clue: bool = r.get("kind") == "reward"
	for word in [
		"去",
		"找",
		"请",
		"交给",
		"救",
		"帮",
		"带回",
		"务必",
		"前往",
		"必须",
		"拿到",
		"得到",
		"需要",
		"打听",
		"拜访",
		"回山",
		"完成"
	]:
		if word in text:
			clue = true
			break
	if text.is_empty():
		return
	var key := "%s@%d" % [app.session.runtime().script, command.source]
	for old in notes:
		if old.key == key:
			notes.erase(old)
			break
	notes.push_front(
		{
			"key": key,
			"title": app.content.display_scene_name(app.session.state),
			"text": text,
			"clue": clue
		}
	)
	if notes.size() > 1024:
		notes.pop_back()


func restore(rows: Variant) -> void:
	notes.clear()
	if rows is Array:
		for row in rows.slice(0, 1024):
			if (
				row is Dictionary
				and row.get("key") is String
				and row.get("title") is String
				and row.get("text") is String
			):
				notes.append(
					{
						"key": row.key.left(48),
						"title": row.title.left(20),
						"text": row.text.left(512),
						"clue": row.get("clue", true) == true
					}
				)


# Only a unique, named place the player has visited may receive a task marker.
# Do not infer locations from story flags, unseen exits or future trail notes.
func _known_place(action: String) -> String:
	var known: Dictionary = app.map_journal.data.regions
	var matches: Array[String] = []
	for key in known:
		var title := str(known[key].title).strip_edges()
		if title.length() < 2 or not action.contains(title):
			continue
		matches.append(key)
	if matches.size() != 1:
		return ""
	var name := str(known[matches[0]].title).strip_edges()
	var prefix := action.left(action.find(name))
	if prefix.ends_with("从") or prefix.ends_with("离开") or prefix.ends_with("走出"):
		return ""
	return matches[0]


func _read_map(key: String) -> void:
	if not trail.is_empty() and trail.back()[0] == "_restore_map":
		trail.pop_back()
	else:
		remember("select_goal",[goal_cursor])
	app._open_map()
	if not key.is_empty() and app.map_journal.data.regions.has(key):
		var p = app.overlay.get_node("MapBrowser")
		p._select_place(key)
		p.global_canvas.focus_route()


func _restore_map(key: String, detail: bool) -> void:
	app._open_map()
	var p = app.overlay.get_node("MapBrowser")
	if detail:
		p._show_region(key)
	else:
		p._select_place(key)
		p.global_canvas.focus_route()


func _map_journal() -> void:
	var p = app.overlay.get_node("MapBrowser")
	if not trail.is_empty() and trail.back()[0] == "select_goal":
		back()
		return
	remember("_restore_map",[p.selected_key,p.canvas == p.detail_canvas])
	journal()


func journal(show_all := false, page := 0) -> void:
	goal_cursor = 0
	if show_all:
		notebook(true,page)
		return
	select_goal(0)


func select_goal(i: int) -> void:
	var p := _page("QuestJournal")
	var book: ChapterMapJournal = app.map_journal
	var goals := [Quests.current(app.session)] + Quests.side(app.session)
	goal_cursor = clampi(i,0,goals.size()-1)
	var active: Dictionary = goals[goal_cursor]
	return_to_map = _known_place(active.action)
	p.set_meta("count",goals.size())
	p.set_meta("goal",goal_cursor)
	p.set_meta("known",return_to_map)
	Ink.shade(p,[Color("19192c00"),Color("15172888"),Color("0b1124ef")],true,Rect2(0,235,1120,380))
	if goals.size() > 1:
		Ink.shade(p,[Color("13162800"),Color("111426df"),Color("101427df")],false,Rect2(515,0,536,720))
	Ink.sheet(p,Color("faf6ee"),Color("dbe0e0"),655.,-.072)
	var accent := Ink.RUST if goal_cursor == 0 else Ink.BLUE
	Ink.label(p,"主线" if not goal_cursor else "支线",Rect2(50,71,92,45),22,accent,Ink.SERIF)
	Ink.label(p,"行旅手记",Rect2(167,71,418,45),17,Ink.FAINT)
	var title := Ink.label(p,active.title,Rect2(44,136,542,89),54,Ink.INK,Ink.BRUSH)
	Ink.fitted(title,525,30)
	Ink.label(p,"下一步",Rect2(51,260,205,38),18,accent)
	var next := Ink.label(p,active.action,Rect2(49,306,524,148),25,Ink.INK,Ink.SERIF,HORIZONTAL_ALIGNMENT_LEFT,true)
	next.name = "MainAction" if goal_cursor == 0 else "SideAction%d" % goal_cursor
	next.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	next.add_theme_constant_override("line_spacing",8)
	var map_title := "查看地图" if return_to_map.is_empty() else "查看  " + book.title_for(return_to_map)
	var map: Button = app._button(p,map_title,Rect2(17,480,386,56),_read_map.bind(return_to_map))
	Ink.unboxed(map,21,true,34)
	map.name = "Location"
	Ink.label(p,"只显示到访地点" if return_to_map.is_empty() else "已到访",Rect2(409,482,207,54),16,Ink.FAINT)
	var notes_button: Button = app._button(p,"见闻  %d" % notes.size(),Rect2(17,544,330,53),notebook.bind(false,0))
	notes_button.name = "Notes"
	Ink.unboxed(notes_button,21,true,34)
	var maps := {}
	for region in book.data.regions.values():
		maps[region.map_id] = true
	Ink.label(p,"足迹   %d / %d 张地图     %d 处区域     %d 条路线" % [maps.size(),app.content.maps.size(),book.data.regions.size(),book.data.edges.size()],Rect2(51,614,530,43),16,Ink.FAINT)
	if goals.size() > 1:
		Ink.label(p,"进行中",Rect2(757,90,240,50),26,PAPER,Ink.SERIF)
		for j in goals.size():
			var row: Button = app._button(p,("主线   " if j == 0 else "支线   ") + goals[j].title,Rect2(709,159+j*66,382,59),select_goal.bind(j))
			row.name = "Goal%d" % j
			Ink.unboxed(row,20,false,44)
			if j == goal_cursor:
				row.grab_focus()
	else:
		map.grab_focus()
	Ink.label(p,"身在    " + book.title_for(book.current_key),Rect2(719,532,365,48),20,PAPER,Ink.SERIF)
	app._hint(p,Rect2(718,583,376,40),("上下切换   " if goals.size()>1 else "")+"M 地图   Tab 见闻","上下切换    A 地图    肩键见闻","轻触切换")
	_back_button(p)


func notebook(show_all := false, page := 0) -> void:
	var p := _page("Notebook")
	var entries := notes if show_all else notes.filter(func(note):return note.clue)
	var index := clampi(page,0,maxi(0,entries.size()-1))
	p.set_meta("all",show_all)
	p.set_meta("index",index)
	p.set_meta("count",entries.size())
	Ink.shade(p,[Color("10142aee"),Color("131832de"),Color("1a1f35e0"),Color("1a2034db"),Color("1c2134a0")])
	Ink.label(p,"见闻",Rect2(52,49,205,72),42,PAPER,Ink.BRUSH)
	for k in 2:
		var button: Button = app._button(p,"全部" if k else "线索",Rect2(202+k*117,63,105,49),notebook.bind(k==1,0))
		button.toggle_mode = true
		button.button_pressed = show_all == (k == 1)
	var close := _back_button(p,select_goal.bind(goal_cursor),"返回任务")
	if entries.is_empty():
		Ink.label(p,"尚未记录见闻" if notes.is_empty() else "暂无线索，仍可查阅全部见闻",Rect2(52,265,960,73),29,PAPER,Ink.SERIF)
		Ink.label(p,"交谈和获得物品时会自动记录。",Rect2(55,354,846,52),19,JADE)
		close.grab_focus()
		return
	var start := index / 7 * 7
	for k in range(start,mini(entries.size(),start+7)):
		var entry: Dictionary = entries[k]
		var row: Button = app._button(p,"",Rect2(46,142+(k-start)*63,362,62),notebook.bind(show_all,k))
		row.name = "Line%d" % k
		Ink.button(row,false,"line")
		Ink.label(row,entry.title,Rect2(14,3,335,27),16,Ink.SPIRIT)
		var line := str(entry.text).replace("\n"," ")
		Ink.label(row,line.left(15)+("…" if line.length()>15 else ""),Rect2(14,27,335,32),18,PAPER)
		if index == k:
			row.grab_focus()
	var current: Dictionary = entries[index]
	Ink.label(p,current.title,Rect2(473,167,566,67),32,PAPER,Ink.SERIF)
	var detail: RichTextLabel = app._rich(p,current.text,Rect2(475,270,550,310),21)
	detail.name = "NoteText"
	detail.add_theme_color_override("default_color",PAPER)
	detail.scroll_active = true
	detail.language = "zh"
	detail.add_theme_constant_override("line_separation",9)
	app._button(p,"上页",Rect2(30,610,105,53),notebook.bind(show_all,maxi(0,index-7))).disabled = start == 0
	Ink.label(p,"%d / %d" % [index+1,entries.size()],Rect2(141,610,145,53),18,PAPER,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
	app._button(p,"下页",Rect2(290,610,110,53),notebook.bind(show_all,mini(entries.size()-1,index+7))).disabled = start+7 >= entries.size()
	app._hint(p,Rect2(475,608,446,60),"上下选条    左右翻页    Tab 筛选","上下选条    左右翻页    肩键筛选","轻触选条，滑动读长文")


func _journal_key(p: Panel,key: Key) -> bool:
	var total: int = p.get_meta("count")
	if p.name == &"QuestJournal":
		if key in [KEY_M,KEY_ENTER]:
			_read_map(return_to_map)
		elif key in [KEY_TAB,KEY_Q,KEY_R]:
			notebook(false)
		elif key in [KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT] and total>1:
			select_goal(posmod(goal_cursor+(-1 if key in [KEY_UP,KEY_LEFT] else 1),total))
		else:
			return false
		return true
	var index: int = p.get_meta("index")
	var all_entries: bool = p.get_meta("all")
	if key in [KEY_TAB,KEY_Q,KEY_R]:
		notebook(not all_entries)
	elif key in [KEY_PAGEUP,KEY_PAGEDOWN] and total:
		var body: RichTextLabel = p.get_node("NoteText")
		body.get_v_scroll_bar().value += 205 if key == KEY_PAGEDOWN else -205
	elif key in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT] and total:
		var step := 1 if key in [KEY_UP,KEY_DOWN] else 7
		notebook(all_entries,clampi(index + (-step if key in [KEY_UP,KEY_LEFT] else step),0,total-1))
	elif key == KEY_ENTER:
		p.get_node("Back").pressed.emit()
	else:
		return false
	return true
