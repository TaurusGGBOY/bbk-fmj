extends "res://view/fmj_battle_view.gd"
var _debug_pbr := false
var _godrays_enabled := true
var _intro := true
var _overlay_dirty := false
var _fade := 0.
var _curtain := 0.
var _stones: Array[MeshInstance3D] = []


func _redraw_effects(active: bool) -> void:
	# Clear the last painted frame once when the effect finishes.
	if active or _overlay_dirty:
		queue_redraw()
	_overlay_dirty = active


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_process(false)


func configure(content: ChapterContent) -> void:
	cast = Cast.new(Cast.Catalog.new(content.data), content.actors)
	atlas = cast.catalog.artwork
	atlas_loaded = true
	_show_map("2:1:1")
	field.landscape(0.)
	# The alpha-to-coverage inlay shared by the two floor designs otherwise
	# compiles its first shader on the step into the hall. Prepare the material
	# alongside the title scenery without drawing a second map or touching the VM.
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		field.builder._material("Inlay_taiji_floor").get_rid()


func _show_map(id: String, reset := false, weather := "") -> void:
	if previous_map == id and not reset:
		return
	_leave()
	_stones.clear()
	if field:
		field.free()
	field = Field.new()
	add_child(field)
	if not field.setup(cast, id, weather):
		push_error("MAP %s %s" % [id, cast.catalog.errors])
		return
	field.builder.set_debug_pbr(_debug_pbr)
	set_debug_godrays(_godrays_enabled)
	previous_map = id


func set_debug_godrays(enabled: bool) -> void:
	_godrays_enabled = enabled
	for world in [field, arena]:
		if world and world.godrays:
			world.godrays.visible = enabled


func set_debug_pbr(enabled: bool) -> void:
	_debug_pbr = enabled
	if field:
		field.builder.set_debug_pbr(enabled)
	if arena:
		arena.floor_mesh.material_override.set_shader_parameter("debug_pbr", enabled)


func _enter(combat: Dictionary) -> void:
	super(combat)
	set_debug_godrays(_godrays_enabled)
	arena.floor_mesh.material_override.set_shader_parameter("debug_pbr", _debug_pbr)


func advance(delta: float, age: float, live := false) -> void:
	clock += delta
	if not cast:
		return
	if session.state.is_empty() or session.state.world.map_id.is_empty():
		_leave()
		var phase := fmod(clock, 60.) if session.state.is_empty() else 0.
		_curtain = 1. - smoothstep(.04, 1.12, minf(absf(phase - 38.), absf(phase - 57.)))
		_show_map("2:1:4" if phase >= 38. and phase < 57. else "2:1:1", not _intro)
		_intro = true
		field.landscape(clock)
		_redraw_effects(_curtain > 0.)
		return
	var id: String = session.state.world.map_id
	if not is_same(_observed_state, session.state):
		_observed_state = session.state
		_update_battle({}, 0.)
		_presentation_token = ""
		_movie_resource = ""
	if _intro or previous_map != id or _observed_map_load_sequence != session.map_load_sequence:
		# Only scripted screen commands and the battle return need a fade.
		# A plain LOADMAP is already playable on its first frame.
		_show_map(id, _intro)
		_intro = false
		_observed_map_load_sequence = session.map_load_sequence
	_fade = maxf(0., _fade - delta)
	if session.runtime().request.get("kind") == "screen":
		_fade = .32
	_presentation_token = session.runtime().request.get("token", "")
	_presentation_age = age
	_update_source_presentation(0.)
	var combat: Dictionary = session.runtime().get("combat", {})
	if combat.is_empty():
		if arena:
			_fade = .26
		field.sync(session, _motion_pose, delta)
		_collapse()
	_live_frame = live
	_update_battle(combat, delta)
	_live_frame = false
	_redraw_effects(not combat.is_empty() or not field.pickups.is_empty() or not _movie_resource.is_empty() or _fade > 0.)


