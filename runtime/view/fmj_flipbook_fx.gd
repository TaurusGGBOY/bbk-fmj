class_name FMJFlipbookFx
extends Node3D
## Remastered battle effects: sprite-sheet flipbooks generated from the original
## animation descriptions (see tools/fmj_anim_*.py), broken out of the flat quad
## by three pooled 3D volumetric layers (inspired by Shuangyan arena_fx.gd):
##   1) 28 out-of-bounds 3D spark/qi burst particles (+20 trail motes for `span`)
##   2) Ground light halo / scorch ring plane
##   3) Frame-pulsing OmniLight3D illuminating ground & nearby actors
## Pure presentation; the caller owns the clock, so nothing touches combat state or RNG.
const Timing = preload("res://view/fmj_battle_timing.gd")
const Tracks = preload("res://view/fmj_battle_tracks.gd")
const SHADER := preload("res://view/fmj_flipbook.gdshader")
const GROUND_SHADER := preload("res://view/fmj_fx_ground.gdshader")
const MANIFEST := "res://assets/hd2d/fx/manifest.json"
const SPIRIT_SWORD_PATH := "res://assets/hd2d/fx/sword_spirit_hd.png"
const SCALE := 1.3
const BURST_PARTICLES := 28
const TRAIL_PARTICLES := 20
const MAX_PARTICLES := 48
const PILLAR_FX := [1, 7, 11, 26, 27, 28, 29, 32, 33, 50, 202, 242, 243]
const SCORCH_FX := [7, 13, 14, 15, 19, 20, 21, 22, 23, 25, 29, 30, 33, 41, 42, 52, 54, 56, 80]

static var _manifest := {}
static var _loaded := false
static var _textures := {}
static var _quad: QuadMesh
static var _ground_plane: PlaneMesh
static var _spark_quad: QuadMesh
static var _spark_tex: ImageTexture
static var _sword_tex: Texture2D
static var _sword_quad: QuadMesh


