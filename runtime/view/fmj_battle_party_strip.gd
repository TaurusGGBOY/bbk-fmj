extends Control
## One placement in command, tactics, spell preview and targeting. All readings
## come from the active combat snapshot, including temporary status effects.
const Ink = preload("res://view/fmj_ink.gd")
const STRIP_SIZE := Vector2(370,162)
const ROW := 54
const STATUS := {"poison":"毒","confusion":"乱","seal":"封","sleep":"眠"}
const ALERT := Color("ffb198")
const AVAILABLE := Color("9ae7d0")
const MUTED := Color("c7cedf")

var _host
var _rows: Array[Dictionary] = []


static func floor_shade(bar: Panel) -> void:
	Ink.clear(bar)
	# Leave the floor visible all the way down to the fighters' feet.
	Ink.shade(bar,[Color("10132800"),Color("10132809"),Color("10132813"),Color("10132840"),
		Color("101328dd"),Color("0d1226ed")],true,Rect2(0,-57,1084,71))


func _init() -> void:
	name = "PartyStrip"
	size = STRIP_SIZE
	position = Vector2(0,1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(host, combat: Dictionary, active_slot: int) -> void:
	_host = host
	var party: Array = combat.party
	var total := mini(party.size(),3)
	var single := total==1
	for i in total:
		var row := Button.new()
		row.name = "Member%d"%i
		row.position = Vector2(0,(3-total)*ROW/2+i*ROW)
		row.size = Vector2(370,ROW)
		row.focus_mode = Control.FOCUS_NONE
		Ink.button(row)
		row.pressed.connect(_select_ally.bind(i))
		add_child(row)
		var mark := Ink.Needle.new()
		mark.size = Vector2(22,ROW)
		mark.tint = Ink.PERSIMMON
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
		var actor := Ink.label(row,"",Rect2(30,-1,102,33),21 if single else 18,Ink.LIGHT,Ink.SERIF)
		var state := Ink.label(row,"",Rect2(30,28,112,24),14,MUTED)
		var readings := []
		for k in 2:
			var top := k*24+3
			Ink.label(row,"生命" if not k else "真气",Rect2(134,top,39,23),14,MUTED)
			Ink.rect(row,Rect2(177,top+11,79,4),Color("c7cedf3c"))
			var value := Ink.rect(row,Rect2(177,top+11,79,4),Ink.SPIRIT if k else Ink.VITAL)
			var text := Ink.number(row,"",Rect2(263,top-1,105,24),15,Ink.LIGHT if not k else Ink.SPIRIT)
			text.name = "MP" if k else "HP"
			readings.append([value,text])
		_rows.append({"panel":row,"mark":mark,"name":actor,"badge":state,"readings":readings})
	update_state(combat,active_slot)


func _select_ally(index: int) -> void:
	var picker = _host.overlay.get_node_or_null("BattleSelection")
	if picker and picker.aiming and picker.side=="party":
		picker.choose(index)


func update_state(combat: Dictionary, active_slot: int, side := "", eligible: Array = [],
		selected_slot := -1, group := false, show_preview := false) -> void:
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var actor: Dictionary = combat.party[i]
		var down := int(actor.hp)<=0
		var active := i==active_slot
		var candidate := show_preview and side=="party" and i in eligible
		var targeted := candidate and (group or i==selected_slot)
		var touchable := candidate and selected_slot>=0
		r.mark.visible = active
		r.name.text = actor.name
		r.name.add_theme_color_override("font_color",AVAILABLE if targeted else Ink.LIGHT if active else MUTED)
		r.panel.mouse_filter = Control.MOUSE_FILTER_STOP if touchable else Control.MOUSE_FILTER_IGNORE
		r.panel.add_theme_stylebox_override("normal",Ink.box(Color("44678584") if targeted else Color.TRANSPARENT))
		var badges := PackedStringArray()
		for key in STATUS:
			if int(actor.get("status",{}).get(key,0))>0:
				badges.append(STATUS[key])
		var status := "倒地" if down else "".join(badges)
		var role := "目标" if targeted else "行动" if active else ""
		r.badge.text = (role+"  "+status).strip_edges()
		r.badge.add_theme_color_override("font_color",ALERT if not status.is_empty() else AVAILABLE if targeted else MUTED)
		for k in 2:
			var now := int(actor.mp if k else actor.hp)
			var cap := int(actor.max_mp if k else actor.max_hp)
			var ratio := clampf(float(now)/maxi(1,cap),0.,1.)
			var fill: ColorRect = r.readings[k][0]
			var value: Label = r.readings[k][1]
			fill.size.x = roundf(79.*ratio)
			fill.color = Ink.SPIRIT if k else Ink.VITAL
			value.text = "%d / %d" % [now,cap]
			value.add_theme_color_override("font_color",Ink.SPIRIT if k else ALERT if ratio<=.3 else Ink.LIGHT)
			Ink.fitted(value,105,12)
