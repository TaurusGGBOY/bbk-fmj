extends CanvasLayer
## Built-in FLiNG-style modifier overlay (F10).
## Live switches/multipliers write only to ChapterSession.trainer (transient, never saved),
## so normal gameplay saves stay enabled. High-risk map/story/enemy jumps use an isolated preview.
const WEATHER := ["", "rain", "night", "grave", "coast"]
const PRESETS := [11, 63, 18, 40, 41, 42, 43, 44, 47, 2, 4]
const CHECKPOINTS := {
	"1:1:2": "2:1:1", "1:2:18": "2:3:1", "1:3:1": "2:1:23",
	"1:7:1": "2:1:39", "1:5:1": "2:1:37", "1:9:1": "2:1:42",
	"1:8:1": "2:1:44", "1:11:1": "2:1:43", "1:14:11": "2:3:11",
}
const MULT_OPTIONS := [1.0, 2.0, 5.0, 10.0]
const MULT_LABELS := ["1×", "2×", "5×", "10×"]
const SPEED_OPTIONS := [1.0, 1.5, 2.0, 3.0]
const SPEED_LABELS := ["1×", "1.5×", "2×", "3×"]
const TRAINER_SWITCHES := [
	["lock_hp", "无限生命（锁血）"],
	["lock_mp", "无限真气（不耗蓝）"],
	["one_hit_kill", "一击必杀"],
	["immune_status", "免疫异常状态"],
	["always_flee", "100% 逃跑成功"],
	["infinite_items", "物品使用不减"],
	["always_drop", "战利品 100% 必掉"],
	["no_encounters", "免暗雷（关随机战）"],
]
const AUDIO := "res://assets/chapter1/audio/"
const MAP_SHOT := "--debug-shot-map="
const BATTLE_SHOT := "--debug-shot-battle="
const FX_SHOT := "--debug-shot-fx="
const SCALE_SHOT := "--debug-shot-scale="

# The driver resolves a whole round synchronously. A frame-based refill would
# arrive after a lethal hit had already transitioned to the defeat screen.
class LockedCombat extends "res://src/chapter1/chapter_combat.gd":
	func _change(actor: Dictionary, hp_delta: int, mp_delta: int, reason: String,
			defer_drop := false, joint := false) -> void:
		if actor.side == "party":
			hp_delta = maxi(0, hp_delta)
		super(actor, hp_delta, mp_delta, reason, defer_drop, joint)


class PreviewSession extends ChapterSession:
	var locked := false

	func _combat_driver() -> RefCounted:
		if not locked:
			return super()
		var driver := LockedCombat.new()
		driver.configure(_combat_catalog())
		driver.trainer = trainer
		return driver


# Even quicksave and the exit dialog must never reach the player's files in isolated preview.
class NoSlots extends SaveStore:
	func save_slot(_slot: int, _snapshot: Dictionary) -> Dictionary:
		return Checks.failure("debug_session")

	func load_slot(_slot: int, _pack: String, _identity: String) -> Dictionary:
		return Checks.failure("not_found")

	func choose(_panel: Control, _slot: int, _saving: bool) -> void:
		pass

	func download(_slot: int) -> void:
		pass


@onready var app = get_parent()
var original := {}
var title_music := ""
var previous_mode: ProcessMode
var previous_focus: Control
var tabs: TabContainer
var status: Label
var restore_button: Button
var maps: OptionButton
var weather: OptionButton
var enemies: LineEdit
var lock: CheckButton
var hooks := {}
var _switch_controls := {}
var _mult_controls := {}
var _speed_control: OptionButton
var _level_spin: SpinBox
var _stat_target: OptionButton
var _trainer_cfg := {
	"lock_hp": false,
	"lock_mp": false,
	"one_hit_kill": false,
	"immune_status": false,
	"always_flee": false,
	"infinite_items": false,
	"always_drop": false,
	"no_encounters": false,
	"damage_mult": 1.0,
	"defense_mult": 1.0,
	"exp_mult": 1.0,
	"money_mult": 1.0,
	"game_speed": 1.0,
}
var preview: TextureRect
var counter: Label
var play: Button
var slow: CheckButton
var audio: AudioStreamPlayer
var atlas: AtlasTexture
var columns := 1
var frames := 0
var frame := 0
var fps := 0.
var fraction := 0.


func _ready() -> void:
	name = "DebugModifier"
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(SCALE_SHOT):
			_capture_scale_audit.call_deferred(arg.trim_prefix(SCALE_SHOT))
			break
		if arg.begins_with(MAP_SHOT) or arg.begins_with(BATTLE_SHOT) or arg.begins_with(FX_SHOT):
			_capture.call_deferred(arg)
			break


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F10:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and not app._closing and (visible or not app._quit_panel):
			_toggle()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and visible and is_node_ready():
		_toggle()


func _sync_trainer_to(vm: ChapterSession) -> void:
	if not vm:
		return
	for key in _trainer_cfg:
		vm.trainer[key] = _trainer_cfg[key]
	if vm is PreviewSession:
		vm.locked = bool(_trainer_cfg.get("lock_hp", false))


func _apply_game_speed() -> void:
	if visible:
		Engine.time_scale = 1.0
	else:
		Engine.time_scale = clampf(float(_trainer_cfg.get("game_speed", 1.0)), 1.0, 3.0)


func _toggle() -> void:
	if visible:
		_stop_music()
		hide()
		set_process(false)
		app.process_mode = previous_mode
		_sync_trainer_to(app.session)
		_apply_game_speed()
		if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
			previous_focus.grab_focus()
		previous_focus = null
		return
	Engine.time_scale = 1.0
	previous_mode = app.process_mode
	previous_focus = get_viewport().gui_get_focus_owner()
	get_viewport().gui_release_focus()
	app.process_mode = Node.PROCESS_MODE_DISABLED
	if not tabs:
		_build()
	_refresh_stat_targets()
	_sync_controls_from_cfg()
	maps.select(maxi(0, app.content.maps.keys().find(app.stage.previous_map)))
	restore_button.disabled = original.is_empty()
	status.text = "隔离预览中，存读档已停用，可随时返回原进度。" if not original.is_empty() else "风灵修改直接作用于当前进度，可正常存读档；开关仅内存生效。"
	show()
	set_process(true)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row


