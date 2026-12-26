extends ChapterHUD
## The scene is the resting state. Show vitals on change or danger and keep
## full values in the party screen. No timers affect simulation or focus.
const Ink = preload("res://view/fmj_ink.gd")
var drain := Ink.Drain.new()
var roster: Array = []
var portraits: Array[Texture2D] = []
var readings := []
var linger := 0.
var members: Array = []
var fog: GradientTexture2D


func sync_team(party: Array, cast) -> void:
	if roster != party:
		roster = party.duplicate()
		drain.tracks.clear()
		readings.clear()
		portraits.clear()
		for id in party:
			portraits.append(cast.portraits.portrait(id))
	if _view.is_empty() or _view.battle:
		return
	members = [_view] + _view.companions
	var now := []
	for i in members.size():
		var a: Dictionary = members[i]
		now.append([a.hp,a.max_hp,a.mp,a.max_mp])
		drain.sample("%d:0" % i, float(a.hp) / maxf(1., a.max_hp))
		drain.sample("%d:1" % i, float(a.mp) / maxf(1., a.max_mp))
	if readings != now:
		linger = 3.5
		readings = now
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if linger > 0.:
		linger = maxf(0.,linger - delta)
		if linger == 0. or linger < .25:
			queue_redraw()
	if drain.advance(delta):
		queue_redraw()


func _draw() -> void:
	if _view.is_empty() or _view.battle:
		return
	var displayed := []
	for i in members.size():
		if linger > 0. or members[i].hp <= members[i].max_hp * .3:
			displayed.append(i)
	if displayed.is_empty():
		return
	if not fog:
		fog = GradientTexture2D.new()
		fog.fill = GradientTexture2D.FILL_RADIAL
		fog.fill_from = Vector2.ZERO
		fog.fill_to = Vector2(1,0)
		fog.gradient = Gradient.new()
		fog.gradient.colors = PackedColorArray([Color("0d1325ef"),Color("0c1424d2"),Color("11152600")])
		fog.gradient.offsets = PackedFloat32Array([0.,.72,1.])
		fog.width = 256
		fog.height = 192
	draw_texture_rect(fog,Rect2(-26,-21,467,122+125*displayed.size()),false)
	var y := 0.
	for i in displayed:
		var a: Dictionary = members[i]
		var critical: bool = a.hp <= a.max_hp * .3
		if portraits.size() > i and portraits[i]:
			draw_texture_rect(portraits[i],Rect2(-2,y,69,69),false)
		draw_string(Ink.SERIF,Vector2(75,y+19),a.name,HORIZONTAL_ALIGNMENT_LEFT,115,18,Ink.LIGHT)
		if critical:
			draw_string(_font,Vector2(188,y+17),"倒下" if not a.hp else "生命低",HORIZONTAL_ALIGNMENT_RIGHT,67,15,Color("ffb195"))
		for n in 2:
			var current: int = a.hp if n == 0 else a.mp
			var cap: int = a.max_hp if n == 0 else a.max_mp
			var line_y := y + 41. + n*21.
			drain.bar(self,Rect2(113,line_y-8,49,4),"%d:%d" % [i,n],float(current)/maxi(1,cap),Ink.VITAL if n == 0 else Ink.SPIRIT)
			draw_string(_font,Vector2(75,line_y),"生命" if n == 0 else "真气",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Ink.JADE)
			draw_string(_font,Vector2(166,line_y),"%d / %d" % [current,cap],HORIZONTAL_ALIGNMENT_RIGHT,89,15,Ink.LIGHT)
		y += 80.
