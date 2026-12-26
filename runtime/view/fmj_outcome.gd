extends Panel
## Read the VM's reward and level-up records. A saved result may predate the
## before/after snapshots, so the summary also works without the change table.
const Ink = preload("res://view/fmj_ink.gd")
const COLUMNS := {"max_hp":"生命","max_mp":"真气","attack":"攻击","defense":"防御","speed":"身法","lingli":"灵力","luck":"吉运"}
const OUTCOMES := {"won":"旗开得胜","lost":"力竭倒下","timeout":"战局已定","fled":"脱离战斗"}
var app
var lines: RichTextLabel
var prompt: Label
var earlier: Button
var later: Button


func open(host, result: Dictionary) -> void:
	app = host
	name = "BattleResult"
	size = Ink.PAGE.size
	app.overlay.add_child(self)
	Ink.clear(self)
	app.stage.queue_redraw()
	var win: bool = result.outcome=="won"
	var changes: Array = []
	var summary := PackedStringArray()
	if win:
		_summary(result,summary,changes)
	else:
		summary.append("约定的回合已尽。" if result.outcome=="timeout" else result.get("text",""))
	var growth := changes.size()>0
	var broad := changes.size()>1
	var y := 27 if growth else 446 if not win else maxi(337,510-50*summary.size())
	if growth:
		Ink.shade(self,[Color("10162afa"),Color("161a31f0"),Color("151c2de8"),Color("15182dde"),
			Color("141729d9") if broad else Color("12172b30")],false,Rect2(0,0,1120 if broad else 842,720))
		if not broad:
			var actor: Dictionary = app.session.runtime().combat.party[int(changes[0].actor)]
			Ink.picture(self,app.stage.cast.portraits.portrait(actor.id),Rect2(613,184,523,523))
			Ink.shade(self,[Color("0d132800"),Color("10152765"),Color("12162bd2")],true,Rect2(0,482,1120,247))
			Ink.shade(self,[Color("101529d8"),Color("101529d0"),Color("10152900")],true,Rect2(0,96,1120,160))
	else:
		Ink.shade(self,[Color("10142700"),Color("10142740"),Color("101427e5"),Color("121729f5")],true,Rect2(0,y-195,1120,283))
	var title := Ink.label(self,OUTCOMES[result.outcome],Rect2(52,y,306,86),50,Ink.LIGHT,Ink.BRUSH)
	Ink.reveal(title)
	if win:
		for i in 2:
			var x := 403+i*326
			Ink.label(self,"银两" if i else "经验",Rect2(x,y+19,75,53),21,Ink.JADE)
			var reward := Ink.number(self,"+%d" % (result.rewards.money if i else result.rewards.experience),
				Rect2(x+70,y+13,177,61),33,Ink.SPIRIT if not i else Ink.LIGHT)
			reward.name = "Money" if i else "Experience"
			Ink.reveal(reward,.04*i)
	var area := Rect2(60,y+88,627 if growth and not broad else 984,166 if growth else 621-(y+88))
	lines = app._rich(self,"\n".join(summary),area,20)
	lines.name = "Rewards"
	lines.add_theme_font_override("normal_font",Ink.BODY)
	lines.add_theme_color_override("default_color",Ink.LIGHT)
	lines.add_theme_constant_override("line_separation",6)
	lines.scroll_active = true
	lines.scroll_following = false
	for px in [19,18,17]:
		if lines.get_content_height() <= lines.size.y:
			break
		lines.add_theme_font_size_override("normal_font_size",px)
	if growth:
		_growth(changes)
	var action: Button = app._button(self,"继续",Rect2(395 if growth and not broad else 909,635,158,58),app._respond)
	action.name = "Continue"
	Ink.unboxed(action,22)
	action.grab_focus()
	prompt = app._hint(self,Rect2(60,638,337 if growth and not broad else 684,52),"回车继续","A 继续","")
	earlier = app._button(self,"上翻",Rect2(area.end.x+1,area.position.y,71,44),turn.bind(-1))
	later = app._button(self,"下翻",Rect2(area.end.x+1,area.position.y+47,71,44),turn.bind(1))
	for b in [earlier,later]:
		b.focus_mode = Control.FOCUS_NONE
		b.hide()
	_sync_reading.call_deferred()


