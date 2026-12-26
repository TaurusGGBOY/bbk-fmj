extends "res://src/chapter1/chapter_app.gd"
## Same ChapterApp input, saves, journal, inventory and battle command pipeline.
const WebSaves = preload("res://view/fmj_web_saves.gd")
const Ink = preload("res://view/fmj_ink.gd")
var pages := preload("res://view/fmj_pages.gd").new(self)
var party_hud := preload("res://view/fmj_hud.gd").new()
var weather_index := 0
var preview_map := ""
const Stage = preload("res://view/fmj_stage.gd")
const BRUSH = preload("res://fonts/WenKai.ttf")
const SERIF = preload("res://assets/fonts/NotoSerifCJKsc-Regular.otf")
const GOLD := Ink.GOLD
const IVORY := Ink.LIGHT
const DESIGN := Vector2(1120, 720)
var stage := Stage.new()
var _closing := false
var touch := preload("res://view/fmj_touch_controls.gd").new()
var using_pad := false
var controls := preload("res://view/fmj_controls.gd").new()


var _ui_epoch := 0
var _field_keys := Control.new()
var _context_key: Button
var _quit_panel: Panel
var _title_painted := false
var _place: Panel
var _last_place := ""
var _place_age := 0.
var _command_index := 0
var _battle_options := false
var _gear_status_slot := -1
var _surround_log: Array = []
var _surround_round := -1
var _stick := Vector2i.ZERO
const Selection = preload("res://view/fmj_battle_selection.gd")
const BattleStatus = preload("res://view/fmj_battle_status.gd")
const Outcome = preload("res://view/fmj_outcome.gd")
const PartyStrip = preload("res://view/fmj_battle_party_strip.gd")
# 1.3 GAM order. Keep the existing button IDs for shortcuts and UI tests.
const BATTLE_OPTIONS := [7, 2, 4, 5, 8]


const AdventureItems = preload("res://view/fmj_items.gd")