func _label(parent: Control, text: String, size_px := 0) -> Label:
	var label := Label.new()
	label.text = text
	if size_px > 0:
		label.add_theme_font_size_override("font_size", size_px)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable, min_w := 124, min_h := 44) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_w, min_h)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _check(parent: Control, text: String) -> CheckButton:
	var button := CheckButton.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _select(parent: Control, caption: String, entries: Array, min_h := 44) -> OptionButton:
	if not caption.is_empty():
		_label(parent, caption)
	var box := OptionButton.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.fit_to_longest_item = false
	box.custom_minimum_size = Vector2(140, min_h)
	parent.add_child(box)
	for entry in entries:
		box.add_item(str(entry))
	box.get_popup().max_size.y = 560
	return box


func _page(title: String, scrollable := false) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 7 if scrollable else 12)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if scrollable:
		var scroll := ScrollContainer.new()
		scroll.name = title
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var pad := MarginContainer.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.add_theme_constant_override("margin_top", 10)
		pad.add_theme_constant_override("margin_bottom", 10)
		pad.add_theme_constant_override("margin_left", 16)
		pad.add_theme_constant_override("margin_right", 16)
		scroll.add_child(pad)
		pad.add_child(page)
	else:
		var pad := MarginContainer.new()
		pad.name = title
		for edge in ["top", "bottom", "left", "right"]:
			pad.add_theme_constant_override("margin_" + edge, 20)
		tabs.add_child(pad)
		pad.add_child(page)
	return page


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color("030f17a8")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme = Theme.new()
	panel.theme.default_font = app.font
	panel.theme.default_font_size = 18
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10282c")
	style.set_content_margin_all(18)
	style.set_corner_radius_all(12)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color("d8bf8470")
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	var head := _row(body)
	var title := _label(head, "伏魔记 · 风灵内置修改器", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", app.GOLD)
	restore_button = _button(head, "返回原进度", _restore, 136, 38)
	_button(head, "关闭  F10", _toggle, 124, 38)
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(1140, 610)
	body.add_child(tabs)
	status = _label(body, "", 16)
	status.add_theme_color_override("font_color", app.GOLD)
	_trainer_page(_page("风灵修改", true))
	_map_page(_page("地图与隔离调试"))
	_asset_page(_page("剧情与资产直览器"))


func _section_title(parent: Control, text: String) -> void:
	var lbl := _label(parent, text, 17)
	lbl.add_theme_color_override("font_color", app.GOLD)


func _trainer_page(page: Control) -> void:
	_section_title(page, "1. 战斗与探索开关（实时生效，允许存读档）")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 2)
	page.add_child(grid)
	_switch_controls.clear()
	for entry in TRAINER_SWITCHES:
		var key: String = entry[0]
		var cb := _check(grid, entry[1])
		_switch_controls[key] = cb
		cb.toggled.connect(_on_switch_toggled.bind(key))
		if key == "lock_hp":
			lock = cb

	page.add_child(HSeparator.new())
	_section_title(page, "2. 倍率与全局速度")
	var mgrid := GridContainer.new()
	mgrid.columns = 3
	mgrid.add_theme_constant_override("h_separation", 20)
	mgrid.add_theme_constant_override("v_separation", 6)
	page.add_child(mgrid)
	_mult_controls.clear()
	for entry in [
		["damage_mult", "伤害倍率"],
		["defense_mult", "防御倍率"],
		["exp_mult", "经验倍率"],
		["money_mult", "银两倍率"],
	]:
		var key: String = entry[0]
		var row := _row(mgrid)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var opt := _select(row, entry[1], MULT_LABELS, 34)
		_mult_controls[key] = opt
		opt.item_selected.connect(func(idx: int): _on_mult_selected(key, idx))
	var speed_row := _row(mgrid)
	speed_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_control = _select(speed_row, "全局速度", SPEED_LABELS, 34)
	_speed_control.item_selected.connect(_on_speed_selected)

	page.add_child(HSeparator.new())
	_section_title(page, "3. 快捷补给、银两、等级与属性")
	var r1 := _row(page)
	_button(r1, "满血满蓝清异常", _modify.bind("heal"), 170, 36)
	_button(r1, "战斗一键胜利", _win, 150, 36)
	_button(r1, "重置全部开关", _reset_trainer, 150, 36)

	var r2 := _row(page)
	_button(r2, "银两 +10000", _modify.bind("money_add"), 144, 36)
	_button(r2, "银两满 99999", _modify.bind("money_max"), 144, 36)
	_button(r2, "解锁全 107 术法", _modify.bind("magic"), 170, 36)
	_button(r2, "发放全 216 物品", _modify.bind("goods"), 170, 36)

	var r3 := _row(page)
	_button(r3, "全队升 1 级", _modify.bind("level_up"), 144, 36)
	_label(r3, "指定等级")
	_level_spin = SpinBox.new()
	_level_spin.min_value = 1
	_level_spin.max_value = 99
	_level_spin.value = 30
	_level_spin.custom_minimum_size = Vector2(92, 34)
	r3.add_child(_level_spin)
	_button(r3, "应用等级", _apply_target_level, 124, 36)

	var r4 := _row(page)
	_stat_target = _select(r4, "目标", ["全队"], 34)
	_stat_target.custom_minimum_size = Vector2(150, 34)
	for pair in [["attack", "武术+20"], ["defense", "防御+20"], ["speed", "身法+20"], ["lingli", "灵力+20"], ["luck", "吉运+20"]]:
		_button(r4, pair[1], _boost_stat.bind(pair[0], 20), 104, 36)