func _draw() -> void:
	if not field:
		return
	var full := Rect2(-position / scale, get_viewport_rect().size / scale)
	if _intro:
		if _curtain > 0.:
			draw_rect(full, Color(0.04, .08, .09, _curtain))
		return
	var combat: Dictionary = session.runtime().get("combat", {})
	if not combat.is_empty():
		_combat_hud(combat)
	elif not field.pickups.is_empty():
		_draw_pickups(full)
	if _movie_resource == "5:1:2":
		# Opening reveal after SHOWGUT, from the actual LOADMAP camera.
		var h := full.size.y * .5 * (1. - smoothstep(0., 1.9, _presentation_age))
		draw_rect(Rect2(full.position, Vector2(full.size.x, h)), Color.BLACK)
		draw_rect(
			Rect2(full.position + Vector2(0, full.size.y - h), Vector2(full.size.x, h)), Color.BLACK
		)
	elif _movie_resource in ["5:1:3", "5:1:4"]:
		var old := view_size
		view_size = full.size
		draw_set_transform(full.position)
		_draw_movie()
		draw_set_transform(Vector2.ZERO)
		view_size = old
	if _fade > 0.:
		draw_rect(full, Color(0, 0, 0, smoothstep(0., .32, _fade)))


func _collapse() -> void:
	if _movie_resource != "5:1:1":
		for rock in _stones:
			rock.free()
		_stones.clear()
		return
	if _stones.is_empty():
		for i in 20:
			var rock := MeshInstance3D.new()
			rock.mesh = cast.catalog.meshes.Scree if i % 3 else cast.catalog.meshes.Crag
			field.add_child(rock)
			_stones.append(rock)
	var origin: Vector3 = field.actors[0].position if field.actors.has(0) else field.focus
	for i in _stones.size():
		var rock := _stones[i]
		var t := _presentation_age - i * .052
		rock.visible = t > 0.
		if t <= 0.:
			continue
		var radius := .24 + fmod(i * .381, .55)
		var offset := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * (1.52 + fmod(i * .71, 2.7))
		# A free fall of 5 units, then one damped bounce with the same gravity.
		var impact := sqrt(10. / 19.)
		var bounce := maxf(0., t - impact)
		var y := maxf(0., 5. - 9.5 * t * t) + maxf(0., bounce * (2.6 - 9.5 * bounce))
		rock.position = origin + offset + Vector3.UP * (y + radius * .43)
		rock.rotation = Vector3(i * .61, minf(t, impact + .27) * 4., i * .23)
		rock.scale = Vector3.ONE * radius


func _draw_pickups(full: Rect2) -> void:
	for cell in field.pickups:
		var p: Vector3 = field.pickups[cell]
		if not field.camera.is_position_in_frustum(p):
			continue
		var centre := to_local(field.camera.unproject_position(p))
		if not full.has_point(centre):
			continue
		for i in 3:
			var phase := fposmod(clock*.68 + cell.x*.31 + cell.y*.77 + i*.34, 1.)
			var light := sin(phase*PI)
			var at := centre + Vector2((i-1)*11.+sin(phase*TAU)*2., -phase*27.)
			if light <= 0.:
				continue
			var radius := 7. if i==1 else 4.6
			draw_circle(at, radius*light*1.6, Color(1.,.64,.11,.15*light))
			# Triangulate at full size. Near a fade endpoint, tiny offsets
			# added to screen coordinates can produce a degenerate diamond.
			draw_set_transform(at, 0., Vector2.ONE * light)
			for axis in [Vector2.RIGHT,Vector2.UP]:
				var along: Vector2 = axis * radius
				var across: Vector2 = axis.orthogonal() * radius * .24
				draw_colored_polygon(PackedVector2Array([along,across,-along,-across]),
					Color(1.,.92,.56,light))
			draw_set_transform(Vector2.ZERO)