func _ready() -> void:
	if OS.has_feature("web"):
		saves = WebSaves.new(self)
	world = stage
	field_hud.free()
	field_hud = party_hud
	super()
	Ink.styles(theme)
	var ribbon := Ink.box(Color("121627ed"))
	ribbon.border_width_left = 3
	ribbon.border_color = Ink.SPIRIT
	ribbon.content_margin_left = 16
	ribbon.content_margin_right = 16
	ribbon.content_margin_top = 5
	ribbon.content_margin_bottom = 5
	notice.add_theme_stylebox_override("normal", ribbon)
	notice.add_theme_color_override("font_color",IVORY)
	notice.add_theme_font_size_override("font_size",17)
	item_menu = AdventureItems.new(self)
	stage.battle_overlay = overlay
	if OS.has_feature("web"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale = .85
	else:
		get_viewport().msaa_3d = Viewport.MSAA_4X
	touch.app = self
	add_child(touch)
	touch.visible = touch.enabled or OS.has_feature("web")
	resized.connect(_layout)
	_layout()
	add_child(controls)
	_setup_field_keys()
	get_tree().auto_accept_quit = false
	add_child(load("res://view/fmj_debug_modifier.gd").new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_ask_quit()


func _ask_quit() -> void:
	if _closing or _quit_panel:
		return
	_ui_epoch += 1
	pending_move = Vector2i.ZERO
	touch.cancel()
	var focus := get_viewport().gui_get_focus_owner()
	var hidden: Array[CanvasItem] = []
	for node in overlay.get_children(true) + [hud, notice, _place, touch]:
		if is_instance_valid(node) and node is CanvasItem and node.visible:
			hidden.append(node)
			node.hide()
	var p := _panel(Ink.PAGE)
	p.name = "QuitConfirm"
	_quit_panel = p
	var cancel := func():
		_ui_epoch += 1
		_quit_panel = null
		overlay.remove_child(p)
		p.queue_free()
		for node in hidden:
			if is_instance_valid(node):
				node.show()
		if is_instance_valid(focus):
			focus.grab_focus()
	Ink.clear(p)
	Ink.shade(p,[Color("16182d35"),Color("16182dd5"),Color("12162bf8"),Color("171624fb")],true,Rect2(0,78,1120,642))
	var can_save: bool = (
		started and session and session.ready() and session.runtime().save_enabled
		and not stage.presentation_busy()
	)
	var message := "未保存的进度将会丢失。" if started else "将关闭《伏魔记》，下次可从存档继续。"
	if started and not can_save:
		message += "当前无法存档。"
	Ink.label(p, "退出游戏？",Rect2(147,300,810,76),42,IVORY,SERIF)
	Ink.label(p, message,Rect2(150,394,822,54),21,IVORY)
	var back := _button(p, "取消", Rect2(114,488,178,64),cancel)
	back.name = "Cancel"
	Ink.unboxed(back,22)
	back.grab_focus()
	if can_save:
		var save := _button(p, "前往存档", Rect2(327,488,202,64), func():
			cancel.call()
			_save_menu(true)
		)
		save.name = "SaveFirst"
		Ink.unboxed(save,22)
	var leave := _button(p, "不保存退出" if started else "确认退出", Rect2(756,488,213,64), shutdown)
	leave.name = "Exit"
	Ink.unboxed(leave,22,false,38,true)
	_hint(p,Rect2(150,603,765,38),"左右选择     回车确认     Esc 取消","左右选择     A 确认     B 取消")


func shutdown() -> void:
	if _closing:
		return
	_closing = true
	set_process(false)
	set_process_unhandled_key_input(false)
	get_viewport().gui_disable_input = true
	await sound.drain()
	get_tree().quit()


func _layout() -> void:
	var factor := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var origin := ((size - DESIGN * factor) * .5).round()
	# Viewport stretching alone misses the second scale on the design canvas.
	# Use a few raster sizes so dragging a window does not churn the font cache.
	if not OS.has_feature("web"):
		var physical := get_viewport().get_final_transform().get_scale().y * factor
		get_viewport().oversampling_override = clampf(ceilf(physical * 1.25), 2., 4.)
	for layer in [hud, overlay]:
		layer.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		layer.position = origin
		layer.size = DESIGN
		layer.scale = Vector2.ONE * factor
	stage.position = origin
	stage.scale = Vector2.ONE * factor
	if touch.is_inside_tree():
		touch.layout(size,factor)
	if is_instance_valid(_place):
		_place.scale = stage.scale
	notice.scale = Vector2.ONE * factor
	_position_notice()
	field_hud.position = Vector2(22, 20) - origin / factor
	notice.add_theme_color_override("font_outline_color", Color("071923"))
	notice.add_theme_constant_override("outline_size", 1)


func _process(delta: float) -> void:
	controls.clock += delta
	if _quit_panel:
		return
	if started and stage.presentation_busy():
		stage.advance(delta, elapsed, true)
		return
	super(delta)
	if not session:
		return
	if started and not menu_open and token.begins_with("1:1:1:3:"):
		var prose := overlay.get_node_or_null("PrologueText") as Prologue
		if prose and prose.advance(delta, elapsed, sound.voice_player):
			_respond()
	elif started and not menu_open and token.begins_with("1:2:18:1516:"):
		_advance_credits()
	elif started and not menu_open and token.begins_with("1:2:18:1882:"):
		_advance_end_mark()
	stage.advance(delta, elapsed, true)
	var line := overlay.get_node_or_null("Dialogue/Text") as RichTextLabel
	if line and line.visible_ratio < 1.:
		line.visible_characters = mini(line.text.length(), int(elapsed * 42.) + 1)
	if started and not session.state.is_empty() and not session.ready() and toast_time <= 0:
		notice.hide()
	if is_instance_valid(_place):
		_place_age += delta
		_place.modulate.a = (
			smoothstep(0., .24, _place_age) * (1. - smoothstep(1.4, 2.2, _place_age))
		)
		_place.position.y = (25. - 9. * (1. - smoothstep(0., .32, _place_age))) * stage.scale.y
		if _place_age >= 2.2:
			_place.queue_free()
	if (
		not started
		and (
			not OS.has_feature("web")
			or floori(stage.clock * 24.) != floori((stage.clock - delta) * 24.)
		)
	):
		queue_redraw()


func _draw() -> void:
	_title_painted = not started


func _wash(parent: Control, box: Rect2, colors: Array, vertical := false) -> TextureRect:
	var shade := TextureRect.new()
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray(colors)
	var stops := PackedFloat32Array()
	for i in colors.size():
		stops.append(float(i) / (colors.size() - 1))
	ramp.gradient.offsets = stops
	ramp.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.position = box.position
	shade.size = box.size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	return shade


func _ink(
	parent: Control, value: String, at: Vector2, pixels: int, shade := IVORY, face: Font = BRUSH
) -> Label:
	var line := _label(parent, value, at, pixels, shade)
	line.add_theme_font_override("font", font if pixels <= 18 else face)
	line.add_theme_color_override("font_shadow_color", Color("070b1960"))
	line.add_theme_constant_override("shadow_offset_y", 1)
	line.add_theme_constant_override("shadow_outline_size", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _scroll(text: String) -> void:
	if is_instance_valid(_place):
		_place.free()
	text = text.strip_edges().replace("　","")
	_place_age = 0.
	_place = Panel.new()
	_place.name = "MapScroll"
	add_child(_place)
	_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place.scale = stage.scale
	_place.size = Vector2(360,70)
	_place.pivot_offset = Vector2(180,0)
	_place.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_place.position = Vector2(size.x*.5-180,16.*stage.scale.y)
	Ink.clear(_place)
	_wash(_place,Rect2(0,0,360,68),[Color("13152200"),Color("131522c2"),Color("131522eb"),Color("131522c2"),Color("13152200")])
	var line := Ink.label(_place,text,Rect2(30,0,300,66),32,IVORY,BRUSH,HORIZONTAL_ALIGNMENT_CENTER)
	Ink.fitted(line,280)
	_wash(_place,Rect2(88,61,184,1),[Color("f7f3e000"),Color("f7f3e092"),Color("f7f3e000")])


func _title(focus_item: StringName = &"NewGame") -> void:
	pages.reset()
	sound.stop_voice()
	_last_place = ""
	if not stage.cast:
		stage.configure(content)
	_clear_overlay()
	menu_open = false
	hud.hide()
	notice.hide()
	Ink.shade(overlay,[Color("0c1224eb"),Color("101629d5"),Color("161b339a"),Color("1420391a"),Color("10162700")],false,Rect2(-80,0,856,720))
	Ink.shade(overlay,[Color("13142200"),Color("13142320"),Color("0a102084")],true,Rect2(0,355,1120,365))
	var title := Ink.picture(overlay,preload("res://assets/fmj_title.png"),Rect2(-2,108,468,188))
	title.name = "Inscription"
	var material := ShaderMaterial.new()
	material.shader = preload("res://view/fmj_inscription.gdshader")
	title.material = material
	var actions := [_new_game, _save_menu.bind(false), _title_settings, _ask_quit]
	for i in actions.size():
		var b := _button(overlay,["初入江湖","继续前缘","设置","退出游戏"][i],Rect2(30,341+i*61,263,56),actions[i])
		b.name = ["NewGame","Continue","Settings","QuitGame"][i]
		Ink.unboxed(b,26,false,50)
		if b.name == focus_item:
			b.grab_focus()
	_hint(overlay,Rect2(80,642,592,36),"方向键 选择      回车 确认","方向键 选择      A 确认","轻触选择")


func _hint(p: Control, area: Rect2, keys: String, pad: String, finger := "", light := false) -> Label:
	var l := Ink.label(p,"",area,15,Ink.FAINT if light else Ink.JADE)
	l.set_meta("commands",[keys,pad,finger])
	l.add_to_group("fmj_prompts")
	l.text = [keys,pad,finger][_device_index()]
	return l


func _device_index() -> int:
	return 2 if touch.enabled else 1 if using_pad else 0


func _sync_hints() -> void:
	if not is_inside_tree():
		return
	for line in get_tree().get_nodes_in_group("fmj_prompts"):
		if is_ancestor_of(line):
			line.text = line.get_meta("commands")[_device_index()]
	if started:
		_refresh_notice()
	_update_keys()


func _title_settings() -> void:
	_sound_settings(_title.bind(&"Settings"))


func _settings() -> void:
	_sound_settings(pages.back if started else _title.bind(&"Settings"))


func _sound_settings(back: Callable) -> void:
	menu_open = true
	pending_move = Vector2i.ZERO
	_clear_overlay()
	var p := _panel(Ink.PAGE)
	p.name = "SoundSettings"
	Ink.clear(p)
	Ink.shade(p,[Color("0d1225fa"),Color("151b2efa"),Color("151b2ef2"),Color("151b2ee6"),Color("151b2edc"),Color("151b2e20"),Color("151b2e00")])
	Ink.label(p,"设置",Rect2(68,59,270,82),45,IVORY,SERIF)
	Ink.label(p,"声音",Rect2(73,171,196,48),22,Ink.JADE)
	var values := [sound.master,sound.music_level,sound.effects_level,sound.voice_level]
	var names := ["总音量","背景音乐","环境与音效","人物对白"]
	var switches: Array[Button] = []
	var controls: Array[Control] = []
	for i in 2:
		var toggle := _button(p,"音乐开" if i == 0 else "音乐关",Rect2(288+i*163,170,146,48),func():
			sound.music_enabled = i == 0
			sound.set_levels(sound.master,sound.music_level,sound.effects_level)
			for j in switches.size():
				switches[j].set_pressed_no_signal(j == i)
		)
		toggle.name = "MusicOn" if i == 0 else "MusicOff"
		toggle.toggle_mode = true
		toggle.button_pressed = sound.music_enabled == (i == 0)
		switches.append(toggle)
		controls.append(toggle)
	for i in values.size():
		var y := 261+i*73
		Ink.label(p,names[i],Rect2(73,y,175,45),20,IVORY)
		var percent := Ink.number(p,"%d%%" % roundi(values[i]*100),Rect2(646,y,80,45),20,IVORY)
		var slider := HSlider.new()
		slider.name = ["Master","Music","Effects","Voice"][i]
		slider.position = Vector2(278,y)
		slider.size = Vector2(342,45)
		slider.max_value = 1.
		slider.step = .01
		slider.value = values[i]
		for key in ["grabber_area","grabber_area_highlight"]:
			slider.add_theme_stylebox_override(key,Ink.box(Ink.SPIRIT))
		slider.add_theme_stylebox_override("slider",Ink.box(Color("bccade66")))
		slider.value_changed.connect(func(value: float):
			values[i] = value
			percent.text = "%d%%" % roundi(value*100)
			sound.voice_level = values[3]
			sound.set_levels(values[0],values[1],values[2])
		)
		p.add_child(slider)
		var mark := Ink.Needle.new()
		mark.position = Vector2(30,y)
		mark.size = Vector2(28,45)
		mark.tint = Ink.GOLD
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.hide()
		p.add_child(mark)
		slider.focus_entered.connect(mark.show)
		slider.focus_exited.connect(mark.hide)
		controls.append(slider)
	var close := _button(p,"返回",Rect2(56,583,158,57),back)
	close.name = "Back"
	Ink.unboxed(close,21)
	controls.append(close)
	p.set_meta("rows",controls)
	_hint(p,Rect2(278,590,473,40),"上下选择    左右调整    Esc 返回","上下选择    左右调整    B 返回","拖动调整")
	controls[0 if sound.music_enabled else 1].grab_focus()


func _new_game() -> void:
	pages.reset()
	_battle_options = false
	_command_index = 0
	sound.stop_voice()
	token = ""
	pending_move = Vector2i.ZERO
	queue_redraw()
	super()


func _pick_bgm_track(map_id: String, tile_set: int, in_battle: bool) -> String:
	if in_battle:
		var combat: Dictionary = session.runtime().get("combat", {})
		for e in combat.get("enemies", []):
			var eid := str(e.get("id", ""))
			if eid in ["3:3:11", "3:3:63", "3:3:5", "3:3:18", "3:3:37", "3:3:38", "3:3:39", "3:3:40", "3:3:41", "3:3:42", "3:3:43", "3:3:44", "3:3:45", "3:3:46", "3:3:47"]:
				return "boss_showdown"
		return "guardians_of_the_lamps"
	if map_id in ["2:1:7", "2:1:32", "2:1:43"]:
		return "rain_graveyard"
	if tile_set == 8:
		return "breath_below_the_mountain"
	if map_id in ["2:1:1", "2:1:36", "2:2:7"]:
		return "sanqing_temple"
	if map_id in ["2:1:23", "2:1:24", "2:1:31", "2:1:37", "2:1:39", "2:1:42"] or tile_set in [3, 5, 6, 7]:
		return "jianghu_town"
	if tile_set in [2, 9]:
		return "wild_bamboo"
	return "wind_over_sanqing"


func _refresh() -> void:
	# Sync live terrain material for 5-material acoustic footsteps.
	if started and stage and stage.field and not session.state.is_empty():
		var w: Dictionary = session.state.world
		sound.step_surface = stage.field.surface_material_at(Vector2i(int(w.x), int(w.y)))
	# The VM can already be waiting for a mid-fight SAY while the final
	# enemy is still moving. Delay input and overlay until the log settles.
	if started and stage.presentation_busy() and session.runtime().error.is_empty():
		hud.hide()
		notice.hide()
		if is_instance_valid(_place):
			_place.hide()
		var map_b: Dictionary = content.maps.get(session.state.world.map_id, {})
		sound.ambience(false, true, _pick_bgm_track(str(session.state.world.map_id), int(map_b.get("tile_set", 0)), true))
		token = ""
		_clear_overlay()
		if _surrounding():
			var stop := _button(overlay,["围攻中    Esc 停止","围攻中    B 停止","围攻中    轻触停止"][_device_index()],Rect2(431,638,258,57),_stop_surround)
			stop.add_theme_stylebox_override("normal",Ink.box(Color("12162ae3")))
			stop.add_theme_stylebox_override("hover",Ink.box(Color("344463f2")))
			stop.name = "StopSurround"
			stop.focus_mode = Control.FOCUS_NONE
		return
	super()
	if started and not session.state.is_empty():
		var mid := str(session.state.world.map_id)
		var mrec: Dictionary = content.maps.get(mid, {})
		var fighting: bool = not session.runtime().get("combat", {}).is_empty()
		sound.ambience(int(mrec.get("tile_set", 0)) == 8, fighting, _pick_bgm_track(mid, int(mrec.get("tile_set", 0)), fighting))
	if not started or not session or session.state.is_empty():
		return
	if _title_painted:
		queue_redraw()
	if preview_map != session.state.world.map_id:
		preview_map = ""
		weather_index = 0
	hud.visible = session.ready() and not menu_open
	notice.visible = toast_time > 0 and not _ending_fullscreen() and not _quit_panel
	if not session.state.party.is_empty():
		party_hud.sync_team(session.state.party, stage.cast)
		if session.ready() and not menu_open and _last_place != session.state.world.map_id:
			_last_place = session.state.world.map_id
			_scroll(content.display_scene_name(session.state))


func _present_request(r: Dictionary) -> void:
	match str(r.kind):
		"battle_result":
			_settlement(r)
		"prologue":
			_prologue(r)
		"movie" when r.get("resource") == "5:1:4" and str(r.token).begins_with("1:2:18:1882:"):
			_prologue_background(true)
			var mark := _ink(overlay, "完", Vector2(392, 202), 200, IVORY, BRUSH)
			mark.name = "EndMark"
			mark.size = Vector2(336, 336)
			mark.pivot_offset = mark.size * .5
			mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_advance_end_mark()
		"dialogue":
			_dialogue(r)
		"choice":
			var finale := str(r.get("token", "")).begins_with("1:2:18:866:")
			var row_h := 98 if finale else 62
			var start: float = (720 - r.choices.size() * row_h) *.5 if finale else 619. - (r.choices.size()-1) * row_h
			var p := _panel(Ink.PAGE)
			p.name = "Decision"
			Ink.clear(p)
			Ink.shade(p,[Color("13152800"),Color("18173130"),Color("121529cf"),Color("111323ef")] if not finale else [Color("17192875"),Color("181a2cb0"),Color("111628eb"),Color("13172ab0"),Color("17192875")],false)
			for i in r.choices.size():
				var area := Rect2(461,start+i*row_h,275,86) if finale else Rect2(662,start+i*row_h,430,55)
				var b := _button(p,str(r.choices[i]).strip_edges(),area,_respond.bind({"choice":i}))
				Ink.unboxed(b,46 if finale else 23,false,54)
				b.name = "Choice%d" % i
				if i == 0:
					b.grab_focus()
			_hint(p,Rect2(465 if finale else 715,665,398,38),"上下选择     回车确认","上下选择     A 确认","轻触选择")
		"reward":
			var p := _panel(Ink.PAGE)
			p.name = "Reward"
			Ink.clear(p)
			Ink.shade(p,[Color("10152b00"),Color("10152b55"),Color("14182ad5"),Color("121727fa")],true,Rect2(0,265,1120,455))
			var item := str(r.get("goods",""))
			var reward := Ink.label(p,str(r.text),Rect2(110,495,791,83),30,IVORY,SERIF,HORIZONTAL_ALIGNMENT_LEFT,true)
			reward.name = "Received"
			if not item.is_empty():
				Ink.label(p,"行囊中共 %d 件" % int(session.state.inventory.get(item,0)),Rect2(111,584,530,55),18,Ink.JADE)
			var next := _button(p,"继续",Rect2(891,576,145,60),_respond)
			Ink.unboxed(next,21)
			next.grab_focus()
		"gameover":
			_finished()
		"scene_name":
			_last_place = session.state.world.map_id
			_scroll(r.text)
		_:
			super(r)


func _error(text: String) -> void:
	if overlay.has_node("Fault") and overlay.get_node("Fault").get_meta("error") == text:
		return
	menu_open = true
	pending_move = Vector2i.ZERO
	hud.hide()
	notice.hide()
	_clear_overlay()
	var p := _panel(Ink.PAGE)
	p.name = "Fault"
	p.set_meta("error",text)
	Ink.clear(p)
	Ink.shade(p,[Color("15152492"),Color("181731f7"),Color("22192afa")],true,Rect2(0,-110,1120,550))
	Ink.label(p,"暂时无法继续",Rect2(94,130,800,76),36,IVORY,SERIF)
	var lines := _rich(p,text,Rect2(96,242,917,218),19)
	lines.add_theme_color_override("default_color",IVORY)
	lines.scroll_active = true
	var close := _button(p,"退出游戏",Rect2(74,528,218,60),_ask_quit)
	Ink.unboxed(close,21,false,27)
	if session and started:
		var load_slot := _button(p,"读取存档",Rect2(353,528,218,60),_save_menu.bind(false))
		Ink.unboxed(load_slot,21)
		load_slot.grab_focus()
	else:
		close.grab_focus()
	push_error(text)


func _finished() -> void:
	var done := session.story_complete()
	var p := _panel(Ink.PAGE)
	p.name = "GameOver"
	Ink.clear(p)
	Ink.shade(p,[Color("12172b42"),Color("211b2cda"),Color("201b2cfb")] if not done else [Color("181634f0"),Color("212742cc"),Color("181930f8")],true)
	var line := Ink.label(p,"全剧终" if done else "胜败乃兵家常事",Rect2(70,268,980,132),69 if done else 52,IVORY,BRUSH,HORIZONTAL_ALIGNMENT_CENTER)
	Ink.reveal(line)
	var load_slot := _button(p,"读取存档",Rect2(253,504,202,60),_save_menu.bind(false))
	load_slot.name = "Load"
	var again := _button(p,"重新开始",Rect2(482,504,202,60),func():
		_confirm("RestartConfirm","重新开始？","将从序章开始，已有存档会保留。","重新开始",_new_game,_finished)
	)
	var exit := _button(p,"退出游戏",Rect2(710,504,202,60),_ask_quit)
	for b in [load_slot,again,exit]:
		Ink.unboxed(b,22)
	load_slot.grab_focus()


func _confirm(id: String, question: String, details: String, action: String, commit: Callable, back: Callable) -> Panel:
	_clear_overlay()
	var p := _panel(Ink.PAGE)
	p.name = id
	Ink.clear(p)
	Ink.shade(p,[Color("10142471"),Color("131829dc"),Color("16192af4"),Color("101629fe")],true,Rect2(0,59,1120,590))
	var title := Ink.label(p,question,Rect2(151,244,830,91),37,IVORY,SERIF)
	Ink.fitted(title,830,20)
	var message := Ink.label(p,details,Rect2(153,344,821,118),21,IVORY,Ink.BODY,HORIZONTAL_ALIGNMENT_LEFT,true)
	message.name = "Details"
	var cancel := _button(p,"取消",Rect2(115,506,234,63),back)
	cancel.name = "Cancel"
	Ink.unboxed(cancel,23)
	var ok := _button(p,action,Rect2(659,506,315,63),commit)
	ok.name = "Confirm"
	Ink.unboxed(ok,23,false,38,true)
	cancel.grab_focus()
	_hint(p,Rect2(152,617,732,38),"左右选择     回车确认     Esc 取消","左右选择     A 确认     B 取消")
	return p


func _prologue_background(credits: bool, full_page := false) -> void:
	if credits:
		# The final SHOWGUT roll and the dated footer have independent clocks.
		Ink.shade(overlay,[Color("141728fa"),Color("231c33eb"),Color("242039e8"),Color("131829f1")],true)
		var title := Ink.picture(overlay,preload("res://assets/fmj_title.png"),Rect2(446,19,228,88))
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://view/fmj_inscription.gdshader")
		title.material = paint
		Ink.label(overlay,"2004年7月10日",Rect2(260,605,600,94),29,IVORY,SERIF,HORIZONTAL_ALIGNMENT_CENTER)
		return
	Ink.shade(overlay,[Color("141627a9"),Color("111728eb"),Color("13182af0"),Color("171b2ee5"),Color("161629ed"),Color("1e1c2ebb")])
	Ink.label(overlay,"序\n章",Rect2(44,81,86,162),48,IVORY,BRUSH,HORIZONTAL_ALIGNMENT_CENTER)
	if full_page:
		_wash(overlay,Rect2(134,84,1,508),[Color("bdad9b89"),Color("bdad9b00")],true)


const Prologue = preload("res://view/fmj_prologue.gd")


func _prologue(r: Dictionary) -> void:
	sound.play_voice_token(str(r.get("token", "")), "SHOWGUT")
	var credits := str(r.token).begins_with("1:2:18:1516:")
	var full_page := str(r.token).begins_with("1:1:1:3:")
	_prologue_background(credits, full_page)
	if credits:
		_credits()
		return
	if full_page:
		var opening := Prologue.new()
		opening.name = "PrologueText"
		opening.position = Vector2(172, 80)
		opening.size = Vector2(886, 528)
		opening.add_theme_font_override("normal_font", SERIF)
		opening.add_theme_font_size_override("normal_font_size", 23)
		opening.add_theme_color_override("default_color", Color("fff6e2"))
		opening.add_theme_constant_override("line_separation", 3)
		overlay.add_child(opening)
		opening.configure(str(r.text))
		var skip := _button(overlay,"跳过",Rect2(896,625,152,56),_respond)
		Ink.unboxed(skip,19)
		skip.grab_focus()
		return
	var text := str(r.text)
	var re := RegEx.create_from_string(" {5,}")
	text = re.sub(text, "\n", true).replace(" ", "")
	text = text.replace("引：\n", "引　").replace("洪荒自古", "洪荒\n自古")
	text = text.replace("未灭，\n", "未灭，").replace("正所谓：\n", "正所谓：")
	text = text.replace("魔非魔\n", "魔非魔　").replace("心也！", "心也！\n")
	text = text.replace("。究其因", "。\n究其因")
	var prose := _rich(overlay, text, Rect2(134, 137, 865, 455), 20)
	prose.name = "PrologueText"
	prose.add_theme_font_override("normal_font", SERIF)
	prose.add_theme_constant_override("line_separation", 4)
	prose.scroll_active = true
	_button(overlay, "二十年后  ›", Rect2(755, 611, 213, 50), _respond)


# The 160-pixel SHOWGUT display has four visible lines of 20 half-width cells.
# The request trims leading and trailing spaces, so read the padded source.
const CREDIT_LINE := 112.
const CREDIT_CUES := [
	Vector2(0., 0.), Vector2(2.54, 1.94), Vector2(3., 2.63), Vector2(3.46, 4.13),
	Vector2(6.58, 15.13), Vector2(6.96, 16.19), Vector2(8.38, 17.7), Vector2(8.75, 19.)
]


func _credits() -> void:
	var clip := Control.new()
	clip.name = "Credits"
	clip.position = Vector2(140, 137)
	clip.size = Vector2(840, CREDIT_LINE * 4)
	clip.clip_contents = true
	overlay.add_child(clip)
	var roll := Control.new()
	roll.name = "Roll"
	roll.position.y = clip.size.y
	clip.add_child(roll)
	var line := ""
	var cells := 0
	var row := 0
	for glyph in str(content.instruction("1:2:18", 1516).args[2]):
		line += glyph
		cells += 1 if glyph.unicode_at(0) < 128 else 2
		if cells < 20:
			continue
		var text := line.strip_edges()
		if not text.is_empty():
			var at := Vector2(40 + 38 * line.find(text), CREDIT_LINE * row)
			var shade := Ink.SPIRIT if row == 0 or text.ends_with("：") else IVORY
			var label := _ink(roll, text.replace("  ", "　"), at, 76, shade, SERIF)
			label.size.y = CREDIT_LINE
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line = ""
		cells = 0
		row += 1
	var skip := _button(overlay,"跳过",Rect2(896,625,152,56),_respond)
	Ink.unboxed(skip,19)
	skip.grab_focus()


func _advance_end_mark() -> void:
	var mark := overlay.get_node_or_null("EndMark") as Label
	if mark:
		# Four glyph heights in the 480p source: 39 / 65 / 79 / 124 px.
		var step := mini(3, int(elapsed / .25))
		mark.scale = Vector2.ONE * [39., 65., 79., 124.][step] / 124.


func _advance_credits() -> void:
	var roll := overlay.get_node_or_null("Credits/Roll") as Control
	if not roll or session.request().get("token") != token:
		return
	# P7 86.167–97.083 s. Interpolate the recorded row positions, including
	# the pause after the date scrolls out, before MOVIE 5:1:4 starts.
	if elapsed >= 10.92:
		# The 15.23 s spoken credits continue through the last movie. Only a
		# manual skip uses _respond(), which stops the current voice.
		var result: Dictionary = session.respond({"token":token})
		if not result.ok:
			_error(str(result.error))
		return
	var rows := 19.
	for i in range(1, CREDIT_CUES.size()):
		var end: Vector2 = CREDIT_CUES[i]
		if elapsed <= end.x:
			var start: Vector2 = CREDIT_CUES[i - 1]
			rows = lerpf(start.y, end.y, inverse_lerp(start.x, end.x, elapsed))
			break
	roll.position.y = (4. - rows) * CREDIT_LINE
	for line in roll.get_children():
		var y: float = roll.position.y + line.position.y + CREDIT_LINE * .5
		line.modulate.a = smoothstep(10.,62.,y) * smoothstep(10.,62.,CREDIT_LINE * 4 - y)


func _dialogue(r: Dictionary) -> void:
	var opcode := "SAY" if _is_say(r) else "MESSAGE"
	var cue := str(r.get("token", ""))
	sound.play_voice_token(cue, opcode)
	var who: String = sound.speaker_for(cue, opcode)
	var face_id := int(r.get("portrait", 0))
	if who.is_empty() and face_id in [1, 2, 3]:
		who = content.actors["3:1:%d" % face_id].name
	var text := str(r.text)
	# Typeset the original speaker prefix once, preserving aliases and epithets.
	var caption := who if who != "旁白" else ""
	var split := text.replace("：", ":").find(":")
	if opcode == "SAY" and split in range(1, 12):
		caption = text.left(split)
		text = text.substr(split + 1)
	var portrait := stage.cast.portraits.for_line(who if not who.is_empty() else caption, cue)
	var left := 303. if portrait else 114.
	var width := 1026. - left
	notice.hide()
	hud.hide()
	var body := _dialogue_text(overlay, text, left, width, not caption.is_empty())
	var h := body.position.y + body.size.y + 58.
	var p := _panel(Rect2(0,686 - h,1120,h))
	p.name = "Dialogue"
	Ink.clear(p)
	Ink.shade(p,[Color("11132200"),Color("11132255"),Color("101426cc"),Color("0e1425e1"),Color("0e1425ef")],true,Rect2(0,-175,1120,245))
	body.reparent(p, false)
	if portrait:
		var image := Ink.picture(p,portrait,Rect2(-34, p.size.y-295, 334,334))
		image.name = "Portrait"
		image.modulate.a = 0.
		image.create_tween().tween_property(image,"modulate:a",1.,.13)
	if not caption.is_empty():
		var speaker := Ink.label(p,caption,Rect2(left-2,0,width,54),31,Color("ffdbb5"),SERIF)
		speaker.name = "DialogueSpeaker"
		Ink.fitted(speaker,width)
	body.visible_ratio = 0.
	var next := _button(p,"继续",Rect2(901,h-49,159,54),_next_line)
	next.name = "Next"
	Ink.unboxed(next,18,false,31)
	next.grab_focus()


func _dialogue_text(p: Control, text: String, left: float, width: float, named: bool) -> RichTextLabel:
	# Measure the final shaped Chinese glyphs before typewriter reveal.
	var body := _rich(p, text, Rect2(left,66 if named else 25,width,45),23)
	body.name = "Text"
	body.language = "zh"
	body.add_theme_font_override("normal_font",Ink.BODY)
	body.add_theme_color_override("default_color",IVORY)
	body.add_theme_constant_override("line_separation",5)
	body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	body.scroll_active = false
	body.size.y = clampf(body.get_content_height() + 8., 45., 452.)
	body.scroll_active = body.get_content_height() > body.size.y
	if not body.scroll_active:
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return body


func _is_say(r: Dictionary) -> bool:
	for op in content.scripts[session.runtime().script].instructions:
		if op.absolute_offset == r.source:
			return op.name == "SAY"
	return false


func _save_menu(saving: bool) -> void:
	if saving and not session.runtime().save_enabled:
		_toast("此时不能存档")
		return
	if overlay.has_node("SystemMenu") and pages.trail.is_empty():
		var panel := overlay.get_node("SystemMenu")
		var index: int = panel.get_meta("rows").find(get_viewport().gui_get_focus_owner())
		pages.remember("_field_menu",[panel.get_meta("section"),maxi(index,0)])
	pages.slots(saving)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _quit_panel:
			if event.keycode == KEY_ESCAPE:
				_quit_panel.get_node("Cancel").pressed.emit()
			get_viewport().set_input_as_handled()
			return
		# Slot confirmation is modal. F5 must not overwrite slot one while
		# the player is considering another slot, and F9 must not bypass Cancel.
		if event.keycode in [KEY_F5, KEY_F9] and overlay.has_node("SaveConfirm"):
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and not started and not menu_open:
			_ask_quit()
			return
		if started and stage.presentation_busy():
			return
		if (
			started
			and not menu_open
			and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_E]
			and overlay.has_node("Dialogue")
		):
			_next_line()
			return
		if event.keycode == KEY_ESCAPE and overlay.has_node("Discard"):
			item_menu.inventory()
			return
		if event.keycode == KEY_M and overlay.has_node("QuestJournal"):
			pages._read_map(pages.return_to_map)
			return
		if event.keycode in [KEY_F5,KEY_F9]:
			get_viewport().set_input_as_handled()
			if not started:
				if event.keycode == KEY_F9:
					pages.select_save(1,false,true)
			elif menu_open:
				if overlay.has_node("SystemMenu") or overlay.has_node("SaveBrowser"):
					var saving: bool = event.keycode == KEY_F5
					if saving and not session.runtime().save_enabled:
						_toast("此时不能存档")
						return
					pages.select_save(1,saving)
			elif event.keycode == KEY_F5 and not session.runtime().save_enabled:
				_toast("此时不能存档")
			else:
				pages.select_save(1,event.keycode == KEY_F5,true)
			return
		if started and session.ready() and not menu_open:
			if event.keycode == KEY_B:
				pages.reset()
				pages.bag("药品")
				return
			if event.keycode == KEY_R and session.state.world.map_id in ChapterSession.INNS:
				pages.inn()
				return
			if event.keycode == KEY_T and _outdoors():
				var id: String = session.state.world.map_id
				weather_index = (weather_index + 1) % 3 if preview_map == id else 1
				preview_map = id
				stage._show_map(id, true, ["", "night", "rain"][weather_index])
				stage.advance(0., elapsed)
				_toast(["恢复当地天色", "天色预览  ·  月夜", "天色预览  ·  夜雨"][weather_index])
				return
		if started and overlay.has_node("BattleCommands") and event.keycode in [KEY_Q, KEY_R]:
			_cycle_target(1 if event.keycode == KEY_R else -1)
			return
		if not started and event.keycode == KEY_ESCAPE and menu_open:
			_title(&"Continue" if overlay.has_node("SaveBrowser") else &"Settings")
			return
		if started and event.keycode == KEY_F5 and not session.runtime().save_enabled:
			_toast("此时不能存档")
			return
		if started and event.keycode == KEY_ESCAPE and session.request().has("variable"):
			_respond({"choice": -1})
			return
	super(event)


func _cycle_target(direction: int) -> void:
	if stage.attack_all:
		return
	var targets: Array = session.combat_actions().get("enemy_targets", [])
	if not targets.is_empty():
		_target(targets[posmod(targets.find(battle_target) + direction, targets.size())])


# Keep focus on the current battle step. Godot's automatic focus search can
# otherwise send a gamepad from a spell row to a button in another column.
func _battle_key(event: InputEvent) -> Key:
	if event is InputEventKey and event.pressed:
		var key: Key = event.keycode if event.keycode else event.physical_keycode
		match key:
			KEY_W: return KEY_UP
			KEY_A: return KEY_LEFT
			KEY_S: return KEY_DOWN
			KEY_D: return KEY_RIGHT
			KEY_KP_ENTER, KEY_SPACE, KEY_E: return KEY_ENTER
		return key
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: return KEY_UP
			JOY_BUTTON_DPAD_DOWN: return KEY_DOWN
			JOY_BUTTON_DPAD_LEFT: return KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT: return KEY_RIGHT
			JOY_BUTTON_A: return KEY_ENTER
			JOY_BUTTON_B, JOY_BUTTON_START: return KEY_ESCAPE
			JOY_BUTTON_LEFT_SHOULDER: return KEY_Q
			JOY_BUTTON_RIGHT_SHOULDER: return KEY_R
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var axis: int = event.axis
		if absf(event.axis_value) < .35:
			_stick[axis] = 0
		elif absf(event.axis_value) >= .65 and _stick[axis] != int(signf(event.axis_value)):
			_stick[axis] = int(signf(event.axis_value))
			if event.axis == JOY_AXIS_LEFT_X:
				return KEY_RIGHT if event.axis_value > 0. else KEY_LEFT
			return KEY_DOWN if event.axis_value > 0. else KEY_UP
	return KEY_NONE


func _input(event: InputEvent) -> void:
	if _quit_panel:
		return
	if not started:
		if menu_open and (
			event.is_action_pressed("ui_cancel") or
			(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
		):
			for path in ["TitleSettings/Back", "SoundSettings/Back"]:
				var back := overlay.get_node_or_null(path) as Button
				if back:
					get_viewport().set_input_as_handled()
					back.pressed.emit()
					break
		return
	if overlay.has_node("StopSurround") and (
		_battle_key(event) == KEY_ESCAPE or
		(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	):
		_stop_surround()
		get_viewport().set_input_as_handled()
		return
	if stage.presentation_busy():
		return
	if menu_open and pages.route_input(event):
		get_viewport().set_input_as_handled()
		return
	var status := overlay.get_node_or_null("BattleStatus") as BattleStatus
	if status:
		if status.navigate(event, _battle_key(event)):
			get_viewport().set_input_as_handled()
		return
	var picker := overlay.get_node_or_null("BattleSelection") as Selection
	var panel := overlay.get_node_or_null("BattleCommands")
	if not picker and not panel:
		return
	if event is InputEventMouseButton:
		if not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if picker:
				picker.cancel()
			else:
				_back_command()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if picker and picker.aiming and not picker.contains_ui_point(event.position):
				var slot := stage.pick_slot(picker.side,picker.eligible,event.position)
				if slot < 0:
					return
				if picker.slot == slot:
					picker.confirm()
				else:
					picker.choose(slot)
			elif panel and panel.get_meta("targeting",true) and not stage.attack_all and not panel.get_global_rect().has_point(event.position):
				var slot := stage.pick_slot("enemies",session.combat_actions().enemy_targets,event.position)
				if slot < 0:
					return
				_target(slot)
			else:
				return
		else:
			return
		get_viewport().set_input_as_handled()
		return
	var key := _battle_key(event)
	if key == KEY_NONE:
		# Never let an analogue repeat move focus while the stick is held.
		if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			get_viewport().set_input_as_handled()
		return
	var echo: bool = event is InputEventKey and event.echo
	if picker:
		if picker.navigate(key,echo):
			get_viewport().set_input_as_handled()
		return
	if key not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_ENTER,KEY_ESCAPE,KEY_Q,KEY_R]:
		return
	get_viewport().set_input_as_handled()
	if key == KEY_ENTER:
		if not echo:
			var chosen := _command_button(panel, _command_index)
			if chosen.visible and not chosen.disabled:
				chosen.pressed.emit()
	elif key == KEY_ESCAPE:
		if not echo:
			_back_command()
	elif key in [KEY_Q, KEY_R]:
		_cycle_target(1 if key == KEY_R else -1)
	elif _battle_options:
		var step := 1 if key in [KEY_RIGHT,KEY_DOWN] else -1
		var row := BATTLE_OPTIONS.find(_command_index)
		for n in BATTLE_OPTIONS.size():
			row = posmod(row + step, BATTLE_OPTIONS.size())
			var button := _command_button(panel, BATTLE_OPTIONS[row])
			if not button.disabled:
				button.grab_focus()
				break
	else:
		var index: int = {KEY_UP:0, KEY_LEFT:1, KEY_DOWN:6, KEY_RIGHT:9}[key]
		var button := _command_button(panel,index)
		if button and not button.disabled:
			button.grab_focus()


func _command_button(panel: Node, index: int) -> Button:
	if index == 9:
		return panel.get_node_or_null("Coop") as Button
	return panel.get_node("Options" if index == 6 else "Command%d" % index) as Button


func _back_command() -> void:
	if not _battle_options and session.combat_actions().get("back",false):
		_do_combat({"type":"back"})
	else:
		_options(false)


func _options(opened: bool) -> void:
	_battle_options = opened
	_command_index = BATTLE_OPTIONS[0] if opened else 0
	token = ""
	_refresh()


func _battle_status(view_slot := -1) -> void:
	_clear_overlay()
	BattleStatus.new().open(self,view_slot)


func _surrounding() -> bool:
	# The VM appends to a battle's log but replaces its combat snapshot every turn.
	var rt := session.runtime()
	return _surround_round >= 0 and is_same(_surround_log,rt.get("battle_log")) \
		and session.request().get("kind") == "battle" and rt.combat.get("phase") == "select"


func _surround() -> void:
	_surround_log = session.runtime().battle_log
	_surround_round = session.runtime().combat.round
	_do_combat({"type":"surround"})
	if not _surrounding():
		_stop_surround()


func _stop_surround() -> void:
	_surround_log = []
	_surround_round = -1
	var stop := overlay.get_node_or_null("StopSurround")
	if stop:
		overlay.remove_child(stop)
		stop.queue_free()


func _combat_list(kind: String) -> void:
	_clear_overlay()
	Selection.new().open(self,kind)


func _target(slot: int) -> void:
	battle_target = slot
	token = ""
	_refresh()


func _battle(_request: Dictionary) -> void:
	if session.runtime().get("combat", {}).is_empty():
		session.begin_battle()
		return
	if _surround_round >= 0:
		# Never repeat a rejected command, or continue into a different encounter.
		if _surrounding() and session.runtime().combat.round > _surround_round:
			_surround()
			return
		_stop_surround()
	var opts := session.combat_actions()
	if opts.is_empty():
		return
	var battle: Dictionary = session.runtime().combat
	if opts.enemy_targets.is_empty():
		_toast("暂无有效目标")
		return
	if battle_target not in opts.enemy_targets:
		battle_target = opts.enemy_targets[0]
	stage.target = battle_target
	stage.selecting = opts.actor
	var p := _panel(Selection.BAR)
	p.name = "BattleCommands"
	PartyStrip.floor_shade(p)
	var caster: Dictionary = battle.party[opts.actor]
	var strip := PartyStrip.new()
	p.add_child(strip)
	strip.setup(self,battle,opts.actor)
	var all_enemies := int(caster.get("attack_mask_raw",0)) > 15
	var target_label := Ink.label(p,"",Rect2(800,3,274,45),25,IVORY,SERIF)
	target_label.name = "TargetName"
	var target_sub := Ink.label(p,"",Rect2(800,43,286,51),16,Ink.SPIRIT)
	target_sub.name = "TargetHealth"
	var hint := _hint(p,Rect2(800,93,293,62),"","","")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cycle := _button(p,"切换",Rect2(997,7,85,44),_cycle_target.bind(1))
	cycle.focus_mode = Control.FOCUS_NONE
	cycle.add_theme_font_size_override("font_size",16)
	var attack := _do_combat.bind({"type": "attack", "target": battle_target})
	if not all_enemies and opts.enemy_targets.size() > 1:
		attack = _combat_list.bind("attack")
	var coop := _do_combat.bind({"type":"coop"})
	if not opts.get("coop_all",false) and opts.enemy_targets.size() > 1:
		coop = _combat_list.bind("coop")
	var coop_name := "合击" if opts.get("coop_magic_id","") == "" else str(content.magics[opts.coop_magic_id].name)
	var actions := [
		attack,
		_combat_list.bind("magic"),
		_combat_list.bind("item"),
		_gear,
		_do_combat.bind({"type": "defend"}),
		_do_combat.bind({"type": "flee"}),
		_options.bind(true),
		_surround,
		_battle_status,
		coop
	]
	var titles := ["全体攻击" if all_enemies else "攻击","术法","道具","装备","防御","逃跑","战术","围攻","状态","合击"]
	var cross := {0:Vector2(531,1),1:Vector2(407,55),6:Vector2(531,108),9:Vector2(651,55)}
	for i in actions.size():
		if i==9 and battle.party.size()==1:
			continue
		var rect := Rect2(cross.get(i,Vector2.ZERO),Vector2(123,50))
		if _battle_options and i in BATTLE_OPTIONS:
			var k := BATTLE_OPTIONS.find(i)
			rect = Rect2(421+(k/3)*174,2+(k%3)*54,158,50)
		var b := _button(p,titles[i],rect,actions[i])
		b.name = "Options" if i==6 else "Coop" if i==9 else "Command%d"%i
		b.visible = i in BATTLE_OPTIONS if _battle_options else cross.has(i)
		Ink.unboxed(b,20 if titles[i].length()<=3 else 18,false,31)
		var reason := ""
		if i==1 and caster.status.has("seal"):
			reason = "封魔"
		elif i==9 and not opts.get("coop",false):
			reason = "人手不足"
		elif i==5 and not opts.flee:
			reason = "本战不可逃"
		if not reason.is_empty():
			b.disabled = true
			b.text = titles[i]+"  "+reason
			b.add_theme_font_size_override("font_size",14)
			b.add_theme_color_override("font_disabled_color",Color("f7b59e"))
			for state in Ink.STATES:
				b.get_theme_stylebox(state).content_margin_left = 11
		b.focus_entered.connect(func():
			_command_index = i
			stage.attack_all = opts.coop_all if i==9 else all_enemies
			var targeting := i in [0,9]
			p.set_meta("targeting",targeting)
			cycle.visible = targeting and not stage.attack_all and opts.enemy_targets.size()>1
			var word := "敌方全体" if stage.attack_all else Selection.fighter_name(battle.enemies,battle_target)
			target_label.text = word if targeting else titles[i]
			target_label.add_theme_font_size_override("font_size",25)
			Ink.fitted(target_label,191 if cycle.visible else 273,16)
			if targeting:
				var foe: Dictionary = battle.enemies[battle_target]
				target_sub.text = "共 %d 名敌人" % opts.enemy_targets.size() if stage.attack_all else "生命  %d / %d" % [foe.hp,foe.max_hp]
				if i==9:
					target_sub.text = coop_name + "    " + target_sub.text
					if opts.coop_magic_id != "":
						target_sub.text += "\n"+Selection.cost_preview(self,caster,int(content.magics[opts.coop_magic_id].cost_mp),true)
			else:
				target_sub.text = {1:"查看已习得的招式",2:"用药或投掷物品",4:"本回合防御",5:"尝试脱离战斗",6:"围攻、道具、防御、逃跑、状态",
					7:"全队连续攻击，替换已选指令",8:"查看战况、切换队员或换装"}.get(i,"")
			target_sub.add_theme_font_size_override("font_size",16)
			Ink.fitted(target_sub,286,14)
			var keys := "方向键选择    回车确认"
			var pad := "方向键选择    A 确认"
			var finger := "点选指令"
			if i==7:
				keys = "回车开始    Esc 随时停止"
				pad = "A 开始    B 随时停止"
				finger = "点围攻开始，点屏幕下方停止"
			elif targeting:
				var next := "确认即出招" if not cycle.visible else "确认后选敌"
				keys = ("Q / R 切换    " if cycle.visible else "")+next
				pad = ("肩键切换    " if cycle.visible else "")+next
				finger = "轻触后选择目标" if cycle.visible else "轻触指令即出招"
			if i==9 and opts.get("back",false):
				keys += "\n合击会替换全队已选指令"
				pad += "\n合击会替换全队已选指令"
				finger += "\n合击会替换全队已选指令"
			elif i!=7 and (_battle_options or opts.get("back",false)):
				keys += "\nEsc 返回" if _battle_options else "\nEsc 重选上一人"
				pad += "\nB 返回" if _battle_options else "\nB 重选上一人"
			hint.set_meta("commands",[keys,pad,finger])
			hint.text = hint.get_meta("commands")[_device_index()]
			stage.queue_redraw()
		)
	if _battle_options:
		var back := _button(p,"返回",Rect2(595,110,158,50),_options.bind(false))
		Ink.unboxed(back,19,false,31)
		back.focus_mode = Control.FOCUS_NONE
	var current := _command_button(p,_command_index)
	if not current or not current.visible or current.disabled:
		current = _command_button(p,BATTLE_OPTIONS[0] if _battle_options else 0)
	current.grab_focus()


func _do_combat(command: Dictionary) -> void:
	_stick = Vector2i.ZERO
	_battle_options = false
	_command_index = 0
	super(command)


func _gear(slot := -1, from_status := false) -> void:
	_gear_status_slot = slot if from_status else -1
	item_menu.open("装备",session.combat_actions().actor if slot < 0 else slot,"")


func _settlement(result: Dictionary) -> void:
	stage.selecting = -1
	# Random encounters return to the field after the escape animation.
	if result.outcome == "fled" and result.get("random",false):
		_respond()
		return
	Outcome.new().open(self,result)


func _outdoors() -> bool:
	return int(content.maps.get(session.state.world.map_id, {}).get("tile_set", 0)) in [1, 2, 9]


func _setup_field_keys() -> void:
	_field_keys.name = "FieldActions"
	_field_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(_field_keys)
	_field_keys.position = Vector2(603,657)
	_field_keys.size = Vector2(522,50)
	var falloff := Ink.rect(_field_keys,Rect2(-147,-57,928,137),Color("0b1024ea"))
	var mat := ShaderMaterial.new()
	mat.shader = Ink.SHADER
	mat.set_shader_parameter("layer",3)
	falloff.material = mat
	for i in 4:
		var code: Key = [KEY_E,KEY_B,KEY_M,KEY_ESCAPE][i]
		var b := _button(_field_keys,"",Rect2(i*130,0,126,50),touch._key.bind(code))
		b.name = ["Action","Bag","Map","Menu"][i]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font",font)
		b.add_theme_font_size_override("font_size",17)
	_context_key = _button(_field_keys,"",Rect2(-158,0,158,50),_field_action)
	_context_key.name = "Context"
	_context_key.focus_mode = Control.FOCUS_NONE
	_context_key.add_theme_font_size_override("font_size",17)
	_update_keys()


func _field_action() -> void:
	if session.state.world.map_id in ChapterSession.INNS:
		pages.inn()
	elif session.can_return_to_plain():
		pages._return_to_plain()


func _update_keys() -> void:
	if not _field_keys.is_inside_tree():
		return
	_field_keys.visible = not touch.enabled
	var ready: bool = started and session and session.ready() and not menu_open
	var inn: bool = ready and session.state.world.map_id in ChapterSession.INNS
	var downhill: bool = ready and session.can_return_to_plain()
	_context_key.visible = inn or downhill
	_context_key.text = ("投宿" if using_pad else "R  投宿") if inn else "返回原野陌"
	_context_key.add_theme_stylebox_override("normal",Ink.box(Color("131829d8")))
	for i in 4:
		var b := _field_keys.get_child(i) as Button
		var key: String = (["A","Y","X","Start"] if using_pad else ["E","B","M","Esc"])[i]
		b.text = key + "  " + ["交互","行囊","地图","菜单"][i]


func _toast(text: String) -> void:
	if saves is WebSaves and saves.awaiting_notice:
		saves.awaiting_notice = false
		text = "正在保存至本机浏览器…"
	super(text)
	notice.autowrap_mode = TextServer.AUTOWRAP_OFF
	notice.size = Vector2.ZERO
	notice.reset_size()
	if notice.size.x > 970:
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.size.x = 970.
		notice.size.y = notice.get_combined_minimum_size().y
	else:
		notice.autowrap_mode = TextServer.AUTOWRAP_OFF
	_position_notice()


func _position_notice() -> void:
	notice.position = Vector2((size.x-notice.size.x*stage.scale.x)*.5,stage.scale.y*(13. if menu_open else 85.))


func _refresh_notice() -> void:
	notice.visible = toast_time > 0. and not _ending_fullscreen() and not _quit_panel
	_update_keys()
	if notice.visible:
		notice.text = toast_text
		_position_notice()


func _next_line() -> void:
	var body := overlay.get_node_or_null("Dialogue/Text") as RichTextLabel
	if body and body.visible_ratio < 1.:
		body.visible_ratio = 1.
		return
	_respond()


func _clear_overlay() -> void:
	# Walking and NPC ticks can refresh an already empty overlay repeatedly.
	# Those are still the same field, even with two rapid taps on the stick.
	if overlay.get_child_count(true) > 0 or menu_open or not session or not session.ready():
		_ui_epoch += 1
	for node in overlay.get_children(true):
		overlay.remove_child(node)
		node.queue_free()
	if menu_open:
		hud.hide()
		toast_time = 0.
		notice.hide()
		if is_instance_valid(_place):
			_place.hide()


func _menu() -> void:
	if not session.ready():
		_resume_game()
		return
	if overlay.has_node("InventoryBrowser"):
		pages.back()
	else:
		pages.menu()


func _panel(rect: Rect2) -> Panel:
	if rect.position.y < 160 and is_instance_valid(_place):
		_place.hide()
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	overlay.add_child(p)
	Ink.frame(p)
	return p


func _button(parent: Control, text: String, rect: Rect2, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = rect.position
	b.size = rect.size
	Ink.button(b)
	b.focus_entered.connect(func():
		if not sound.stopping:
			sound.play_effect("menu_move")
	)
	# A page may be closed from pressed, from a shortcut or from a VM callback.
	# A delayed release must never run code belonging to the detached page.
	b.pressed.connect(func():
		if b.disabled or not b.is_inside_tree() or not b.is_visible_in_tree() or _closing:
			return
		if _quit_panel and not _quit_panel.is_ancestor_of(b):
			return
		sound.play_effect("confirm")
		callback.call()
	)
	parent.add_child(b)
	return b


func _label(
	parent: Control, text: String, position_: Vector2, font_size: int, color: Color
) -> Label:
	var line := super(parent, text, position_, font_size, color)
	if font_size >= 25:
		if parent is Panel and position_.x < 34. and position_.y < 36.:
			line.position.x = 37.
		line.add_theme_font_override("font", BRUSH)
	return line


func _open_map() -> void:
	super()


func _resume_game() -> void:
	pages.reset()
	pending_move = Vector2i.ZERO
	input_delay = .15
	menu_open = false
	token = ""
	_refresh()


func _close_map() -> void:
	if overlay.has_node("MapBrowser"):
		pages.back()
	else:
		_resume_game()


func _close_inventory() -> void:
	if not session.runtime().get("combat",{}).is_empty():
		var source := _gear_status_slot
		_gear_status_slot = -1
		super()
		if source >= 0 and overlay.has_node("BattleCommands"):
			_battle_status(source)
		return
	pages.back()


func _execute_slot(slot: int,saving: bool) -> void:
	super(slot,saving)
	if not menu_open:
		pages.reset()


func _track_map_command(record: Dictionary) -> void:
	super(record)
	pages.record(record.command)
	if record.command.kind == "world_tick" and stage.field:
		stage.field.receive_patrol(session, record.command.events)


func _save_snapshot() -> Dictionary:
	var saved := super()
	saved["travel_notes"] = pages.notes.duplicate(true)
	return saved


func _restore_save(saved: Dictionary) -> Dictionary:
	var source := saved.duplicate(true)
	source.erase("travel_notes")
	var result := super(source)
	if result.ok:
		pages.restore(saved.get("travel_notes", []))
	return result