func _refresh_stat_targets() -> void:
	if not _stat_target:
		return
	var prev := _stat_target.selected
	_stat_target.clear()
	_stat_target.add_item("全队")
	if app.started and not app.session.state.is_empty():
		for id in app.session.state.party:
			var actor: Dictionary = app.session.state.actors.get(id, {})
			_stat_target.add_item(str(actor.get("name", id)))
	_stat_target.select(clampi(prev, 0, _stat_target.item_count - 1))


func _sync_controls_from_cfg() -> void:
	for key in _switch_controls:
		_switch_controls[key].set_pressed_no_signal(bool(_trainer_cfg.get(key, false)))
	for key in _mult_controls:
		var idx := MULT_OPTIONS.find(float(_trainer_cfg.get(key, 1.0)))
		_mult_controls[key].select(maxi(0, idx))
	if _speed_control:
		var sidx := SPEED_OPTIONS.find(float(_trainer_cfg.get("game_speed", 1.0)))
		_speed_control.select(maxi(0, sidx))


func _on_switch_toggled(enabled: bool, key: String) -> void:
	_trainer_cfg[key] = enabled
	_sync_trainer_to(app.session)
	var label_text := key
	for entry in TRAINER_SWITCHES:
		if entry[0] == key:
			label_text = entry[1]
			break
	if key == "lock_hp":
		status.text = "锁血已开" if enabled else "锁血已关"
	else:
		status.text = "%s：%s" % [label_text, "已开" if enabled else "已关"]


func _on_mult_selected(key: String, idx: int) -> void:
	var val: float = MULT_OPTIONS[clampi(idx, 0, MULT_OPTIONS.size() - 1)]
	_trainer_cfg[key] = val
	_sync_trainer_to(app.session)
	status.text = "%s 已设为 %s" % [{"damage_mult": "伤害倍率", "defense_mult": "防御倍率", "exp_mult": "经验倍率", "money_mult": "银两倍率"}.get(key, key), MULT_LABELS[idx]]


func _on_speed_selected(idx: int) -> void:
	var val: float = SPEED_OPTIONS[clampi(idx, 0, SPEED_OPTIONS.size() - 1)]
	_trainer_cfg["game_speed"] = val
	_sync_trainer_to(app.session)
	status.text = "全局速度已设为 %s（关闭 F10 后生效）" % SPEED_LABELS[idx]


func _reset_trainer() -> void:
	for key in _trainer_cfg:
		if _trainer_cfg[key] is bool:
			_trainer_cfg[key] = false
		else:
			_trainer_cfg[key] = 1.0
	_sync_trainer_to(app.session)
	_sync_controls_from_cfg()
	Engine.time_scale = 1.0
	status.text = "全部开关与倍率已重置为 1×。"


func _target_session(allow_sandbox := false) -> ChapterSession:
	if app.started and not app.session.state.is_empty():
		_sync_trainer_to(app.session)
		return app.session
	if allow_sandbox:
		var sb := _sandbox()
		_sync_trainer_to(sb)
		return sb
	status.text = "请先进入游戏或读档后再修改进度。"
	return null


func _map_page(page: Control) -> void:
	_label(page, "提示：地图传送与强开战斗将进入隔离预览（停用存读档），可随时点右上角「返回原进度」。", 17)
	var row := _row(page)
	var names := []
	for id in app.content.maps:
		names.append("%s    %s" % [id, app.content.maps[id].name])
	maps = _select(row, "地图", names, 46)
	_button(row, "传送", func():
		_teleport(app.content.maps.keys()[maps.selected], WEATHER[weather.selected]), 132, 46)
	row = _row(page)
	weather = _select(row, "天气", ["正常", "夜雨  rain", "月夜  night", "墓地  grave", "海岸  coast"], 46)
	_button(row, "应用到当前地图", func():
		_teleport(app.stage.previous_map, WEATHER[weather.selected], "", true), 180, 46)
	page.add_child(HSeparator.new())
	_section_title(page, "指定敌人开战（隔离预览）")
	row = _row(page)
	var enames := []
	for index in PRESETS:
		enames.append("%d    %s" % [index, app.content.actors["3:3:%d" % index].name])
	var preset := _select(row, "敌人预设", enames, 46)
	preset.allow_reselect = true
	preset.item_selected.connect(func(i): enemies.text = str(PRESETS[i]))
	row = _row(page)
	_label(row, "敌人编号")
	enemies = LineEdit.new()
	enemies.text = "11"
	enemies.placeholder_text = "1 至 3 名，如 11,43 或 3:3:11,3:3:43"
	enemies.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(enemies)
	_button(row, "开始战斗", func():
		var ids := _parse_enemies(enemies.text)
		if ids.is_empty():
			status.text = "请输入 1 至 3 个有效敌人编号。"
		elif _fight(ids):
			_toggle(), 140, 46)
	page.add_child(HSeparator.new())
	_section_title(page, "画面调试")
	var hrow := _row(page)
	for pair in [["光束", "set_debug_godrays"], ["PBR 调试", "set_debug_pbr"]]:
		var control := _check(hrow, pair[0])
		control.set_pressed_no_signal(pair[1] == "set_debug_godrays")
		hooks[pair[1]] = control
		control.toggled.connect(_apply_hook.bind(pair[1]))


func _apply_hook(enabled: bool, method: String) -> void:
	for node in [app.stage, app.stage.field]:
		if node.has_method(method):
			node.call(method, enabled)
			return
	status.text = "当前场景未接入此画面选项。"


func _parse_enemies(csv: String) -> Array:
	var ids := []
	for raw in csv.replace("，", ",").split(","):
		var word := raw.strip_edges().trim_prefix("3:3:")
		if not word.is_valid_int() or not app.content.actors.has("3:3:" + word):
			return []
		ids.append(int(word))
	return ids if ids.size() <= 3 else []