static func _get_spark_texture() -> ImageTexture:
	if _spark_tex != null:
		return _spark_tex
	# Procedural soft glowing diamond-ember sprite (kills flat rectangular confetti look).
	const SZ := 32
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	for y in SZ:
		for x in SZ:
			var nx := (float(x) + 0.5) / float(SZ) * 2.0 - 1.0
			var ny := (float(y) + 0.5) / float(SZ) * 2.0 - 1.0
			var d := sqrt(nx * nx * 2.2 + ny * ny * 0.95)
			var core := exp(-7.5 * d * d)
			var halo := clampf(1.0 - d, 0.0, 1.0)
			var a := clampf(core * 0.92 + halo * halo * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_spark_tex = ImageTexture.create_from_image(img)
	return _spark_tex

var _pool: Array[MeshInstance3D] = []
var _used := 0
var _rings: Array[MeshInstance3D] = []
var _used_rings := 0
var _lights: Array[OmniLight3D] = []
var _used_lights := 0
var _sparks: Array[MultiMeshInstance3D] = []
var _used_sparks := 0
var _swords: Array[MeshInstance3D] = []
var _used_swords := 0
var _streaks: Array[MeshInstance3D] = []
var _used_streaks := 0


static func _get_sword_texture() -> Texture2D:
	if _sword_tex == null and ResourceLoader.exists(SPIRIT_SWORD_PATH):
		_sword_tex = load(SPIRIT_SWORD_PATH) as Texture2D
	return _sword_tex


static func entry(n: int) -> Dictionary:
	if not _loaded:
		_loaded = true
		if FileAccess.file_exists(MANIFEST):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
			if parsed is Dictionary:
				_manifest = parsed
	return _manifest.get(str(n), {})


static func has(n: int) -> bool:
	return not entry(n).is_empty()


static func _atlas(n: int) -> Texture2D:
	if not _textures.has(n):
		var path := "res://assets/hd2d/fx/anim_%d.png" % n
		_textures[n] = load(path) if ResourceLoader.exists(path) else null
	return _textures[n]


func begin() -> void:
	for i in _used:
		_pool[i].visible = false
	_used = 0
	for i in _used_rings:
		_rings[i].visible = false
	_used_rings = 0
	for i in _used_lights:
		_lights[i].light_energy = 0.0
		_lights[i].visible = false
	_used_lights = 0
	for i in _used_sparks:
		_sparks[i].visible = false
	_used_sparks = 0
	for i in _used_swords:
		_swords[i].visible = false
	_used_swords = 0
	for i in _used_streaks:
		_streaks[i].visible = false
	_used_streaks = 0


func _sword_slot() -> MeshInstance3D:
	if _used_swords == _swords.size():
		if _sword_quad == null:
			_sword_quad = QuadMesh.new()
			_sword_quad.size = Vector2(0.56, 1.12)
		var m := MeshInstance3D.new()
		m.mesh = _sword_quad
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _get_sword_texture()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = true
		mat.render_priority = 8
		m.material_override = mat
		add_child(m)
		_swords.append(m)
	var out := _swords[_used_swords]
	out.visible = true
	_used_swords += 1
	return out


func _streak_slot() -> MeshInstance3D:
	if _used_streaks == _streaks.size():
		if _spark_quad == null:
			_spark_quad = QuadMesh.new()
			_spark_quad.size = Vector2.ONE
		var m := MeshInstance3D.new()
		m.mesh = _spark_quad
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _get_spark_texture()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = true
		mat.render_priority = 6
		m.material_override = mat
		add_child(m)
		_streaks.append(m)
	var out := _streaks[_used_streaks]
	out.visible = true
	_used_streaks += 1
	return out


## Draw one high-detail spirit sword sprite rotated along `tip_angle_rad` in camera space
## (0 = +X right, -PI/2 = straight down, -PI/4 = down-right diagonal).
func _put_sword(pos: Vector3, eye: Basis, tip_angle_rad: float, scale_k: float, color: Color, additive := false, with_streak := false) -> void:
	var m := _sword_slot()
	var mat := m.material_override as StandardMaterial3D
	mat.albedo_color = color
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.render_priority = 6 if additive else 8
	# sword_spirit_hd.png naturally points STRAIGHT DOWN (-PI/2), so offset by +PI/2
	var b := eye.rotated(eye.z, tip_angle_rad + PI * 0.5) * Basis.from_scale(Vector3(scale_k, scale_k, 1.0))
	m.global_transform = Transform3D(b, pos)
	if with_streak:
		var dir := (eye.x * cos(tip_angle_rad) + eye.y * sin(tip_angle_rad)).normalized()
		var st := _streak_slot()
		var sm := st.material_override as StandardMaterial3D
		sm.albedo_color = Color(0.55, 0.94, 1.0, color.a * 0.72)
		var sb := eye.rotated(eye.z, tip_angle_rad + PI * 0.5) * Basis.from_scale(Vector3(0.18 * scale_k, 1.95 * scale_k, 1.0))
		st.global_transform = Transform3D(sb, pos - dir * (0.58 * scale_k))


func _slot() -> MeshInstance3D:
	if _used == _pool.size():
		if _quad == null:
			_quad = QuadMesh.new()
			_quad.size = Vector2.ONE
		var m := MeshInstance3D.new()
		m.mesh = _quad
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.render_priority = 6
		m.material_override = mat
		add_child(m)
		_pool.append(m)
	var out := _pool[_used]
	out.visible = true
	_used += 1
	return out


func _ring_slot() -> MeshInstance3D:
	if _used_rings == _rings.size():
		if _ground_plane == null:
			_ground_plane = PlaneMesh.new()
			_ground_plane.size = Vector2.ONE
		var m := MeshInstance3D.new()
		m.mesh = _ground_plane
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = GROUND_SHADER
		mat.render_priority = 3
		m.material_override = mat
		add_child(m)
		_rings.append(m)
	var out := _rings[_used_rings]
	out.visible = true
	_used_rings += 1
	return out


func _light_slot() -> OmniLight3D:
	if _used_lights == _lights.size():
		var l := OmniLight3D.new()
		l.top_level = true
		l.shadow_enabled = false
		l.omni_attenuation = 1.35
		add_child(l)
		_lights.append(l)
	var out := _lights[_used_lights]
	out.visible = true
	_used_lights += 1
	return out


func _spark_slot() -> MultiMeshInstance3D:
	if _used_sparks == _sparks.size():
		if _spark_quad == null:
			_spark_quad = QuadMesh.new()
			_spark_quad.size = Vector2.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _spark_quad
		mm.instance_count = MAX_PARTICLES
		mm.custom_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 12, 16))
		var mmi := MultiMeshInstance3D.new()
		mmi.top_level = true
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _get_spark_texture()
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = true
		mat.render_priority = 7
		mmi.material_override = mat
		add_child(mmi)
		_sparks.append(mmi)
	var out := _sparks[_used_sparks]
	out.visible = true
	_used_sparks += 1
	return out


