class_name FMJFoliageCards
extends RefCounted
## Builds HD-2D Octopath-style trees/bushes/bamboo using gnarled 3D trunks
## paired with layered curved bowl-shaped pixel-art leaf cards (Nano Banana textures).

const CARD_SHADER = preload("res://view/fmj_foliage_card.gdshader")
const TEX_MAP := {
	"Maple": "res://assets/hd2d/foliage/leaf_maple.png",
	"Laurel": "res://assets/hd2d/foliage/leaf_green.png",
	"Pine": "res://assets/hd2d/foliage/leaf_pine.png",
	"Bush": "res://assets/hd2d/foliage/leaf_green.png",
	"BambooGrove": "res://assets/hd2d/foliage/leaf_bamboo.png",
	"Cypress": "res://assets/hd2d/foliage/leaf_pine.png",
}

static var _cache_meshes := {}
static var _cache_tex := {}
static var _bark_mat: StandardMaterial3D


static func supports(key: String) -> bool:
	return TEX_MAP.has(key) and ResourceLoader.exists(TEX_MAP[key])


static func _leaf_texture(key: String) -> Texture2D:
	var path: String = TEX_MAP[key]
	if not _cache_tex.has(path):
		var tex := load(path) as Texture2D
		if tex:
			_cache_tex[path] = tex
	return _cache_tex.get(path)


static func _bark_material() -> StandardMaterial3D:
	if not _bark_mat:
		_bark_mat = StandardMaterial3D.new()
		_bark_mat.vertex_color_use_as_albedo = true
		_bark_mat.roughness = 0.94
		_bark_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_bark_mat.metallic_specular = 0.06
	return _bark_mat


static func make_leaf_material(key: String, dusk := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CARD_SHADER
	mat.set_shader_parameter("leaf_tex", _leaf_texture(key))
	var glow := 0.09 if key != "Maple" else 0.14
	if dusk > 0.35:
		glow *= 0.42
	mat.set_shader_parameter("emissive_translucency", glow)
	mat.set_shader_parameter("saturation_mult", 0.90 if key == "Maple" else 0.74)
	mat.set_shader_parameter("highlight_mult", 0.90 if key == "Maple" else 0.80)
	mat.set_shader_parameter("sway_strength", 0.032 if key == "Bush" else 0.06)
	var shadow := Color(0.58, 0.60, 0.76) if key != "Maple" else Color(0.68, 0.46, 0.54)
	mat.set_shader_parameter("shadow_tint", shadow)
	return mat


static func build_mesh(key: String) -> ArrayMesh:
	if _cache_meshes.has(key):
		return _cache_meshes[key]
	var mesh := ArrayMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 20261224

	var wood_st := SurfaceTool.new()
	wood_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_st := SurfaceTool.new()
	leaf_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match key:
		"Maple":
			_build_broadleaf(wood_st, leaf_st, rng, 4.15, 2.25, 0.42, Color("4d3124"), true)
		"Laurel":
			_build_broadleaf(wood_st, leaf_st, rng, 4.7, 2.65, 0.48, Color("4b3526"), false)
		"Pine":
			_build_pine(wood_st, leaf_st, rng, 5.0, 2.25)
		"Cypress":
			_build_pine(wood_st, leaf_st, rng, 2.6, 1.15)
		"BambooGrove":
			_build_bamboo(wood_st, leaf_st, rng)
		"Bush":
			_build_bush(leaf_st, rng)

	if key != "Bush":
		wood_st.generate_normals()
		wood_st.commit(mesh)
	leaf_st.commit(mesh)
	_cache_meshes[key] = mesh
	return mesh


static func apply_materials(mesh: ArrayMesh, key: String, leaf_mat: ShaderMaterial) -> void:
	if mesh.get_surface_count() == 2:
		mesh.surface_set_material(0, _bark_material())
		mesh.surface_set_material(1, leaf_mat)
	else:
		mesh.surface_set_material(0, leaf_mat)


static func _add_tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], sides: int, base_col: Color) -> void:
	var rings: Array[Array] = []
	for i in pts.size():
		var tangent: Vector3
		if i == 0:
			tangent = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tangent = (pts[i] - pts[i - 1]).normalized()
		else:
			tangent = (pts[i + 1] - pts[i - 1]).normalized()
		var ref := Vector3.RIGHT if absf(tangent.dot(Vector3.RIGHT)) < 0.85 else Vector3.FORWARD
		var u := tangent.cross(ref).normalized()
		var v := tangent.cross(u).normalized()
		var ring := []
		var height_shade := lerpf(0.68, 1.08, float(i) / maxf(1.0, pts.size() - 1.0))
		for s in sides:
			var a := float(s) * TAU / sides
			var p := pts[i] + (u * cos(a) + v * sin(a)) * radii[i]
			ring.append([p, Color(base_col.r * height_shade, base_col.g * height_shade, base_col.b * height_shade, 1.0)])
		rings.append(ring)
	for i in rings.size() - 1:
		for s in sides:
			var ns := (s + 1) % sides
			var a: Array = rings[i][s]
			var b: Array = rings[i][ns]
			var c: Array = rings[i + 1][ns]
			var d: Array = rings[i + 1][s]
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(b[1]); st.add_vertex(b[0])
			st.set_color(c[1]); st.add_vertex(c[0])
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(c[1]); st.add_vertex(c[0])
			st.set_color(d[1]); st.add_vertex(d[0])