# Keep the live session, its signals, journal and store intact. A preview
# uses its own trace and never forwards commands to the story replay log.
func _sandbox() -> PreviewSession:
	if not original.is_empty():
		_sync_trainer_to(app.session)
		return app.session
	for key in ["session", "saves", "started", "map_journal", "_journal_epoch", "_map_departure",
			"world_tick_elapsed", "_world_tick_epoch", "playtime_elapsed", "battle_target",
			"preview_map", "weather_index"]:
		original[key] = app.get(key)
	original.notes = app.pages.notes
	title_music = app.sound.current_track
	app.pages.notes = original.notes.duplicate(true)
	app.map_journal = ChapterMapJournal.new()
	app._journal_epoch = -1
	app._map_departure = {}
	app.saves = NoSlots.new()
	var vm := PreviewSession.new(app.content)
	vm.trace_limit = 128
	if app.started and not app.session.state.is_empty():
		vm.state = app.session.state.duplicate(true)
		vm.map_load_sequence = app.session.map_load_sequence
	else:
		vm.start_new()
		vm.runtime().request = {}
		vm.runtime().active = false
		vm.runtime().script = ""
		vm.state.world.map_id = app.stage.previous_map
		_place_lead(vm)
	if vm.state.party.is_empty():
		for id in ["3:1:1", "3:1:2", "3:1:3"]:
			vm.state.party.append(id)
			vm.state.actors[id] = app.content.actors[id].duplicate(true)
	vm.runtime().save_enabled = false
	vm.changed.connect(app._refresh)
	vm.recorded.connect(app._track_map_command)
	vm.recorded.connect(app.sound.on_record)
	_sync_trainer_to(vm)
	app.session = vm
	app.stage.session = vm
	app.started = true
	if restore_button:
		restore_button.disabled = false
	return vm


func _reset_ui() -> void:
	app.sound.stop_voice()
	app._stop_surround()
	app.menu_open = false
	app._battle_options = false
	app._command_index = 0
	app.pending_move = Vector2i.ZERO
	app.toast_time = 0.
	app.toast_text = ""
	app.token = ""
	app.elapsed = 0.
	app._clear_overlay()
	if is_instance_valid(app._place):
		app._place.free()
	app._last_place = ""
	app.queue_redraw()


func _restore() -> void:
	if original.is_empty():
		return
	_reset_ui()
	Engine.time_scale = 1.0
	for key in _trainer_cfg:
		_trainer_cfg[key] = false if _trainer_cfg[key] is bool else 1.0
	app.pages.notes = original.notes
	original.erase("notes")
	for key in original:
		app.set(key, original[key])
	original.clear()
	app.session.trainer.clear()
	app.stage.session = app.session
	_sync_controls_from_cfg()
	if hooks.has("set_debug_pbr"):
		hooks["set_debug_pbr"].button_pressed = false
	if hooks.has("set_debug_godrays"):
		hooks["set_debug_godrays"].button_pressed = true
	weather.select(0)
	app.stage._update_battle({}, 0.)
	if app.started:
		var id: String = app.session.state.world.map_id
		if not id.is_empty():
			var profile: String = ["", "night", "rain"][app.weather_index] if app.preview_map == id else ""
			app.stage._show_map(id, true, profile)
		app.stage.advance(0., 0.)
		app._restoring_map = true
		app._refresh()
		app._restoring_map = false
	else:
		app.stage.advance(0., 0.)
		app.sound.ambience(false, false, title_music)
		app._title()
	if visible:
		_toggle()


# Choose an unoccupied tile off all event triggers, preferring
# connected ground near the centre. Collision data stays read-only.
func _place_lead(vm: ChapterSession) -> bool:
	var world: Dictionary = vm.state.world
	var map: Dictionary = app.content.maps[world.map_id]
	var center := Vector2(map.width - 1, map.height - 1) * .5
	var best := INF
	var cell := Vector2i.ZERO
	for c in map.cells:
		if not c.walkable or int(c.event) != 0 or not vm._object_at(c.x, c.y).is_empty():
			continue
		var at := Vector2i(c.x, c.y)
		var score := center.distance_squared_to(Vector2(at))
		if score >= best:
			continue
		for dir in ChapterSession.DIRECTIONS:
			var to: Vector2i = at + dir
			if app.content.cell(world.map_id, to.x, to.y).get("walkable", false) and vm._object_at(to.x, to.y).is_empty():
				cell = at
				best = score
				break
	if best == INF:
		return false
	world.x = cell.x
	world.y = cell.y
	world.camera_x = cell.x - 4
	world.camera_y = cell.y - 3
	return true


func _teleport(id: String, profile: String, gut := "", lighting_only := false) -> bool:
	if not app.content.maps.has(id) or profile not in WEATHER:
		return false
	if lighting_only and app.started and not app.session.ready():
		status.text = "请在地图探索时切换天气。"
		return false
	var vm := _sandbox()
	if not lighting_only:
		var before := vm.state
		vm.state = before.duplicate(true)
		vm.state.world.map_id = id
		vm.state.source_runtime = {
			"adapter_version": 1, "script": "", "pc": 0, "active": false, "variables": {},
			"objects": {}, "scene_name": app.content.maps[id].name, "encounter": [],
			"request": {}, "save_enabled": false, "error": "", "steps": 0,
			"dodge_enabled": before.source_runtime.get("dodge_enabled", false),
		}
		if not gut.is_empty():
			vm._start_script(gut)
			vm.set_block_signals(true)
			var result := vm.pump()
			vm.set_block_signals(false)
			if not result.ok:
				vm.state = before
				return false
		if not _place_lead(vm):
			vm.state = before
			return false
		vm.map_load_sequence += 1
	_reset_ui()
	app.preview_map = id
	app.weather_index = maxi(0, ["", "night", "rain"].find(profile))
	app.stage._intro = false
	app.stage._fade = 0.
	app.stage._show_map(id, true, profile)
	app.stage.advance(0., 0.)
	app._refresh()
	for method in hooks:
		if hooks[method].button_pressed:
			_apply_hook(true, method)
	if visible:
		_toggle()
	return true


