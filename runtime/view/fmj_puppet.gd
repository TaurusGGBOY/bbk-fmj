class_name FMJPuppet
extends Node3D
## Sprite origin is the contact point. Breathing and walking never move the grid.
var body := Sprite3D.new()
var weapon_sprite: Sprite3D
var outline := Sprite3D.new()
var rim := ShaderMaterial.new()
var shadow: MeshInstance3D
var hint: Label3D
var lamp: OmniLight3D
var model: MeshInstance3D
var resource := ""
var frame_key := ""
var art_key := ""
var cell := Vector2.ZERO
var facing := 2
const PLAYER_WALK_SPEED := 7.45
const NPC_WALK_SPEED := 2.02
var stride := 0.
var contact := 1.
var nod := 1.
const Figure = preload("res://view/fmj_figure.gd")
var figure: Figure
# Only presentation consumes this route. A held key can advance the VM several
# NPC tiles in the time it takes a villager to walk one.
var _route: Array[Vector2] = []
var _last_target := Vector2.INF
var travel_facing := -1
var _distance_in_run := 0.
var _frame_delta := 0.
var _walk_grace := 0.
var _halo: Sprite3D


func patrol_step(origin: Vector2, target: Vector2) -> void:
	# Preserve turns even when an idle tick and a player command share one frame.
	if _last_target != origin and cell != origin:
		_route.append(origin)
	_route.append(target)
	_last_target = target


func travel(
	target: Vector2,
	delta: float,
	scripted: bool,
	base_speed := PLAYER_WALK_SPEED,
	grace := 0.075
) -> bool:
	_frame_delta = delta
	travel_facing = -1
	var length := 0.
	var player := base_speed == PLAYER_WALK_SPEED
	if player and (scripted or cell.distance_to(target) > 1.35):
		# MOVE already supplies a sub-tile position along its own timed path.
		length = cell.distance_to(target)
		cell = target
		_route.clear()
		_last_target = cell
		if length > 1.35:
			_walk_grace = 0.
			length = 0.
	else:
		if target != _last_target:
			_last_target = target
			if player or scripted:
				_route.clear()
			if cell != target or not _route.is_empty():
				_route.append(target)
		# Scripted MOVE provides its own 0.12 s per tile trajectory. Bound the
		# handoff from patrol as well, even if the VM is already several cells ahead.
		var budget := minf(delta, .12) / .12 if scripted else minf(delta, .1 if player else .08) * base_speed
		if player and not _route.is_empty():
			# Ease just the first and last few centimetres. No per-tile pulsing.
			if _distance_in_run < .12 and budget < .18:
				budget *= lerpf(.82, 1., smoothstep(0., .12, _distance_in_run))
			if not Input.is_anything_pressed() and cell.distance_to(target) < .18 and budget < .12:
				budget *= .88
		while budget > 0. and not _route.is_empty():
			var diff := _route[0] - cell
			var remaining := diff.length()
			if remaining > .00001:
				travel_facing = (1 if diff.x > 0 else 3) if absf(diff.x) > absf(diff.y) else (2 if diff.y > 0 else 0)
			var advance := minf(budget, remaining)
			cell = cell.move_toward(_route[0], advance)
			length += advance
			budget -= advance
			if remaining > advance:
				break
			cell = _route.pop_front()
	contact += delta
	nod += delta
	if length < .00001:
		_walk_grace = maxf(0., _walk_grace - delta)
		if _walk_grace == 0.:
			_distance_in_run = 0.
		return _walk_grace > 0.
	_walk_grace = grace
	_distance_in_run += length
	var old := floori(stride)
	stride += length
	if floori(stride + .0001) > old:
		stride = snappedf(stride, .0001)
		contact = 0.
	return true


var bearing := 0.
var turn := 0.
var turn_direction := 0.
var swing := 0.
var _started := false
var _drive := 0.


func orient(walking: bool) -> int:
	var goal := facing*PI*.5
	if not _started:
		bearing = goal
		_started = true
	turn_direction = signf(angle_difference(bearing,goal))
	bearing = rotate_toward(bearing,goal,_frame_delta*12.)
	var nearest := roundi(bearing/(PI*.5))
	turn = angle_difference(nearest*PI*.5,bearing)
	_drive = move_toward(_drive,1. if walking else 0.,_frame_delta*(13. if walking else 8.))
	# Travel is in map cells. At 7.45 cells/s, one footfall every two cells
	# gives a steady running cadence. Slower villagers take one step per cell.
	var step_length := 2. if resource.begins_with("3:1:") else 1.
	swing = _drive * sin(stride * PI / step_length)
	return posmod(nearest,4)


func equip() -> void:
	if not figure:
		figure = Figure.new()
		add_child(figure)
		body.hide()


func lift(height: float, strength := 1., width := 1.) -> void:
	var radius := width * (1. - .55 * height)
	shadow.scale = Vector3(radius, 1., radius)
	shadow.material_override.albedo_color.a = clampf(strength * (1. - height * 1.45), 0., 1.)


