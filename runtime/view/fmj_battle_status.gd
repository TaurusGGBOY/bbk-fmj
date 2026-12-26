extends Panel
## The battle page reads live combatants, including temporary modifiers.
const Ink = preload("res://view/fmj_ink.gd")
const Rules = preload("res://src/chapter1/chapter_combat.gd")
const STATS := {"attack":"攻击", "defense":"防御", "speed":"身法"}
const AILMENTS := {"poison":"中毒", "confusion":"混乱", "seal":"封魔", "sleep":"睡眠"}
const READINGS := {"hp":"生命","luck":"吉运","attack":"攻击","speed":"身法"}
const GOOD := Color("93e4b9")
const BAD := Color("f8ab84")
var app
var slot: int
var party: Array
var portrait := TextureRect.new()
var actor_name: Label
var page: Label
var values := {}
var effects := {}
var _present := {}
var captions := {}
var _empty: Array[Label] = []
var _hp_max_label: Label
var _mp_label: Label
var _def_label: Label


func open(host, view_slot := -1) -> void:
	app = host
	name = "BattleStatus"
	size = Ink.PAGE.size
	app.overlay.add_child(self)
	Ink.clear(self)
	party = app.session.runtime().combat.party
	slot = view_slot if view_slot>=0 else app.session.combat_actions().actor
	Ink.shade(self,[Color("11162af7"),Color("101629f5"),Color("101629e8"),Color("101629e9"),
		Color("101528db"),Color("15172895"),Color("15172865")],false,Rect2(0,0,1040,720))
	Ink.label(self,"战中状态",Rect2(52,41,275,65),33,Ink.LIGHT,Ink.SERIF)
	page = Ink.label(self,"",Rect2(365,48,191,49),17,Ink.JADE,Ink.BODY,HORIZONTAL_ALIGNMENT_RIGHT)
	portrait.position = Vector2(633,81)
	portrait.size = Vector2(490,490)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(portrait)
	app._wash(self,Rect2(620,362,520,226),[Color("10162900"),Color("10162912"),Color("10162940"),Color("10162900")],true)
	actor_name = Ink.label(self,"",Rect2(50,130,270,72),42,Ink.LIGHT,Ink.BRUSH)
	actor_name.name = "Actor"
	_mp_label = Ink.number(self,"",Rect2(304,134,252,51),19,Ink.SPIRIT)
	_mp_label.name = "MpSummary"
	# Preserve the four readings and keep a fixed baseline for each changing digit.
	for i in READINGS.size():
		var key: String = READINGS.keys()[i]
		var x := 57+275*(i%2)
		var y := 220 if i<2 else 265
		Ink.label(self,READINGS[key],Rect2(x,y,65,42),18,Ink.JADE)
		var reading := Ink.number(self,"",Rect2(x+66,y,80 if i%2==0 else 157,42),22,Ink.LIGHT)
		values[key] = reading
	_hp_max_label = Ink.label(self,"",Rect2(209,220,104,42),16,Ink.JADE)
	_hp_max_label.name = "HpMax"
	_def_label = Ink.number(self,"",Rect2(324,177,232,37),16,Ink.JADE)
	_def_label.name = "DefenseSummary"
	Ink.label(self,"临时变化",Rect2(56,334,178,42),22,Ink.LIGHT,Ink.SERIF)
	Ink.label(self,"异常状态",Rect2(332,334,172,42),22,Ink.LIGHT,Ink.SERIF)
	for i in 2:
		_empty.append(Ink.label(self,"无临时变化" if i==0 else "无异常",Rect2(57+276*i,388,222,38),17,Ink.JADE))
	for i in STATS.size():
		var key: String = STATS.keys()[i]
		var y := 388+i*45
		captions[key] = Ink.label(self,STATS[key],Rect2(57,y,62,38),17,Ink.JADE)
		Ink.number(self,"",Rect2(119,y,65,38),18,Ink.LIGHT).name = key+"Delta"
		effects[key] = Ink.number(self,"",Rect2(189,y,106,38),17,Ink.JADE)
		effects[key].name = key
	for i in AILMENTS.size():
		var key: String = AILMENTS.keys()[i]
		var y := 388+i*45
		captions[key] = Ink.label(self,AILMENTS[key],Rect2(333,y,88,38),17,Ink.JADE)
		effects[key] = Ink.number(self,"",Rect2(421,y,135,38),17,Ink.JADE)
		effects[key].name = key
	if party.size()>1:
		for i in 2:
			var step: Button = app._button(self,"上一人" if i==0 else "下一人",Rect2(34+i*128,581,126,51),_move.bind(2*i-1))
			Ink.unboxed(step,19,false,23)
			step.focus_mode = Control.FOCUS_NONE
	var gear: Button = app._button(self,"装备",Rect2(298,581,134,51),_gear)
	Ink.unboxed(gear,20,false,33)
	gear.focus_mode = Control.FOCUS_NONE
	var back: Button = app._button(self,"返回",Rect2(459,581,126,51),_back)
	Ink.unboxed(back,19,false,34)
	back.name = "Back"
	back.grab_focus()
	var several := party.size()>1
	app._hint(self,Rect2(56,640,585,37),("方向键切人    " if several else "")+"G 装备    回车或 Esc 返回",
		("肩键切人    " if several else "")+"Y 装备    B 返回","点装备查看或更换穿戴")
	_move(0)
	app.stage.queue_redraw()