func _fight(ids: Array, level30 := false) -> bool:
	if app.started and not app.session.ready():
		status.text = "请先结束当前剧情或战斗，或传送至地图。"
		return false
	var vm := _sandbox()
	if level30:
		vm.state.party = ["3:1:1", "3:1:2", "3:1:3"]
		for id in vm.state.party:
			var actor: Dictionary = app.content.actors[id].duplicate(true)
			var stats: Dictionary = app.content.data.levelup_chains_by_id[actor.level_chain].levels[29]
			for key in ["level", "hp", "mp", "max_hp", "max_mp", "attack", "defense",
					"speed", "lingli", "luck", "next_level_exp", "magic_learn_count"]:
				actor[key] = stats[key]
			vm.state.actors[id] = actor
	_reset_ui()
	app.battle_target = 0
	app.stage.advance(0., 0.)
	vm._presentation({"absolute_offset": 0, "address": 0}, "battle",
		{"random": true, "enemies": ids, "args": [], "loss": 0, "win": 0})
	if not vm.begin_battle().ok:
		return false
	app.stage.advance(0., 0.)
	app._refresh()
	return true


func _sync_combat_actors(vm: ChapterSession) -> void:
	var combat: Dictionary = vm.runtime().get("combat", {})
	if combat.is_empty():
		return
	for i in combat.party.size():
		var cid: String = str(combat.party[i].id)
		if vm.state.actors.has(cid):
			var kept_side := str(combat.party[i].get("side", "party"))
			var kept_slot := int(combat.party[i].get("slot", i))
			var updated: Dictionary = vm.state.actors[cid].duplicate(true)
			updated["side"] = kept_side
			updated["slot"] = kept_slot
			updated["defending"] = bool(combat.party[i].get("defending", false))
			updated["status"] = combat.party[i].get("status", {}).duplicate(true)
			updated["modifiers"] = combat.party[i].get("modifiers", {}).duplicate(true)
			combat.party[i] = updated
	combat.inventory = vm.state.inventory.duplicate(true)


func _set_actor_level(vm: ChapterSession, actor: Dictionary, target_level: int) -> bool:
	var chain_id := str(actor.get("level_chain", ""))
	var chains: Dictionary = app.content.data.get("levelup_chains_by_id", {})
	if chain_id.is_empty() or not chains.has(chain_id):
		return false
	var rows: Array = chains[chain_id].get("levels", chains[chain_id].get("records", []))
	if rows.is_empty():
		return false
	var clamped_target := clampi(target_level, 1, rows.size())
	var cur_level := clampi(int(actor.get("level", 1)), 1, rows.size())
	var old_row: Dictionary = rows[cur_level - 1]
	var new_row: Dictionary = rows[clamped_target - 1]
	for key in ["max_hp", "max_mp", "attack", "defense", "speed", "lingli", "luck"]:
		var delta := int(new_row.get(key, 0)) - int(old_row.get(key, 0))
		actor[key] = clampi(int(actor.get(key, 0)) + delta, 1 if key in ["max_hp"] else 0, 65535)
	actor["level"] = clamped_target
	actor["experience"] = 0
	actor["next_level_exp"] = int(new_row.get("next_exp", new_row.get("next_level_exp", 0)))
	actor["hp"] = int(actor["max_hp"])
	actor["mp"] = int(actor["max_mp"])
	var driver := vm._combat_driver()
	var learn_count := int(new_row.get("learn_count", new_row.get("magic_learn_count", 0)))
	actor["magic_learn_count"] = maxi(learn_count, int(driver._learned_count(actor))) if clamped_target >= cur_level else maxi(0, learn_count)
	return true


func _apply_target_level() -> void:
	var vm := _target_session(false)
	if not vm:
		return
	var lvl := int(_level_spin.value) if _level_spin else 30
	var count := 0
	for id in vm.state.party:
		if _set_actor_level(vm, vm.state.actors[id], lvl):
			count += 1
	_sync_combat_actors(vm)
	var combat: Dictionary = vm.runtime().get("combat", {})
	for actor in combat.get("party", []):
		var key: String = app.stage._fighter_id("party", int(actor.slot))
		app.stage._battle_hp[key] = int(actor.hp)
		app.stage._mp[key] = int(actor.mp)
		app.stage._down.erase(key)
	status.text = "已将 %d 名队员设为 %d 级。" % [count, lvl]
	app.token = ""
	app.stage.advance(0., 0.)
	app._refresh()


func _boost_stat(stat_key: String, amount: int) -> void:
	var vm := _target_session(false)
	if not vm:
		return
	var target_idx := _stat_target.selected if _stat_target else 0
	var ids: Array = []
	if target_idx <= 0:
		ids = vm.state.party.duplicate()
	elif target_idx - 1 < vm.state.party.size():
		ids = [vm.state.party[target_idx - 1]]
	for id in ids:
		var actor: Dictionary = vm.state.actors[id]
		actor[stat_key] = clampi(int(actor.get(stat_key, 0)) + amount, 0, 65535)
	_sync_combat_actors(vm)
	var label_name := str({"attack": "武术", "defense": "防御", "speed": "身法", "lingli": "灵力", "luck": "吉运"}.get(stat_key, stat_key))
	status.text = "%s +%d（已同步至 %d 人，可正常存档）。" % [label_name, amount, ids.size()]
	app.token = ""
	app.stage.advance(0., 0.)
	app._refresh()


