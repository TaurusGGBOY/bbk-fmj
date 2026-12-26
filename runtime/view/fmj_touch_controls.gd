extends Control
## One pointer owns a gesture. ChapterApp remains the only command dispatcher.
const FACE = preload("res://fonts/WenKai.ttf")
const HINT := Color("d0dbea")
const PAPER := Color("fffaef")
const INK := Color("10172cce")
const PAD := 130.
const TOGGLE := -1
const READ := -2
const STICK := -3
const IDLE := -4
const TARGET := -5
var _enemy := -1
const ACTIONS := {
	KEY_E: ["交互", Vector2.ZERO, 68.],
	KEY_B: ["行囊", Vector2(-125, 30), 43.],
	KEY_M: ["地图", Vector2(-127, -70), 43.],
	KEY_ESCAPE: ["菜单", Vector2(-53, -143), 43.],
	KEY_F5: ["快存", Vector2(48, -139), 43.],
	KEY_T: ["天色", Vector2(-221, -13), 43.]
}
const DIRECTIONS := [KEY_RIGHT, KEY_DOWN, KEY_LEFT, KEY_UP]
var app
var enabled := false
var exploring := false
var compass := Vector2.ZERO
var primary := Vector2.ZERO
var toggle := Rect2()
var safe := Vector4.ZERO
var pointer := -1
var action := IDLE
var direction := 0
var repeating := false
var _delay := 0.
var _outside := false
var _read_token := ""
var _start := Vector2.ZERO


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	enabled = (
		"--touch-ui" in OS.get_cmdline_user_args()
		or "--touch-ui" in OS.get_cmdline_args()
		or DisplayServer.is_touchscreen_available()
	)
	if OS.has_feature("web"):
		enabled = (
			enabled
			or bool(
				(
					JavaScriptBridge
					. eval(
						"""navigator.maxTouchPoints > 0 ||
			matchMedia('(pointer: coarse)').matches || /Android|iPhone|iPad|Mobile/i.test(navigator.userAgent)"""
					)
				)
			)
		)


func layout(extent: Vector2, factor: float) -> void:
	cancel()
	factor *= clampf(extent.y / extent.x, 1., 1.32)
	scale = Vector2.ONE * factor
	size = extent / factor
	if OS.has_feature("web"):
		var margins = (
			JavaScriptBridge
			. eval(
				"""(() => {
			const s = getComputedStyle(document.documentElement);
			return ['left','top','right','bottom'].map(k =>
				(parseFloat(s.getPropertyValue('--safe-'+k)) || 0) / innerWidth).join(',');
		})()"""
			)
		)
		if margins is String:
			var m: PackedFloat32Array = margins.split_floats(",")
			if m.size() == 4:
				safe = Vector4(m[0], m[1], m[2], m[3]) * size.x
	compass = Vector2(178 + safe.x, size.y - 167 - safe.w)
	primary = Vector2(size.x - 125 - safe.z, size.y - 113 - safe.w)
	toggle = Rect2(size.x - 134 - safe.z, 23 + safe.y, 108, 56)
	queue_redraw()


func _can_walk() -> bool:
	return (
		app.started
		and not app._closing and not app._quit_panel
		and not app.menu_open
		and app.session.ready()
		and not app.stage.presentation_busy()
	)


func _process(delta: float) -> void:
	_delay -= delta
	var playing := _can_walk()
	if playing != exploring or (playing and _outside != app._outdoors()):
		exploring = playing
		_outside = playing and app._outdoors()
		if action != READ:
			cancel()
		queue_redraw()
	if (
		playing
		and action == STICK
		and direction
		and _delay <= 0.
		and app.pending_move == Vector2i.ZERO
	):
		repeating = true
		_delay = .15
		_key(direction)


func cancel() -> void:
	if action == IDLE:
		return
	if repeating:
		app.pending_move = Vector2i.ZERO
	repeating = false
	action = IDLE
	pointer = -1
	direction = 0
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel()


func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = code
	e.physical_keycode = code
	app._unhandled_key_input(e)


func _hit(point: Vector2) -> int:
	if toggle.grow(8).has_point(point):
		return TOGGLE
	if not enabled:
		return IDLE
	if point.distance_to(compass) <= PAD + 14.:
		return STICK
	for code in ACTIONS:
		if code == KEY_T and not app._outdoors():
			continue
		var spec: Array = ACTIONS[code]
		if point.distance_to(primary + spec[1]) < spec[2] + 5.:
			return code
	return IDLE


func _steer(point: Vector2) -> void:
	var v := point - compass
	var next: int = 0 if v.length() < 22. else DIRECTIONS[posmod(roundi(v.angle() / (PI * .5)), 4)]
	if direction != next:
		direction = next
		_delay = .22
		repeating = false
		if direction:
			_key(direction)
		else:
			app.pending_move = Vector2i.ZERO
		queue_redraw()


