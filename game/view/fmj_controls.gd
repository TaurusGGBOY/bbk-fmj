extends Node
## Input boundary is above the page-local handlers. A held action must be
## released before the next page can use the same switch.
@onready var app = get_parent()
var held := {}
var pointer_page := -1
var block_release := false
var gesture_page := -1
var last_tap := Vector2(-999,-999)
var last_time := -1000
var clock := 0.
var refused := -1
var analog := Vector2.ZERO
var direction := Vector2i.ZERO
var repeat := 0.
var mouse_position := Vector2(-999,-999)
var motion_at := -1000


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		held.clear()
		analog = Vector2.ZERO
		direction = Vector2i.ZERO
		block_release = false


func _can_move() -> bool:
	return app.started and not app.menu_open and app.session.ready() and not app._quit_panel and not app.stage.presentation_busy()


func _process(delta: float) -> void:
	if not _can_move():
		direction = Vector2i.ZERO
		return
	if direction != Vector2i.ZERO:
		repeat -= delta
		if repeat <= 0. and app.pending_move == Vector2i.ZERO:
			app.pending_move = direction
			repeat = .145


func _walk(value: Vector2i) -> void:
	if direction == value:
		return
	direction = value
	if direction:
		app.pending_move = direction
		repeat = .27


func _input(event: InputEvent) -> void:
	if _eat(event):
		get_viewport().set_input_as_handled()


func _device(pad: bool) -> void:
	if app.using_pad == pad:
		return
	app.using_pad = pad
	app._sync_hints()


func _eat(e: InputEvent) -> bool:
	if app._closing:
		return true
	var now := int(clock * 1000.)
	if e is InputEventMouseMotion:
		if mouse_position.distance_to(e.position) > .5:
			mouse_position = e.position
			motion_at = now
		return false
	if e is InputEventScreenTouch:
		if not app.touch.visible and not app._quit_panel:
			app.touch.visible = true
			app.touch.enabled = true
			app._sync_hints()
		if e.pressed:
			if now - last_time < 300 and e.position.distance_to(last_tap) < 18 and gesture_page != app._ui_epoch:
				refused = e.index
				return true
			last_tap = e.position
			last_time = now
			gesture_page = app._ui_epoch
		elif refused == e.index:
			refused = -1
			return true
		return false
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if e.pressed:
				_device(false)
				# Keep intentional equipment double clicks and map zoom, but
				# never activate a target uncovered by the previous click.
				block_release = e.double_click and (pointer_page != app._ui_epoch or not (
					app.overlay.has_node("MapBrowser") or app.overlay.has_node("InventoryBrowser")))
				pointer_page = app._ui_epoch
				if block_release:
					return true
			elif block_release:
				block_release = false
				return true
			if e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				return _route(KEY_ESCAPE,e)
		return false
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return false
	if e is InputEventJoypadMotion:
		if e.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			return false
		if absf(e.axis_value) > .6:
			_device(true)
		if _can_move():
			analog[e.axis] = e.axis_value
			if analog.length() < .35:
				_walk(Vector2i.ZERO)
			elif analog.length() >= .65:
				_walk(Vector2i(signf(analog.x),0) if absf(analog.x) > absf(analog.y) else Vector2i(0,signf(analog.y)))
			return true
		return _route(KEY_NONE,e)
	var joy := e is InputEventJoypadButton
	var id: int = (100000+e.button_index) if joy else (e.keycode if e.keycode else e.physical_keycode)
	if not e.pressed:
		held.erase(id)
		if joy and e.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN]:
			direction = Vector2i.ZERO
		return false
	_device(joy)
	var key: Key = app._battle_key(e)
	if joy:
		match e.button_index:
			JOY_BUTTON_START: key = KEY_ESCAPE
			JOY_BUTTON_Y when _can_move(): key = KEY_B
			JOY_BUTTON_X when _can_move(): key = KEY_M
		if _can_move() and key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			_walk({KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN}[key])
			return true
	if key in [KEY_ENTER,KEY_ESCAPE,KEY_F5,KEY_F9,KEY_M,KEY_B,KEY_T]:
		if held.has(id) or (not joy and e.echo):
			return true
		held[id] = true
	if joy and _can_move() and key in [KEY_ENTER,KEY_ESCAPE,KEY_M,KEY_B]:
		app.touch._key(key)
		return true
	return _route(key,e)