func _modify(action: String) -> void:
	var allow_sb := action in ["lock", "heal", "magic", "goods"]
	var vm := _target_session(allow_sb and original.is_empty())
	if not vm:
		return
	var combat: Dictionary = vm.runtime().get("combat", {})
	var live_actors: Array = []
	for id in vm.state.party:
		live_actors.append(vm.state.actors[id])
	match action:
		"lock":
			_on_switch_toggled(lock.button_pressed, "lock_hp")
			return
		"heal":
			for actor in live_actors:
				actor.hp = actor.max_hp
				actor.mp = actor.max_mp
				actor.erase("joint_overflow")
			for actor in combat.get("party", []):
				actor.hp = actor.max_hp
				actor.mp = actor.max_mp
				actor.erase("joint_overflow")
				actor.status.clear()
				actor.modifiers.clear()
				var key: String = app.stage._fighter_id("party", actor.slot)
				app.stage._battle_hp[key] = actor.hp
				app.stage._mp[key] = actor.mp
				app.stage._down.erase(key)
				if app.stage._statuses.has(key):
					app.stage._statuses[key] = {}
			status.text = "全队气血和真气已补满，异常状态已清除。"
		"money_add":
			vm.state.currency = clampi(int(vm.state.currency) + 10000, 0, 9999999)
			status.text = "银两 +10000，当前：%d 两。" % int(vm.state.currency)
		"money_max":
			vm.state.currency = 99999
			status.text = "银两已设为 99999 两。"
		"level_up":
			var count := 0
			for id in vm.state.party:
				var next_lvl := int(vm.state.actors[id].get("level", 1)) + 1
				if _set_actor_level(vm, vm.state.actors[id], next_lvl):
					count += 1
			_sync_combat_actors(vm)
			for actor in combat.get("party", []):
				var key: String = app.stage._fighter_id("party", int(actor.slot))
				app.stage._battle_hp[key] = int(actor.hp)
				app.stage._mp[key] = int(actor.mp)
				app.stage._down.erase(key)
			status.text = "全队 %d 名队员已升 1 级。" % count
		"magic":
			var all_magics: Array = app.content.magics.keys()
			for actor in live_actors:
				actor["magic_ids"] = all_magics.duplicate()
				actor["learned_extra_magic_ids"] = all_magics.duplicate()
			_sync_combat_actors(vm)
			status.text = "全队已解锁 %d 种术法。" % app.content.magics.size()
		"goods":
			for id in app.content.goods:
				vm.state.inventory[id] = maxi(1, int(vm.state.inventory.get(id, 0)))
			if not combat.is_empty():
				combat.inventory = vm.state.inventory.duplicate()
			status.text = "背包现有 %d 种物品与装备。" % vm.state.inventory.size()
	app.token = ""
	app.stage.advance(0., 0.)
	app._refresh()


func _win() -> void:
	if not app.started or app.session.request().get("kind") != "battle":
		status.text = "请在战斗指令时使用。"
		return
	var vm := _target_session(false)
	if not vm:
		return
	var driver = vm._combat_driver()
	var result: Dictionary = driver.restore(vm.runtime().combat)
	if not result.ok:
		status.text = str(result.error)
		return
	for enemy in driver._state.enemies:
		driver._change(enemy, -int(enemy.hp), 0, "debug")
	driver._finish("won")
	_reset_ui()
	vm._accept_combat_result(driver._result())
	app.stage.advance(0., 0.)
	app._refresh()
	if visible:
		_toggle()


func _asset_page(page: Control) -> void:
	var row := _row(page)
	var names := []
	for gut in CHECKPOINTS:
		names.append("%s    %s" % [gut, app.content.maps[CHECKPOINTS[gut]].name])
	var checkpoints := _select(row, "剧情入口", names, 46)
	_button(row, "安全跳转", func():
		var gut: String = CHECKPOINTS.keys()[checkpoints.selected]
		if not _teleport(CHECKPOINTS[gut], WEATHER[weather.selected], gut):
			status.text = "无法进入该剧情。", 132, 46)
	page.add_child(HSeparator.new())
	row = _row(page)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	preview = TextureRect.new()
	preview.custom_minimum_size = Vector2(398, 300)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(preview)
	var sheets := FMJHeroAnim.sheet_names()
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FMJFlipbookFx.MANIFEST))
	var portraits: Array = app.stage.cast.portraits.roster.keys()
	var effects := []
	for id in fx:
		effects.append("%s    %s" % [id, fx[id].name])
	_asset_picker(left, "动作", sheets, func(i):
		var key: String = sheets[i]
		var entry: Dictionary = FMJHeroAnim._info[key]
		_show_sheet(FMJHeroAnim.BASE_DIR + entry.file, entry))
	_asset_picker(left, "特效", effects, func(i):
		var key: String = fx.keys()[i]
		_show_sheet("res://assets/hd2d/fx/anim_%s.png" % key, fx[key]))
	_asset_picker(left, "头像", portraits, func(i):
		atlas = null
		preview.texture = app.stage.cast.portraits.portrait(portraits[i])
		counter.text = portraits[i])
	row = _row(left)
	play = Button.new()
	row.add_child(play)
	play.custom_minimum_size = Vector2(120, 44)
	play.toggle_mode = true
	play.toggled.connect(func(active): play.text = "暂停" if active else "播放")
	play.button_pressed = true
	slow = _check(row, "0.25×")
	counter = _label(row, "选择动作、特效或头像")
	row = _row(left)
	_button(row, "上一格", _step.bind(-1), 120, 42)
	_button(row, "下一格", _step.bind(1), 120, 42)
	audio = AudioStreamPlayer.new()
	add_child(audio)
	var tracks := []
	for file in ResourceLoader.list_directory(AUDIO):
		if file.ends_with(".ogg"):
			tracks.append(file)
	tracks.sort()
	row = _row(page)
	var music := _select(row, "配乐", tracks, 44)
	_button(row, "播放", func():
		if music.selected >= 0:
			audio.stream = load(AUDIO + tracks[music.selected])
			audio.volume_db = app.sound._volume(app.sound.music_level)
			audio.play(), 110, 44)
	_button(row, "停止", _stop_music, 110, 44)
	tabs.tab_changed.connect(func(_idx): _stop_music())