func _put(n: int, e: Dictionary, eye: Basis, center: Vector3, width: float, height: float, t: float, flip: float, is_pillar: bool, gain := 1.) -> void:
	var tex := _atlas(n)
	if tex == null:
		return
	var m := _slot()
	var count := int(e.frames)
	var f := clampf(t, 0., .9999) * count
	var a := floori(f)
	var mat := m.material_override as ShaderMaterial
	mat.set_shader_parameter("atlas", tex)
	mat.set_shader_parameter("cols", int(e.cols))
	mat.set_shader_parameter("rows", int(e.rows))
	mat.set_shader_parameter("frame_a", float(a))
	mat.set_shader_parameter("frame_b", float(mini(a + 1, count - 1)))
	mat.set_shader_parameter("mix_b", smoothstep(.28, .72, f - a))
	mat.set_shader_parameter("add", 1. if str(e.blend) == "add" else .0)
	mat.set_shader_parameter("flip", flip)
	mat.set_shader_parameter("gain", gain)
	mat.set_shader_parameter("edge_feather", 0.12)
	mat.set_shader_parameter("top_feather", 0.25 if is_pillar else 0.11)
	mat.set_shader_parameter("bottom_feather", 0.10)
	mat.set_shader_parameter("black_floor", 0.08)
	mat.set_shader_parameter("fade", clampf(t / .05, 0., 1.) * clampf((1. - t) / .14, 0., 1.))
	m.global_transform = Transform3D(Basis(eye.x * width, eye.y * height, eye.z), center)


func _put_ground(foot: Vector3, radius: float, t: float, tint: Color, is_scorch: bool) -> void:
	var ring := _ring_slot()
	var fade := clampf(t / 0.06, 0.0, 1.0) * (1.0 - smoothstep(0.68, 1.0, t))
	var spread := 0.42 + 1.18 * (1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0))
	var mat := ring.material_override as ShaderMaterial
	mat.set_shader_parameter("ink", tint)
	mat.set_shader_parameter("strength", fade * (0.86 if is_scorch else 0.72))
	mat.set_shader_parameter("spin", t * 1.15)
	mat.set_shader_parameter("scorch", 1.0 if is_scorch else 0.25)
	ring.global_transform = Transform3D(Basis.from_scale(Vector3(radius * spread, 1.0, radius * spread)), Vector3(foot.x, 0.035, foot.z))


func _put_light(pos: Vector3, radius: float, t: float, frame_count: int, tint: Color) -> void:
	var l := _light_slot()
	var fade := clampf(t / 0.05, 0.0, 1.0) * (1.0 - smoothstep(0.72, 1.0, t))
	var f := clampf(t, 0.0, 1.0) * maxf(1.0, float(frame_count))
	var pulse := 0.80 + 0.30 * absf(sin(f * PI * 1.15))
	l.global_position = pos
	l.light_color = tint.lightened(0.22)
	l.omni_range = radius * 1.75
	l.light_energy = (1.6 + 2.8 * sin(PI * pow(clampf(t, 0.0, 1.0), 0.65))) * pulse * fade