func _summary(result: Dictionary, summary: PackedStringArray, changes: Array) -> void:
	var loot := PackedStringArray()
	for id in result.rewards.goods:
		loot.append("%s × %d" % [app.content.goods[id].name,result.rewards.goods[id]])
	if not loot.is_empty():
		summary.append("获得    "+"    ".join(loot))
	var skipped := 0
	var missed := PackedStringArray()
	for id in result.get("unclaimed_goods",{}):
		skipped += int(result.unclaimed_goods[id])
		missed.append("%s × %d" % [app.content.goods[id].name,result.unclaimed_goods[id]])
	if skipped>0:
		summary.append("背包已满，%d 件未入袋    " % skipped + "    ".join(missed))
	var driver = app.session._combat_driver()
	for e in app.session.runtime().battle_log:
		if e.type!="level_up":
			continue
		if e.has("stats_before") and e.has("stats_after"):
			changes.append(e)
		var actor: Dictionary = app.session.runtime().combat.party[int(e.actor)]
		var before := actor.duplicate(true)
		before.level = e.old_level
		before.magic_learn_count = 0
		var known: Array = driver._known_magics(before)
		var learned := PackedStringArray()
		for id in e.magic_ids:
			if id not in known:
				learned.append(app.content.magics[id].name)
		var text := "%s    %d 级 → %d 级" % [actor.name,e.old_level,e.level]
		if not learned.is_empty():
			text += "     领悟  " + "、".join(learned)
		summary.append(text)


func _sync_reading() -> void:
	if not is_inside_tree():
		return
	var long := lines.get_content_height()>lines.size.y+1.
	earlier.visible = long
	later.visible = long
	if long:
		var tips := ["PgUp / PgDn 翻阅奖励    回车继续","肩键翻阅奖励    A 继续","上下滑动查看奖励"]
		prompt.set_meta("commands",tips)
		prompt.text = tips[app._device_index()]
		turn(0)


func turn(step: int) -> void:
	var bar := lines.get_v_scroll_bar()
	bar.value += step*maxf(28.,bar.page-32.)


func _growth_value(stats: Dictionary, stat: String) -> String:
	var meter := stat.trim_prefix("max_")
	if meter!=stat and stats.has(meter):
		return "%d/%d" % [stats[meter],stats[stat]]
	return str(int(stats[stat]))


func _growth(changes: Array) -> void:
	var table := Control.new()
	table.name = "Growth"
	table.size = Vector2(1030,344)
	table.position = Vector2(57,284)
	add_child(table)
	var spacing := 308 if changes.size()==3 else 364
	var x0 := 100
	for i in changes.size():
		var actor: Dictionary = app.session.runtime().combat.party[int(changes[i].actor)]
		var x := x0+i*spacing
		Ink.label(table,actor.name,Rect2(x,0,spacing,51),24,Ink.LIGHT,Ink.SERIF,HORIZONTAL_ALIGNMENT_CENTER)
	Ink.label(table,"修为",Rect2(3,0,83,51),20,Ink.JADE,Ink.SERIF)
	var row := 0
	for stat in COLUMNS:
		var y := 58+row*40
		Ink.label(table,COLUMNS[stat],Rect2(3,y,83,39),18,Ink.JADE)
		for i in changes.size():
			var e: Dictionary = changes[i]
			var center := x0 + spacing*i + spacing/2
			var before := Ink.number(table,_growth_value(e.stats_before,stat),Rect2(center-142,y,115,39),18,Ink.JADE)
			before.name = "%s_before_%d" % [stat,int(e.actor)]
			var delta := int(e.stats_after[stat])-int(e.stats_before[stat])
			var tone := Color("a2efca") if delta>0 else Color("ffb597") if delta<0 else Ink.LIGHT
			var change := "↑" if delta>0 else "↓" if delta<0 else "→"
			Ink.label(table,change,Rect2(center-17,y,34,39),18,tone,Ink.BODY,HORIZONTAL_ALIGNMENT_CENTER)
			var now := Ink.number(table,_growth_value(e.stats_after,stat),Rect2(center+27,y,115,39),19,tone)
			now.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			now.name = "%s_after_%d" % [stat,int(e.actor)]
			for value in [before,now]:
				Ink.fitted(value,114,14)
		row += 1
	Ink.reveal(table,.065)