func _asset_picker(parent: Control, caption: String, names: Array, display: Callable) -> void:
	var row := _row(parent)
	var picker := _select(row, caption, names, 44)
	picker.allow_reselect = true
	picker.item_selected.connect(display)
	_button(row, "预览", func():
		if picker.selected >= 0:
			display.call(picker.selected), 100, 44)


func _stop_music() -> void:
	if audio:
		audio.stop()
		audio.stream = null


func _show_sheet(path: String, entry: Dictionary) -> void:
	if not ResourceLoader.exists(path):
		status.text = "未找到资源  " + path.get_file()
		return
	atlas = AtlasTexture.new()
	atlas.atlas = load(path)
	atlas.filter_clip = true
	columns = int(entry.cols)
	frames = int(entry.frames)
	fps = float(entry.get("fps", 24))
	atlas.region = Rect2(0, 0, atlas.atlas.get_width() / columns, atlas.atlas.get_height() / int(entry.rows))
	preview.texture = atlas
	fraction = 0.
	_set_frame(0)


func _set_frame(index: int) -> void:
	frame = posmod(index, frames)
	var rect := atlas.region
	rect.position = Vector2(frame % columns, frame / columns) * rect.size
	atlas.region = rect
	counter.text = "%02d / %02d" % [frame + 1, frames]


func _step(direction: int) -> void:
	if atlas:
		play.button_pressed = false
		fraction = 0.
		_set_frame(frame + direction)


func _process(delta: float) -> void:
	if not atlas or tabs.current_tab != 2 or not play.button_pressed:
		return
	fraction += delta * fps * (.25 if slow.button_pressed else 1.)
	if fraction >= 1.:
		_set_frame(frame + floori(fraction))
		fraction = fmod(fraction, 1.)


func _parse_shot(arg: String) -> Dictionary:
	var is_fx := arg.begins_with(FX_SHOT)
	var battle := is_fx or arg.begins_with(BATTLE_SHOT)
	if not battle and not arg.begins_with(MAP_SHOT):
		return {}
	var spec := arg.trim_prefix(FX_SHOT if is_fx else (BATTLE_SHOT if battle else MAP_SHOT))
	var pattern := RegEx.new()
	if is_fx:
		pattern.compile("^([0-9]+:[0-9]+:[0-9]+):((?:3:3:)?[0-9]+(?:,(?:3:3:)?[0-9]+)*):([0-9]+):([0-9.]+):(.+[.]png)$")
		var fm := pattern.search(spec)
		if not fm or not app.content.maps.has(fm.get_string(1)):
			return {}
		var fids := _parse_enemies(fm.get_string(2))
		if fids.is_empty():
			return {}
		return {"id": fm.get_string(1), "weather": "", "enemies": fids,
			"fx_id": int(fm.get_string(3)), "fx_t": clampf(float(fm.get_string(4)), 0.0, 1.0),
			"path": fm.get_string(5)}
	var field := "(?:3:3:)?[0-9]+(?:,(?:3:3:)?[0-9]+)*" if battle else "[a-z]*"
	pattern.compile("^([0-9]+:[0-9]+:[0-9]+):(" + field + "):(.+[.]png)$")
	var parts := pattern.search(spec)
	if not parts or not app.content.maps.has(parts.get_string(1)):
		return {}
	var value := parts.get_string(2)
	var ids := _parse_enemies(value) if battle else []
	if (battle and ids.is_empty()) or (not battle and value not in WEATHER):
		return {}
	return {"id": parts.get_string(1), "weather": "" if battle else value,
		"enemies": ids, "path": parts.get_string(3)}


func _prepare_shot(shot: Dictionary) -> bool:
	var battle: bool = not shot.enemies.is_empty()
	if not _teleport(shot.id, shot.weather) or (battle and not _fight(shot.enemies, true)):
		return false
	app.hud.hide()
	app.notice.hide()
	app.overlay.hide()
	if is_instance_valid(app._place):
		app._place.hide()
	app.stage.self_modulate.a = 0.
	if battle:
		app.stage.advance(.5, 0.)
	return true


func _capture(arg: String) -> void:
	var shot := _parse_shot(arg)
	if shot.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Expected a valid debug shot and a graphical display")
		get_tree().quit(1)
		return
	set_process_input(false)
	app.process_mode = Node.PROCESS_MODE_DISABLED
	if not _prepare_shot(shot):
		push_error("Unable to prepare debug shot")
		get_tree().quit(1)
		return
	for i in (4 if shot.enemies.is_empty() else 6):
		app.stage.advance(1. / 60., 0.)
		if shot.has("fx_id"):
			var stage = app.stage
			var eye: Basis = stage.arena.camera.global_transform.basis
			var origin: Vector3 = stage._spots.get("party:0", Vector3(-2.72, 0.0, 0.0))
			var tpos: Vector3 = stage._spots.get("enemies:0", Vector3(2.72, 0.0, 0.0))
			var kind := "seal" if shot.fx_id in [1, 4, 5, 13, 14, 15, 16, 47, 50, 53, 54, 202, 203] else ("blade" if shot.fx_id in [2, 3, 10, 12, 17, 18, 21, 22, 55, 56, 201, 240, 241] else ("thunder" if shot.fx_id in [28, 242, 243] else "fire"))
			var target_list: Array = []
			for slot_i in shot.enemies.size():
				var tid := "enemies:%d" % slot_i
				if stage._spots.has(tid):
					target_list.append(stage._spots[tid])
			if target_list.is_empty():
				target_list = [tpos]
			stage.fx.begin(eye)
			stage.fx.action(kind, origin, target_list, float(shot.fx_t), "magic", int(shot.fx_id))
			stage.fx.finish()
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	if not picture or picture.is_empty() or picture.save_png(shot.path) != OK:
		push_error("Unable to save debug shot: " + shot.path)
		get_tree().quit(1)
		return
	print("FMJ_DEBUG_SHOT ", shot.path)
	get_tree().quit(0)