func _put_sparks(
	origin_center: Vector3,
	eye: Basis,
	size: float,
	t: float,
	tint: Color,
	seed_id: int,
	is_pillar: bool,
	is_span: bool,
	span_from: Vector3,
	span_to: Vector3
) -> void:
	var mmi := _spark_slot()
	mmi.global_transform = Transform3D.IDENTITY
	var mm := mmi.multimesh
	var fade := clampf(t / 0.04, 0.0, 1.0) * (1.0 - smoothstep(0.65, 1.0, t))
	var eased := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.4)
	var hot := tint.lightened(0.42)
	var warm := tint.lightened(0.14)

	# Layer 1A: 28 out-of-bounds 3D burst particles flying 1.5-2.0x beyond the flipbook quad.
	for i in BURST_PARTICLES:
		var a := float(i) * 2.3999632 + float(seed_id) * 0.73
		var reach := size * (0.72 + float(i % 5) * 0.14) * eased
		var lateral := cos(a) * reach
		var depth := sin(a) * reach * 0.62
		var rise: float
		if is_pillar:
			rise = size * (0.15 + float(i % 7) * 0.18) * (1.0 - t * 0.55) + sin(a * 1.7) * 0.25
		else:
			rise = eased * (1.15 + float(i % 6) * 0.28) - 1.65 * t * t
		var pos := origin_center + eye.x * lateral + Vector3.UP * rise + eye.z * (depth + 0.35)
		var r := (0.042 + 0.022 * float(i % 4)) * (1.0 - 0.52 * t)
		var streak := 2.8 + float(i % 3) * 0.9 if is_pillar else 1.9 + float(i % 3) * 0.7
		var b := eye.rotated(eye.z, a + t * 2.6) * Basis.from_scale(Vector3(r * 0.9, r * streak, r))
		mm.set_instance_transform(i, Transform3D(b, pos))
		var col := hot if i % 3 == 0 else warm
		mm.set_instance_color(i, Color(col.r, col.g, col.b, fade * (0.85 + 0.15 * sin(a + t * 6.0))))

	# Layer 1B: 20 trajectory trail motes for `span` projectiles (e.g. anim_2 flying sword).
	for j in TRAIL_PARTICLES:
		var idx := BURST_PARTICLES + j
		if not is_span:
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3.ZERO), origin_center))
			mm.set_instance_color(idx, Color(0, 0, 0, 0))
			continue
		var frac := float(j + 1) / float(TRAIL_PARTICLES + 1)
		var head := smoothstep(0.0, 0.58, t)
		var visible_u := clampf((head - frac * 0.72) / 0.28, 0.0, 1.0)
		var age_fade := sin(visible_u * PI) * (1.0 - smoothstep(0.75, 1.0, t))
		var scatter := float((j * 7) % 11 - 5) * 0.055
		var p := span_from.lerp(span_to, frac * head) + eye.y * (scatter + sin(frac * 9.0 + t * 8.0) * 0.07) + eye.z * 0.62
		var tr := (0.048 + 0.022 * float(j % 3)) * age_fade
		var dir_vec := (span_to - span_from).normalized()
		var ang := atan2(dir_vec.dot(eye.y), dir_vec.dot(eye.x))
		var tb := eye.rotated(eye.z, ang + PI * 0.5) * Basis.from_scale(Vector3(tr * 0.85, tr * 4.2, tr))
		mm.set_instance_transform(idx, Transform3D(tb, p))
		mm.set_instance_color(idx, Color(hot.r, hot.g, hot.b, age_fade * 0.95))