func _move(delta: int) -> void:
	slot = posmod(slot+delta,party.size())
	var actor: Dictionary = party[slot]
	actor_name.text = actor.name
	portrait.texture = app.stage.cast.portraits.portrait(actor.id)
	page.text = ("当前行动    " if app.session.combat_actions().actor==slot else "")+("%d / %d" % [slot+1,party.size()] if party.size()>1 else "")
	for key in READINGS:
		values[key].text = str(int(actor[key]))
	_hp_max_label.position.x = values.hp.position.x+values.hp.size.x+6
	_hp_max_label.text = "/ %d" % int(actor.max_hp)
	_mp_label.text = "真气 %d / %d" % [int(actor.mp), int(actor.max_mp)]
	_def_label.text = "防御 %d" % int(actor.defense)
	for key in STATS:
		var modifier: Dictionary = actor.modifiers.get(key,{})
		var amount := int(modifier.get("value",0))
		var change := get_node(key+"Delta") as Label
		change.text = "%+d" % amount if amount != 0 else "—"
		change.add_theme_color_override("font_color",GOOD if amount > 0 else (BAD if amount < 0 else Ink.JADE))
		var rounds := int(modifier.get("rounds",0))
		_effect(key,rounds,GOOD if amount > 0 else BAD)
	for key in AILMENTS:
		var immune := (int(actor.get("immune_mask_raw",0)) & int(Rules.STATUS_BITS[key])) != 0
		_effect(key,int(actor.status.get(key,0)),BAD,immune)
	for column in 2:
		var visible_count := 0
		for key in (STATS if column==0 else AILMENTS):
			var value: Label = effects[key]
			var group := [value,captions[key]]
			if column==0:
				group.append(get_node(key+"Delta"))
			for line in group:
				line.visible = _present[key]
				line.position.y = 388+visible_count*45
			if value.visible:
				visible_count += 1
		_empty[column].visible = visible_count==0


func _effect(key: String, rounds: int, color: Color, immune := false) -> void:
	var field: Label = effects[key]
	_present[key] = immune or rounds>0
	field.text = "免疫" if immune else "%d 回合" % rounds
	field.add_theme_color_override("font_color",GOOD if immune else (color if rounds > 0 else Color("bfcad9")))


func _gear() -> void:
	app._gear(slot,true)


func _back() -> void:
	# GAM $1dd73 reopens the list on the selected row after viewing status.
	app.token = ""
	app._refresh()


func navigate(event: InputEvent, key: Key) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_back()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		_gear()
	elif key in [KEY_LEFT,KEY_UP,KEY_Q]:
		_move(-1)
	elif key in [KEY_RIGHT,KEY_DOWN,KEY_R]:
		_move(1)
	elif key in [KEY_ENTER,KEY_ESCAPE,KEY_G]:
		if not (event is InputEventKey and event.echo):
			if key == KEY_G:
				_gear()
			else:
				_back()
	else:
		return false
	return true