func _proj_height_px(stage, id: String) -> float:
	if not stage.fighters.has(id):
		return 0.0
	var actor = stage.fighters[id]
	var k_art: String = actor.art_key if (not actor.art_key.is_empty() and stage._art.has(actor.art_key)) else actor.frame_key
	var used: Rect2i = stage._art.get(k_art, Rect2i(0, 0, 128, 128))
	var cam: Camera3D = stage.arena.camera
	var foot := cam.unproject_position(actor.position)
	var top := cam.unproject_position(actor.position + cam.basis.y * float(used.size.y) * actor.body.pixel_size)
	return absf(foot.y - top.y)


func _capture_scale_audit(out_dir: String) -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Scale audit capture requires graphical display")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	set_process_input(false)
	app.process_mode = Node.PROCESS_MODE_DISABLED
	var report := []
	var test_enemies := [[15, "15"], [12, "12"], [24, "22"], [29, "35"], [46, "60"]]
	for pair in test_enemies:
		var eidx: int = pair[0]
		var actor_id_str: String = pair[1]
		if not _teleport("2:1:1", "") or not _fight([actor_id_str], true):
			push_error("Failed to start battle for enemy_%d" % eidx)
			get_tree().quit(1)
			return
		app.hud.hide(); app.notice.hide(); app.overlay.hide()
		if is_instance_valid(app._place): app._place.hide()
		app.stage.self_modulate.a = 0.
		app.stage.advance(0.6, 0.)
		await RenderingServer.frame_post_draw
		var stage = app.stage
		var eid := "enemies:0"
		var samples := []
		var stages := [["idle", 0.0, false], ["atk_start", 0.08, true], ["atk_peak", 0.25, true], ["return", 0.72, true]]
		for st_info in stages:
			var label: String = st_info[0]
			var age: float = st_info[1]
			var attacking: bool = st_info[2]
			if attacking:
				stage._active_action = {"action": {"side": "enemies", "actor": 0, "command": "attack", "target": 0, "resource_id": ""}, "events": [], "round": 1, "applied": false, "sounded": true, "animation": 0}
				stage._action_age = age
			else:
				stage._active_action = {}
				stage._action_age = 0.0
			stage._perform(app.session.runtime().combat)
			await RenderingServer.frame_post_draw
			var h_px := _proj_height_px(stage, eid)
			samples.append({"phase": label, "age": age, "proj_h_px": snappedf(h_px, 0.1), "art_key": str(stage.fighters[eid].art_key if not stage.fighters[eid].art_key.is_empty() else stage.fighters[eid].frame_key)})
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/enemy_%d_%s.png" % [out_dir, eidx, label])
		var base_h: float = samples[0].proj_h_px
		var max_r := 0.0
		var min_r := 999.0
		for s in samples:
			var r := float(s.proj_h_px) / maxf(1.0, base_h)
			max_r = maxf(max_r, r); min_r = minf(min_r, r)
		report.append({"actor": "enemy_%d" % eidx, "min_ratio": snappedf(min_r, 0.001), "max_ratio": snappedf(max_r, 0.001), "samples": samples})
		print("SCALE_E enemy_%d proj_h_ratio=[%.3fx..%.3fx]" % [eidx, min_r, max_r])

	if not _teleport("2:1:1", "") or not _fight(["11"], true):
		get_tree().quit(1); return
	app.hud.hide(); app.notice.hide(); app.overlay.hide()
	if is_instance_valid(app._place): app._place.hide()
	app.stage.self_modulate.a = 0.
	app.stage.advance(0.6, 0.)
	await RenderingServer.frame_post_draw
	var stage = app.stage
	var pid := "party:0"
	stage._active_action = {}; stage._action_age = 0.0
	stage._perform(app.session.runtime().combat)
	await RenderingServer.frame_post_draw
	var hero_idle_h := _proj_height_px(stage, pid)
	var hero_cases := [
		["melee", {"side": "party", "actor": 0, "command": "attack", "target": 0, "resource_id": ""}, [0.12, 0.36, 0.50, 0.72]],
		["feijian", {"side": "party", "actor": 0, "command": "magic", "target": 0, "resource_id": "4:1:1"}, [0.15, 0.55, 1.05]],
		["item", {"side": "party", "actor": 0, "command": "item", "target": 0, "resource_id": "6:9:1"}, [0.12, 0.28, 0.50]],
		["coop", {"side": "party", "actor": 0, "command": "coop", "target": 0, "resource_id": "", "magic_id": ""}, [0.20, 0.65, 1.10]],
	]
	for hc in hero_cases:
		var cname: String = hc[0]
		var act: Dictionary = hc[1]
		var ages: Array = hc[2]
		var hs := []
		for age_v in ages:
			stage._active_action = {"action": act, "events": [], "round": 1, "applied": false, "sounded": true, "animation": 2 if cname == "feijian" else 0}
			stage._action_age = float(age_v)
			stage._perform(app.session.runtime().combat)
			await RenderingServer.frame_post_draw
			var h_px := _proj_height_px(stage, pid)
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/hero_%s_%.2f.png" % [out_dir, cname, float(age_v)])
			hs.append({"age": age_v, "proj_h_px": snappedf(h_px, 0.1), "ratio": snappedf(h_px / maxf(1.0, hero_idle_h), 0.001), "art_key": str(stage.fighters[pid].art_key)})
		var min_r := 999.0; var max_r := 0.0
		for s in hs: min_r = minf(min_r, s.ratio); max_r = maxf(max_r, s.ratio)
		report.append({"actor": "hero_" + cname, "idle_px": snappedf(hero_idle_h, 0.1), "min_ratio": snappedf(min_r, 0.001), "max_ratio": snappedf(max_r, 0.001), "samples": hs})
		print("SCALE_H hero_%s proj_h_ratio=[%.3fx..%.3fx]" % [cname, min_r, max_r])

	var f := FileAccess.open(out_dir + "/screen_proj_report.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("FMJ_SCALE_CAPTURE_DONE")
	get_tree().quit(0)