## Returns true when this animation is drawn by a flipbook (procedural strokes are skipped).
func play(n: int, caster: Vector3, targets: Array, t: float, eye: Basis, cmd: String, tint := Color(1., .82, .45)) -> bool:
	# Dedicated faithful 1.3 3D-space sword choreographies with HD-2D spirit sword sprites!
	if _get_sword_texture() != null and not targets.is_empty():
		if n == 2:
			return _play_flying_sword(caster, targets, t, eye, tint)
		if n == 12:
			return _play_ten_thousand_swords(targets, t, eye, tint)
		if n in [13, 15, 17, 18, 21, 202, 203]:
			return _play_tracked_swords(n, caster, targets, t, eye, tint)
		if n in [201, 240, 241]:
			return _play_frame_swords(n, targets, t, eye, tint)
	var e := entry(n)
	if e.is_empty() or targets.is_empty() or _atlas(n) == null:
		return false
	var size: float = float(e.size) * SCALE
	var count := int(e.frames)
	var is_pillar := n in PILLAR_FX
	var is_scorch := n in SCORCH_FX
	var up := eye.y
	var toward := eye.z * .58
	match str(e.mode):
		"span":
			# The sheet draws the projectile inside its own cell, so slide the whole cell
			# from the caster to the target during the first half and let the burst land.
			var to: Vector3 = targets[0]
			var dx := (to - caster).dot(eye.x)
			var u := smoothstep(0., .42, t)
			var start_p := caster + up * (size * .30) + toward
			var end_p := to + up * (size * .30) + toward
			var spot := start_p.lerp(end_p, u)
			_put(n, e, eye, spot, size * 1.18, size * 1.18, t, 1. if dx >= 0. else -1., false)
			_put_ground(to, size * 0.92, t, tint, is_scorch)
			_put_light(spot + eye.z * 0.45, size, t, count, tint)
			_put_sparks(spot, eye, size, t, tint, n, false, true, start_p, end_p)
		"field":
			var middle := Vector3.ZERO
			for foot: Vector3 in targets:
				middle += foot
			middle /= targets.size()
			var h := size * (1.28 if is_pillar else 0.78)
			var lift := size * (0.44 if is_pillar else 0.34)
			var center := middle + up * lift + toward
			_put(n, e, eye, center, size * 1.38, h, t, 1., is_pillar, .95)
			_put_ground(middle, size * 1.48, t, tint, is_scorch)
			_put_light(middle + Vector3.UP * 1.15 + eye.z * 0.45, size * 1.25, t, count, tint)
			_put_sparks(center, eye, size * 1.22, t, tint, n, is_pillar, false, Vector3.ZERO, Vector3.ZERO)
		_:
			var h := size * (1.38 if is_pillar else 1.04)
			var lift := size * (0.44 if is_pillar else 0.36)
			for foot: Vector3 in targets:
				var center := foot + up * lift + toward
				_put(n, e, eye, center, size * (1.06 if is_pillar else 1.0), h, t, 1., is_pillar)
				_put_ground(foot, size * 0.96, t, tint, is_scorch)
				_put_light(foot + Vector3.UP * 1.05 + eye.z * 0.45, size, t, count, tint)
				_put_sparks(center, eye, size, t, tint, n, is_pillar, false, Vector3.ZERO, Vector3.ZERO)
	return true