static func _add_bowl_card(
	st: SurfaceTool,
	center: Vector3,
	normal_dir: Vector3,
	size: Vector2,
	cup: float,
	roll: float,
	tint: Color,
	ao: float
) -> void:
	# 3x3 curved bowl grid (8 triangles) — bends the pixel leaf cluster outward like a saucer/bowl
	# so it holds volume from every camera angle, just like Octopath / HD-2D trees.
	var fwd := normal_dir.normalized()
	var up_ref := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.92 else Vector3.BACK
	var right := up_ref.cross(fwd).normalized()
	var up := fwd.cross(right).normalized()
	var cr := cos(roll)
	var sr := sin(roll)
	var rx := right * cr + up * sr
	var ry := -right * sr + up * cr

	var grid_p: Array[Vector3] = []
	var grid_uv: Array[Vector2] = []
	var grid_n: Array[Vector3] = []
	var grid_c: Array[Color] = []

	for iy in 3:
		var v := float(iy) * 0.5 # 0..1
		var py := (v - 0.5) * size.y
		for ix in 3:
			var u := float(ix) * 0.5
			var px := (u - 0.5) * size.x
			var dx := (u - 0.5) * 2.0
			var dy := (v - 0.5) * 2.0
			# Bowl curvature pulls edges back toward the trunk center.
			var z_curve := -(dx * dx + dy * dy) * cup
			var pos := center + rx * px + ry * py + fwd * z_curve
			var nrm := (fwd + rx * dx * 0.35 + ry * dy * 0.35).normalized()
			# Bottom of each leaf cluster slightly darker than top edge for crisp self-shading.
			var v_shade := lerpf(0.84, 1.09, v)
			grid_p.append(pos)
			grid_uv.append(Vector2(u, 1.0 - v))
			grid_n.append(nrm)
			grid_c.append(Color(tint.r * v_shade, tint.g * v_shade, tint.b * v_shade, clampf(ao, 0.0, 1.0)))

	for iy in 2:
		for ix in 2:
			var i0 := iy * 3 + ix
			var i1 := i0 + 1
			var i2 := i0 + 4
			var i3 := i0 + 3
			for idx in [i0, i1, i2, i0, i2, i3]:
				st.set_color(grid_c[idx])
				st.set_normal(grid_n[idx])
				st.set_uv(grid_uv[idx])
				st.add_vertex(grid_p[idx])