func _route(key: Key, e: InputEvent) -> bool:
	var overlay: Control = app.overlay
	var modal: Control = app._quit_panel
	if not modal:
		for name in ["SaveConfirm","ImportConfirm","Discard","RestartConfirm","LossConfirm"]:
			if overlay.has_node(name):
				modal = overlay.get_node(name)
				break
	if modal:
		if key == KEY_NONE and e is InputEventJoypadMotion:
			key = app._battle_key(e)
		if key == KEY_ESCAPE:
			var back := modal.get_node_or_null("Cancel") as Button
			if back:
				back.pressed.emit()
			else:
				for child in modal.get_children():
					if child is Button:
						child.pressed.emit()
						break
		else:
			group(modal,key)
		return true
	var settings := overlay.get_node_or_null("SoundSettings")
	if settings:
		if e is InputEventJoypadMotion:
			key = app._battle_key(e)
		if key == KEY_ESCAPE:
			settings.get_node("Back").pressed.emit()
		else:
			mixer(settings,key)
		return true
	if overlay.has_node("NewGame"):
		if e is InputEventJoypadMotion:
			key = app._battle_key(e)
		if key == KEY_ESCAPE:
			app._ask_quit()
			return true
		return group(overlay,key)
	if overlay.has_node("SaveBrowser") and not app.started:
		return app.pages.route_input(e)
	for name in ["Decision","GameOver","BattleResult","Reward","Fault"]:
		if overlay.has_node(name):
			if e is InputEventJoypadMotion:
				key = app._battle_key(e)
			if key == KEY_ESCAPE and name == "Decision" and app.session.request().has("variable"):
				app._respond({"choice":-1})
				return true
			if name == "BattleResult" and key in [KEY_PAGEUP,KEY_PAGEDOWN,KEY_Q,KEY_R]:
				overlay.get_node(name).turn(1 if key in [KEY_PAGEDOWN,KEY_R] else -1)
				return true
			if name == "Fault" and key == KEY_ESCAPE:
				app._ask_quit()
				return true
			return group(overlay.get_node(name),key)
	if app.started and not app.menu_open and not app.stage.presentation_busy() and key == KEY_ENTER:
		if overlay.has_node("Dialogue"):
			app._next_line()
			return true
		if app.session.request().get("kind","") == "prologue":
			app._respond()
			return true
	return false


func group(panel: Control, key: Key) -> bool:
	if key not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_TAB,KEY_ENTER]:
		return false
	var rows: Array[Button] = []
	for child in panel.get_children():
		if child is Button and child.visible and not child.disabled and child.focus_mode != Control.FOCUS_NONE:
			rows.append(child)
	if rows.is_empty():
		return false
	var index := rows.find(get_viewport().gui_get_focus_owner())
	if index < 0:
		rows[0].grab_focus()
	elif key == KEY_ENTER:
		rows[index].pressed.emit()
	else:
		var step := -1 if key in [KEY_LEFT,KEY_UP] else 1
		rows[posmod(index+step,rows.size())].grab_focus()
	return true


func mixer(p: Control, key: Key) -> void:
	var controls: Array = p.get_meta("rows")
	var focus := get_viewport().gui_get_focus_owner()
	var index := controls.find(focus)
	if index < 0:
		controls[0].grab_focus()
	elif key in [KEY_LEFT,KEY_RIGHT]:
		if index < 2:
			controls[1-index].grab_focus()
		elif focus is HSlider:
			focus.value += focus.step * (-1 if key == KEY_LEFT else 1)
	elif key in [KEY_UP,KEY_DOWN,KEY_TAB]:
		var delta := -1 if key == KEY_UP else 1
		var next := posmod(index + delta, controls.size())
		if index < 2:
			next = controls.size()-1 if delta == -1 else 2
		elif next < 2:
			next = 0 if app.sound.music_enabled else 1
		controls[next].grab_focus()
	elif key == KEY_ENTER and focus is Button:
		focus.pressed.emit()