## anim_2 (飞剑斩) faithful to original 1.3 Timing.display(2, t) & SWORD_TRAVEL:
##   1) Spawns high above-left of target and spins 360° through 8 directions (records 0..8);
##   2) Splits into parallel diagonal volleys diving down-right along SWORD_TRAVEL (records 9..39)
##      enhanced with dual translucent qi-afterimages & speed streaks;
##   3) Impact burst flipbook + ground halo + 28 3D sparks + OmniLight3D on strike.
func _play_flying_sword(_caster: Vector3, targets: Array, t: float, eye: Basis, tint: Color) -> bool:
	var foot: Vector3 = targets[0]
	var anchor := foot + eye.x * -0.95 + eye.y * 1.95 + eye.z * 0.72
	var frame := Timing.display(2, t)
	var blade_col := Color(0.95, 0.99, 1.0, 1.0)
	var ghost_col := Color(0.45, 0.90, 1.0, 0.56)
	var diving_pos := foot + eye.y * 0.9
	var diving_any := false
	for k in range(frame.size() - 1, 0, -1):
		var idx: int = frame[k]
		var is_lead := (k == frame.size() - 1)
		if idx < 9:
			# Original 360° spin in place above target (8 directions returning straight down)
			var ang := -PI * 0.5 + float(idx) * PI * 0.25
			var spin_alpha := 1.0 if is_lead else 0.36
			_put_sword(anchor, eye, ang, 1.48 if is_lead else 1.36, blade_col if is_lead else Color(0.45, 0.92, 1.0, spin_alpha), not is_lead, false)
		else:
			diving_any = true
			var ti := mini(Timing.SWORD_TRAVEL.size() - 1, idx - 9)
			var off: Array = Timing.SWORD_TRAVEL[ti]
			var pos := anchor + eye.x * (float(off[0]) * 0.036) + eye.y * (float(off[1]) * 0.032)
			var dir := (eye.x * cos(-PI * 0.25) + eye.y * sin(-PI * 0.25)).normalized()
			var ang := -PI * 0.25
			var depth_a := clampf(0.45 + 0.55 * float(k) / float(maxi(1, frame.size() - 1)), 0.4, 1.0)
			# Dual qi afterimages + speed-line streak trailing each diving blade
			_put_sword(pos - dir * 0.42, eye, ang, 1.24, Color(ghost_col.r, ghost_col.g, ghost_col.b, ghost_col.a * depth_a * 0.55), true, false)
			_put_sword(pos - dir * 0.20, eye, ang, 1.32, Color(ghost_col.r, ghost_col.g, ghost_col.b, ghost_col.a * depth_a * 0.85), true, true)
			_put_sword(pos, eye, ang, 1.42 if is_lead else 1.28, Color(1.0, 1.0, 1.0, depth_a), false, is_lead)
			if is_lead:
				diving_pos = pos
	# Impact burst flipbook + ground ring + 3D sparks + dynamic OmniLight3D
	var e := entry(2)
	if t >= 0.34 and not e.is_empty() and _atlas(2) != null:
		var bt := clampf((t - 0.34) / 0.66, 0.0, 1.0)
		_put(2, e, eye, foot + eye.y * 0.95 + eye.z * 0.64, 3.0, 3.0, bt, 1.0, false, 1.08)
		_put_sparks(foot + eye.y * 0.95, eye, 2.5, bt, Color(0.50, 0.94, 1.0), 2, false, false, Vector3.ZERO, Vector3.ZERO)
	_put_ground(foot, 2.3, t, Color(0.42, 0.88, 1.0), false)
	_put_light(diving_pos + eye.z * 0.45, 2.8, t, 16, Color(0.50, 0.92, 1.0))
	return true


## anim_12 (万剑归一) faithful to original 1.3 Tracks.ROWS[12]:
##   4 synchronized waves × 12 swords across 3 converging fan lanes (center straight down,
##   left/right tilted ±0.38 rad inward) plunging from overhead into the target center,
##   culminating in central convergence burst flipbook + ground sigil + 3D sparks + OmniLight3D.
func _play_ten_thousand_swords(targets: Array, t: float, eye: Basis, tint: Color) -> bool:
	var middle := Vector3.ZERO
	for foot: Vector3 in targets:
		middle += foot
	middle /= float(targets.size())
	var frame := Timing.display(12, t)
	var rows: Array = Tracks.ROWS[12]
	var center_anchor := middle + eye.y * 1.35 + eye.z * 0.72
	for j in range(frame.size() - 1, 0, -1):
		var i: int = frame[j]
		if i < 0 or i >= rows.size():
			continue
		var row: Vector4i = rows[i]
		var lane := i % 3
		var tilt := 0.0 if lane == 0 else (-0.38 if lane == 1 else 0.38)
		var ang := -PI * 0.5 + tilt
		var pos := center_anchor + eye.x * (float(row.z) * 0.044) + eye.y * (float(row.w) * 0.040)
		var is_front := (j >= frame.size() - 3)
		var a := 0.98 if is_front else 0.54
		_put_sword(pos, eye, ang, 1.36 if is_front else 1.18, Color(0.92, 0.98, 1.0, a) if is_front else Color(0.45, 0.88, 1.0, a), not is_front, is_front)
	var e := entry(12)
	if t >= 0.25 and not e.is_empty() and _atlas(12) != null:
		var bt := clampf((t - 0.25) / 0.75, 0.0, 1.0)
		_put(12, e, eye, middle + eye.y * 1.05 + eye.z * 0.62, 4.4, 4.4, bt, 1.0, false, 1.05)
		_put_sparks(middle + eye.y * 1.05, eye, 3.6, bt, Color(0.62, 0.94, 1.0), 12, false, false, Vector3.ZERO, Vector3.ZERO)
	_put_ground(middle, 3.8, t, Color(0.55, 0.92, 1.0), false)
	_put_light(middle + Vector3.UP * 1.2 + eye.z * 0.45, 3.8, t, 16, Color(0.58, 0.92, 1.0))
	return true