static func _build_broadleaf(
	wood_st: SurfaceTool,
	leaf_st: SurfaceTool,
	rng: RandomNumberGenerator,
	height: float,
	radius: float,
	trunk_r: float,
	bark_col: Color,
	is_maple: bool
) -> void:
	var lean_x := rng.randf_range(-0.26, 0.26)
	var lean_z := rng.randf_range(-0.22, 0.22)
	var crown_base := Vector3(lean_x, height * 0.48, lean_z)
	_add_tube(
		wood_st,
		[
			Vector3(0, -0.14, 0),
			Vector3(lean_x * 0.3, height * 0.16, lean_z * 0.3),
			Vector3(lean_x * 0.72, height * 0.34, lean_z * 0.72),
			crown_base,
		],
		[trunk_r * 0.68, trunk_r * 0.46, trunk_r * 0.36, trunk_r * 0.28],
		8,
		bark_col
	)
	# Root buttresses
	for i in 4:
		var a := i * TAU * 0.25 + rng.randf_range(-0.28, 0.28)
		var dir := Vector3(cos(a), 0, sin(a))
		_add_tube(
			wood_st,
			[Vector3(0, 0.42, 0) + dir * 0.1, dir * 0.38 + Vector3(0, 0.12, 0), dir * 0.68 + Vector3(0, -0.1, 0)],
			[trunk_r * 0.34, trunk_r * 0.2, trunk_r * 0.09],
			5,
			bark_col.darkened(0.12)
		)

	# 7 primary branches fanning out, each carrying ~14 curved bowl leaf cards (~100 cards total)
	var crown_center := Vector3(lean_x, height * 0.68, lean_z)
	var lobes := 7
	for b in lobes:
		var a := b * 2.39996 + rng.randf_range(-0.2, 0.2)
		var t := float(b) / float(lobes)
		var r_len := radius * lerpf(0.88, 0.36, t)
		var b_end := crown_center + Vector3(cos(a) * r_len * 0.85, lerpf(-0.42, 0.95, t), sin(a) * r_len * 0.85)
		var b_mid := crown_base.lerp(b_end, 0.52) + Vector3(0, 0.28, 0)
		_add_tube(wood_st, [crown_base, b_mid, b_end], [trunk_r * 0.22, trunk_r * 0.14, trunk_r * 0.06], 6, bark_col)

		var cards_per_lobe := 15
		for k in cards_per_lobe:
			var ca := rng.randf_range(0.0, TAU)
			var elev := rng.randf_range(-0.32, 0.92)
			var dist := rng.randf_range(0.28, 1.05) * (0.95 if is_maple else 1.05)
			var offset := Vector3(cos(ca) * sqrt(maxf(0.0, 1.0 - elev * elev)) * dist, elev * dist * 0.72, sin(ca) * sqrt(maxf(0.0, 1.0 - elev * elev)) * dist)
			var pos := b_end + offset
			var out_dir := (pos - crown_center).normalized() + Vector3(0, 0.38, 0)
			var c_size := rng.randf_range(0.95, 1.48)
			var ao := clampf((pos.y - (crown_center.y - 1.15)) / 2.4, 0.08, 1.0)
			var warm := rng.randf_range(0.92, 1.12)
			var tint := Color(warm, warm * (0.98 if not is_maple else rng.randf_range(0.88, 1.06)), warm * (0.96 if not is_maple else 0.90))
			_add_bowl_card(leaf_st, pos, out_dir, Vector2(c_size, c_size * 0.92), c_size * 0.24, rng.randf_range(-0.5, 0.5), tint, ao)

	# Extra top crown dome cards for rich Octopath silhouette
	for k in 14:
		var a := k * 2.39996
		var rr := sqrt(float(k) / 14.0) * radius * 0.58
		var pos := crown_center + Vector3(cos(a) * rr, 1.15 - rr * 0.36, sin(a) * rr)
		var out_dir := Vector3(cos(a) * 0.4, 1.0, sin(a) * 0.4)
		var c_size := rng.randf_range(1.05, 1.45)
		_add_bowl_card(leaf_st, pos, out_dir, Vector2(c_size, c_size * 0.9), c_size * 0.22, rng.randf_range(-0.4, 0.4), Color(1.08, 1.04, 0.96), 0.96)