func _init() -> void:
	rim.shader = preload("res://view/outline.gdshader")
	rim.render_priority = 6
	for sprite in [body, outline]:
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sprite)
	outline.material_override = rim
	shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(.98, .44)
	shadow.mesh = plane
	shadow.position.y = .018
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spot := GradientTexture2D.new()
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(.5, .5)
	spot.fill_to = Vector2(1., .5)
	spot.gradient = Gradient.new()
	spot.gradient.colors = PackedColorArray([Color(.03, .025, .04, .64), Color(.03, .025, .04, 0.)])
	var shade := StandardMaterial3D.new()
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture = spot
	shadow.material_override = shade
	add_child(shadow)


func set_frame(frame: Texture2D, axes: Basis, unit: float, offset_x := 0.) -> void:
	if frame != body.texture or body.pixel_size != unit:
		rim.set_shader_parameter("actor", frame)
		var foot_trim := maxf(1., roundf(float(frame.get_width()) / 32.))
		for sprite in [body, outline]:
			sprite.texture = frame
			sprite.pixel_size = unit
			sprite.offset = Vector2(offset_x, frame.get_height() * .5 - foot_trim)
	body.basis = axes
	outline.basis = axes


func hide_layered_weapon() -> void:
	if weapon_sprite:
		weapon_sprite.hide()
		weapon_sprite.texture = null


func set_layered_weapon(
	tex: Texture2D, pivot_px: Vector2, cell_size: Vector2, pixel_size: float,
	angle_deg: float, scale_f: float, z_order: String, show_weapon: bool
) -> void:
	if not show_weapon or tex == null:
		hide_layered_weapon()
		return
	if not weapon_sprite:
		weapon_sprite = Sprite3D.new()
		weapon_sprite.name = "Weapon"
		weapon_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		weapon_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		weapon_sprite.shaded = false
		add_child(weapon_sprite)
	weapon_sprite.texture = tex
	weapon_sprite.alpha_cut = body.alpha_cut
	weapon_sprite.modulate = body.modulate
	# Keep the grip at the sprite origin. Sheet Y and clockwise angles point down.
	var center := tex.get_size() * .5
	weapon_sprite.offset = (center - FMJHeroAnim.weapon_grip()) * Vector2(1, -1)
	weapon_sprite.pixel_size = pixel_size * scale_f
	var depth := .25 if z_order == "front" else -.25
	var point := Vector3(pivot_px.x, cell_size.y - pivot_px.y, depth)
	# The visible HD quad uses bottom-left texels. Its transform includes the
	# perspective-preserving push toward the camera during melee contact.
	var plane: Transform3D
	if figure:
		plane = figure.transform * figure.relief.transform
	else:
		plane = body.transform.scaled_local(Vector3.ONE * pixel_size)
		point += Vector3(body.offset.x - cell_size.x*.5, body.offset.y - cell_size.y*.5, 0)
	weapon_sprite.transform = Transform3D(
		(plane.basis / pixel_size) * Basis(Vector3.BACK, -deg_to_rad(angle_deg)), plane * point
	)
	weapon_sprite.show()


func pose(axes: Basis, time: float, walking: bool, prompt: bool) -> void:
	var hero := resource.begins_with("3:1:")
	var pulse := sin(time * (3.15 if hero else 2.42) + get_index())
	var tip := sin(minf(nod*3.,1.)*PI)
	body.basis = axes
	body.position = Vector3.ZERO
	outline.transform = body.transform
	if figure:
		figure.walk(turn,swing if walking or _drive>0. else 0.,pulse,tip)
	lift(0.)
	if prompt and not hint:
		hint = Label3D.new()
		hint.text = "◆"
		hint.font = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
		hint.font_size = 48
		hint.pixel_size = .0048
		hint.outline_size = 12
		hint.outline_modulate = Color("202023")
		hint.modulate = Color("ffe7a0")
		add_child(hint)
		_halo = Sprite3D.new()
		_halo.texture = shadow.material_override.albedo_texture
		_halo.pixel_size = .008
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.material_override = ShaderMaterial.new()
		_halo.material_override.shader = preload("res://view/fmj_glint.gdshader")
		hint.add_child(_halo)
	if hint:
		hint.visible = prompt
		hint.basis = axes.rotated(axes.z, .11 * pulse)
		_halo.scale = Vector3.ONE * (1. + .15 * pulse)
		hint.position = axes.y * (body.texture.get_height() * body.pixel_size + .15 + .028 * pulse)


func prop(axes: Basis, index: int, step: int, time: float) -> void:
	var flat := index in [11, 14, 27]
	outline.visible = false
	shadow.visible = not flat and index not in [1, 2, 3, 12, 13, 25, 26]
	if model:
		model.visible = step == 0
		body.visible = not model.visible
	if flat:
		body.basis = Basis(Vector3.RIGHT, -PI / 2.)
		if index == 27:
			body.rotate_y(-time * 1.7)
		body.offset = Vector2.ZERO
		body.position.y = .04
	elif index == 7:
		if not lamp:
			lamp = OmniLight3D.new()
			lamp.position = Vector3(0, 1.1, .18)
			lamp.light_color = Color("ffa751")
			lamp.omni_range = 3.
			add_child(lamp)
		lamp.light_energy = 0. if step == 0 else 2.2 + .25 * sin(time * 14.)
	else:
		body.basis = axes