## Data-driven faithful 1.3 3D spirit-sword choreography for tracked sword skills:
##   13 无双剑咒 (expanding diagonal +45° lattice)
##   15 御魔剑诀 (7 opening sigil beats via flipbook, then 13 diving -45° blades)
##   17 双剑斩   (twin parallel +45° blades sweeping lower-left -> upper-right)
##   18 傲剑诀   (paired stepping +45° royal-blue blades)
##   21 剪刀剑气 (crossed +45° & +135° scissor blades)
##  202 破天一剑 (colossal rising vertical sword i<8, then sky-break shower flipbook)
##  203 神剑御魔 (sigils i<7 via flipbook, then wide descending golden sword rain -90°)
func _play_tracked_swords(n: int, _caster: Vector3, targets: Array, t: float, eye: Basis, tint: Color) -> bool:
	var is_field := n in [202, 203]
	var middle := Vector3.ZERO
	for foot: Vector3 in targets:
		middle += foot
	middle /= float(targets.size())
	var anchors: Array = [middle] if is_field else targets
	var frame := Timing.display(n, t)
	var rows: Array = Tracks.ROWS[n]
	var px_scale := 0.022 if is_field else 0.032
	var e := entry(n)
	var has_atlas := (not e.is_empty() and _atlas(n) != null)
	var size := (float(e.size) * SCALE) if not e.is_empty() else (4.6 if is_field else 2.6)
	var sword_tint := Color(1.0, 0.94, 0.68, 1.0) if n in [13, 15, 202, 203] else Color(0.84, 0.96, 1.0, 1.0)
	var ghost_tint := Color(0.95, 0.78, 0.35, 0.48) if n in [13, 15, 202, 203] else Color(0.42, 0.88, 1.0, 0.50)

	for anchor_foot: Vector3 in anchors:
		var base := anchor_foot + eye.y * (1.28 if is_field else 1.08) + eye.z * 0.72
		for j in range(frame.size() - 1, 0, -1):
			var i: int = frame[j]
			if i < 0 or i >= rows.size():
				continue
			# Skip sigil/spark placeholder indices so flipbook renders those cleanly
			if n == 15 and i < 7:
				continue
			if n == 202 and i >= 8:
				continue
			if n == 203 and i < 7:
				continue
			var row: Vector4i = rows[i]
			var pos := base + eye.x * (float(row.z) * px_scale) + eye.y * (float(row.w) * px_scale)
			var is_lead := (j >= frame.size() - 2)
			var a := 0.98 if is_lead else 0.56
			var sc := (2.25 if (n == 202 and i < 5) else 1.55) if n == 202 else (1.16 if is_field else 1.32)
			var ang: float
			if n == 15:
				ang = -PI * 0.25
			elif n == 202:
				ang = PI * 0.5
			elif n == 203:
				ang = -PI * 0.5
			else:
				ang = PI * 0.25
			var col := Color(sword_tint.r, sword_tint.g, sword_tint.b, a) if is_lead else Color(ghost_tint.r, ghost_tint.g, ghost_tint.b, ghost_tint.a)
			_put_sword(pos, eye, ang, sc, col, not is_lead, is_lead)
			if n == 21:
				_put_sword(pos, eye, PI * 0.75, sc, col, not is_lead, is_lead)
			if is_lead and n in [13, 17, 18, 202]:
				var dir := (eye.x * cos(ang) + eye.y * sin(ang)).normalized()
				_put_sword(pos - dir * 0.28, eye, ang, sc * 0.92, Color(ghost_tint.r, ghost_tint.g, ghost_tint.b, 0.45), true, false)

		if has_atlas:
			var is_pillar := (n == 202)
			var h := size * (1.28 if is_pillar else (0.90 if is_field else 1.04))
			var lift := size * (0.44 if is_pillar else 0.36)
			_put(n, e, eye, anchor_foot + eye.y * lift + eye.z * 0.60, size * (1.30 if is_field else 1.05), h, t, 1.0, is_pillar, 0.98)
		_put_ground(anchor_foot, size * (1.35 if is_field else 0.95), t, tint, n in SCORCH_FX)
		_put_light(anchor_foot + Vector3.UP * 1.15 + eye.z * 0.45, size * 1.1, t, 16, tint)
		_put_sparks(anchor_foot + eye.y * 1.0, eye, size * (1.15 if is_field else 0.95), t, tint, n, n == 202, false, Vector3.ZERO, Vector3.ZERO)
	return true