static func _build_pine(
	wood_st: SurfaceTool,
	leaf_st: SurfaceTool,
	rng: RandomNumberGenerator,
	height: float,
	radius: float
) -> void:
	var bark := Color("433025")
	var lean := Vector3(rng.randf_range(-0.22, 0.22), 0, rng.randf_range(-0.18, 0.18))
	_add_tube(
		wood_st,
		[Vector3(0, -0.12, 0), lean * 0.4 + Vector3(0, height * 0.35, 0), lean + Vector3(0, height * 0.72, 0), lean * 0.6 + Vector3(0, height * 0.92, 0)],
		[0.26, 0.18, 0.11, 0.045],
		7,
		bark
	)
	# Tiered horizontal Chinese pine needle shelves (~72 bent-bowl cards)
	var tiers := 5
	for t in tiers:
		var f := float(t) / float(tiers - 1)
		var y := lerpf(height * 0.34, height * 0.93, f)
		var tier_r := radius * lerpf(0.95, 0.24, f)
		var boughs := 7 - int(f * 3.0)
		for b in boughs:
			var a := b * TAU / boughs + t * 0.8 + rng.randf_range(-0.2, 0.2)
			var base := lean * lerpf(0.3, 0.9, f) + Vector3(0, y, 0)
			var tip := base + Vector3(cos(a) * tier_r, -0.12 + f * 0.18, sin(a) * tier_r)
			_add_tube(wood_st, [base, base.lerp(tip, 0.55) + Vector3(0, 0.05, 0), tip], [0.065, 0.04, 0.02], 5, bark)
			for c in 3:
				var p := base.lerp(tip, lerpf(0.42, 1.0, float(c) / 2.0)) + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.08, 0.12), rng.randf_range(-0.16, 0.16))
				var cw := rng.randf_range(1.15, 1.65) * lerpf(1.1, 0.68, f)
				var ao := clampf(lerpf(0.28, 0.98, f) * lerpf(0.75, 1.05, float(c) / 2.0), 0.1, 1.0)
				_add_bowl_card(leaf_st, p, Vector3(cos(a) * 0.35, 0.9, sin(a) * 0.35), Vector2(cw, cw * 0.72), cw * 0.16, rng.randf_range(-0.22, 0.22), Color(1.0, 1.02, 0.95), ao)


static func _build_bamboo(wood_st: SurfaceTool, leaf_st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var culm_col := Color("597c44")
	var culms := 6
	for i in culms:
		var a := i * TAU / culms + rng.randf_range(-0.3, 0.3)
		var rr := rng.randf_range(0.18, 0.68)
		var h := rng.randf_range(3.3, 4.4)
		var bend := Vector3(cos(a) * rng.randf_range(0.2, 0.55), 0, sin(a) * rng.randf_range(0.2, 0.55))
		var base := Vector3(cos(a) * rr, -0.08, sin(a) * rr)
		var p1 := base + bend * 0.2 + Vector3(0, h * 0.35, 0)
		var p2 := base + bend * 0.6 + Vector3(0, h * 0.72, 0)
		var p3 := base + bend + Vector3(0, h, 0)
		_add_tube(wood_st, [base, p1, p2, p3], [0.052, 0.044, 0.034, 0.02], 6, culm_col.lightened(rng.randf_range(-0.08, 0.08)))
		for j in 9:
			var f := rng.randf_range(0.32, 1.0)
			var anchor := base.lerp(p3, f) + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.1, 0.15), rng.randf_range(-0.25, 0.25))
			var la := rng.randf_range(0.0, TAU)
			var out_d := Vector3(cos(la) * 0.75, rng.randf_range(0.35, 0.85), sin(la) * 0.75)
			var sz := rng.randf_range(0.88, 1.32)
			_add_bowl_card(leaf_st, anchor, out_d, Vector2(sz, sz * 0.92), sz * 0.2, rng.randf_range(-0.45, 0.45), Color(0.98, 1.04, 0.92), clampf(f * 0.95, 0.25, 1.0))


static func _build_bush(leaf_st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	# Organic low-spread bush clusters with varied height/tilt instead of uniform pom-poms.
	for i in 12:
		var a := i * 2.39996 + rng.randf_range(-0.35, 0.35)
		var rr := sqrt(float(i + 0.4) / 12.0) * 0.62
		var h_var := rng.randf_range(0.16, 0.42) * (1.0 - rr * 0.32)
		var pos := Vector3(cos(a) * rr, h_var, sin(a) * rr * 0.84)
		var out_d := Vector3(cos(a) * 0.72, 0.56, sin(a) * 0.72)
		var sz := rng.randf_range(0.46, 0.78)
		var ao := clampf(pos.y / 0.52, 0.28, 1.0)
		var tone := rng.randf_range(0.86, 1.04)
		_add_bowl_card(leaf_st, pos, out_d, Vector2(sz * 1.15, sz * 0.78), sz * 0.22, rng.randf_range(-0.55, 0.55), Color(tone * 0.96, tone, tone * 0.94), ao)