# Target silhouettes are in viewport coordinates, not the compass layout.
# Never intercept the command panel, a modal, a dead target or a moving unit.
func _pick_enemy(at: Vector2) -> int:
	var commands := app.overlay.get_node_or_null("BattleCommands") as Control
	if not commands or app.menu_open or app.stage.presentation_busy() or not app.stage.arena:
		return -1
	if commands.get_global_rect().has_point(at):
		return -1
	var nearest := -1
	var distance := 75.
	for i in app.session.combat_actions().get("enemy_targets", []):
		var actor = app.stage.fighters.get("enemies:%d" % i)
		if not actor:
			continue
		var foot: Vector2 = app.stage.arena.camera.unproject_position(actor.position)
		var offset: Vector2 = (at - foot) / app.stage.scale + Vector2(0, 40)
		offset.x *= 1.28
		if offset.length() < distance:
			nearest = i
			distance = offset.length()
	return nearest


func _input(event: InputEvent) -> void:
	if not visible or not app.started or app._closing or app._quit_panel:
		return
	var id := -2
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		id = event.index
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
	elif not event is InputEventMouseMotion or action == IDLE:
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var p := make_canvas_position_local(event.position)
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if pointer == id and action != IDLE:
			if action == STICK and _can_walk():
				_steer(p)
			get_viewport().set_input_as_handled()
		return
	if event.pressed:
		if action != IDLE:
			get_viewport().set_input_as_handled()
			return
		if _can_walk():
			action = _hit(p)
		elif (
			not app.menu_open
			and not app.stage.presentation_busy()
			and app.session.request().get("kind", "") in ["dialogue", "prologue"]
		):
			action = READ
			_read_token = app.session.request().token
		elif app.overlay.has_node("BattleCommands"):
			_enemy = _pick_enemy(event.position)
			if _enemy >= 0:
				action = TARGET
		if action == IDLE:
			return
		pointer = id
		_start = p
		if action == STICK:
			_steer(p)
		queue_redraw()
	elif id == pointer and action != IDLE:
		var code := action
		cancel()
		if event.canceled and code == STICK:
			app.pending_move = Vector2i.ZERO
		if not event.canceled:
			if code == TARGET:
				if _enemy == _pick_enemy(event.position):
					app._target(_enemy)
			elif code == READ:
				if (
					not app.menu_open
					and app.session.request().get("token", "") == _read_token
					and p.distance_to(_start) < 40
				):
					_key(KEY_SPACE)
			elif code != STICK and _can_walk() and code == _hit(p):
				if code == TOGGLE:
					enabled = not enabled
					app._sync_hints()
					queue_redraw()
				else:
					_key(code)
	else:
		return
	get_viewport().set_input_as_handled()


func _caption(at: Vector2, title: String, pixels: int, color: Color) -> void:
	var half := FACE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * .5
	draw_string(
		FACE,
		at + Vector2(-half, (FACE.get_ascent(pixels) - FACE.get_descent(pixels)) * .5),
		title,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		pixels,
		color
	)


func _draw() -> void:
	if not exploring:
		return
	var midpoint := toggle.get_center()
	draw_rect(toggle,INK)
	_caption(midpoint, "收起触控" if enabled else "打开触控", 19 if action == TOGGLE else 21,PAPER)
	if not enabled:
		return
	draw_circle(compass,PAD, Color("12172b6f"),true,-1,true)
	for i in 4:
		var a := i * PI * .5
		var v := Vector2.from_angle(a)
		var t := v.orthogonal()
		var down: bool = direction == DIRECTIONS[i]
		if down:
			draw_arc(compass, 80, a - .68, a + .68, 28, Color("728ea49c"), 72, true)
		var tip := compass + v * (107. if down else 98.)
		var path := PackedVector2Array([tip - v * 19 + t * 21,tip,tip-v*19-t*21])
		draw_polyline(path,Color("101321aa"),7,true)
		draw_polyline(path,PAPER if down else HINT,4,true)
	var knob := compass
	if direction:
		knob += Vector2.from_angle(DIRECTIONS.find(direction) * PI * .5) * 34.
	draw_circle(knob, 29., Color("fff8edee") if direction else Color("fff8eda0"),true,-1,true)
	for key in ACTIONS:
		if key == KEY_T and not _outside:
			continue
		var spec: Array = ACTIONS[key]
		var at: Vector2 = primary + spec[1]
		var down: bool = key == action
		var r: float = spec[2] * (.91 if down else 1.)
		if key == KEY_E:
			draw_circle(at, r, Color("482636ea") if down else Color("253655eb"),true,-1,true)
			draw_arc(at, r-7, -.6, .95, 22,Color("a3dfe9"),4,true)
		else:
			draw_circle(at,r*.91,Color("632f37eb") if down else INK,true,-1,true)
		_caption(at,spec[0],31 if key == KEY_E else 23,PAPER)