## Crisp 3D spirit-sword overlay paired with faithful flipbooks for 201 (人剑合一),
## 240 (合击·青锋破阵), and 241 (合击·万刃齐飞).
func _play_frame_swords(n: int, targets: Array, t: float, eye: Basis, tint: Color) -> bool:
	var is_field := n in [201, 241]
	var middle := Vector3.ZERO
	for foot: Vector3 in targets:
		middle += foot
	middle /= float(targets.size())
	var anchors: Array = [middle] if is_field else targets
	var e := entry(n)
	var has_atlas := (not e.is_empty() and _atlas(n) != null)
	var size := (float(e.size) * SCALE) if not e.is_empty() else (4.6 if is_field else 3.0)
	var frame := Timing.display(n, t)

	for anchor_foot: Vector3 in anchors:
		var base := anchor_foot + eye.y * 1.08 + eye.z * 0.72
		if n == 201:
			var count := mini(frame.size() - 1, 6)
			for j in count:
				var idx: int = frame[frame.size() - 1 - j]
				var ang := float(idx) * 2.4
				var dist := 1.85 * (1.0 - fposmod(t * 4.0, 1.0))
				var pos := base - (eye.x * cos(ang) + eye.y * sin(ang)) * dist
				var is_lead := (j == 0)
				_put_sword(pos, eye, ang, 1.55 if is_lead else 1.24, Color(0.96, 0.99, 1.0, 0.96) if is_lead else Color(0.55, 0.92, 1.0, 0.52), not is_lead, is_lead)
		else:
			# 240/241: 5 stepped diagonal sword slashes cutting lower-left -> upper-right
			var xs: Array[float] = [-0.87, -0.42, 0.03, 0.28, 0.49]
			var ys: Array[float] = [-0.64, -0.33, 0.0, 0.34, 0.57]
			var diag_ang := atan2(0.62, 0.99)
			for j in range(1, frame.size()):
				var idx: int = frame[j]
				var k := mini(4, idx if n == 240 else idx / 3)
				var sp := 1.65 if is_field else 1.05
				var pos: Vector3 = base + eye.x * (xs[k] * sp) + eye.y * (ys[k] * sp)
				var is_lead := (j == frame.size() - 1)
				_put_sword(pos, eye, diag_ang, (1.60 if is_field else 1.32) if is_lead else 1.18, Color(1.0, 0.96, 0.78, 0.98) if is_lead else Color(0.52, 0.94, 1.0, 0.55), not is_lead, is_lead)
		if has_atlas:
			_put(n, e, eye, anchor_foot + eye.y * (size * 0.36) + eye.z * 0.60, size * (1.28 if is_field else 1.05), size * (0.86 if is_field else 1.04), t, 1.0, false, 1.02)
		_put_ground(anchor_foot, size * (1.35 if is_field else 0.95), t, tint, false)
		_put_light(anchor_foot + Vector3.UP * 1.15 + eye.z * 0.45, size * 1.15, t, 16, tint)
		_put_sparks(anchor_foot + eye.y * 1.0, eye, size * (1.15 if is_field else 0.95), t, tint, n, false, false, Vector3.ZERO, Vector3.ZERO)
	return true
