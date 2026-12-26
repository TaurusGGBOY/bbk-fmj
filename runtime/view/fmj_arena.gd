extends "res://view/chapter_world_3d.gd"
## The battle has its own camera, lights and ground. No MAP cells, collision or
## scenery are inherited from the player's current position.
const CLEAR := Rect2(-6.35, -3.7, 12.7, 7.4)
const FOLIAGE_CARDS = preload("res://view/fmj_foliage_cards.gd")
const NAMES := {
	"court": "道观庭院",
	"grove": "山道竹林",
	"pier": "浮桥水岸",
	"town": "城镇街巷",
	"cave": "洞窟地宫",
	"wild": "荒野坟场",
	"hall": "室内大堂"
}
var biome := ""
var bounds: Array[AABB] = []
var floor_mesh: MeshInstance3D
var _rng := RandomNumberGenerator.new()


static func ecology(record: Dictionary) -> String:
	return Builder.ecology(record)


static func spot(side: String, slot: int, count: int) -> Vector3:
	var lane := float(slot) - .5 * (count - 1)
	var sign_x := -1. if side == "party" else 1.
	return Vector3(sign_x * (2.72 + absf(lane) * 2.25), 0., lane * (4.65 if count == 2 else 2.75))


func prepare(catalog: Catalog, id: String) -> void:
	builder = Builder.new(catalog)
	builder.record = catalog.maps[id]
	biome = ecology(builder.record)
	var variant_key: Variant = SPECIAL.get(id, int(builder.record.tile_set))
	if biome == "wild":
		variant_key = "grave"
	profile = PROFILES[variant_key]
	_rng.seed = int(builder.record.absolute_offset)
	floor_mesh = _plane(38., 8.4 if biome == "pier" else 38., 0.)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = preload("res://view/fmj_arena_floor.gdshader")
	builder.bind_pbr(floor_mat)
	var key: String = {
		"court": "stone_floor",
		"grove": "path_plain",
		"cave": "cave_plain",
		"wild": "earth",
		"town": "flagstone",
		"hall": "wood_floor",
		"pier": "wood_floor"
	}[biome]
	floor_mat.set_shader_parameter("paint", catalog.texture(key))
	floor_mat.set_shader_parameter("wood", biome in ["pier", "hall"])
	floor_mat.set_shader_parameter("inlay", biome == "court")
	floor_mat.set_shader_parameter("dirt", biome in ["wild", "grove"])
	floor_mat.set_shader_parameter("wet", profile[6])
	floor_mesh.material_override = floor_mat
	match biome:
		"court":
			_prop("Sanqing", 0, -8.9, .91)
			_prop("Steps", 0, -5.55, 1.)
			for side in [-1, 1]:
				_prop("Guardian", 3.12 * side, -4.85, .96)
				_prop("Maple", 6.9 * side, -6.7, 1.05)
				_prop("Pine", 10. * side, -3., 1.05)
				for i in 6:
					_prop("Railing", (4. + i) * side, -4.38, 1.)
		"grove":
			for i in 32:
				_prop(
					"BambooGrove",
					_rng.randf_range(-12., 12.),
					_rng.randf_range(-11., -5.6),
					_rng.randf_range(.8, 1.42),
					_rng.randf_range(-.45, .45)
				)
			for side in [-1, 1]:
				_prop("Crag", 4.1 * side, -5., 1.09)
				_prop("BambooGrove", 8.6 * side, -1., 1.13)
			_prop("Marker", -2.4, -4.55, .84)
		"pier":
			var pool := _plane(44., 44., -.56)
			pool.material_override = builder._material("River")
			for i in range(-11, 12):
				_prop("Rope", i, -4.05, .95)
			for side in [-1, 1]:
				_prop("Skiff", side * 5.4, -8., .86, 1.25, -.89)
				_prop("Lamp", side * 6.72, -3.95, 1.)
				_prop("Pine", side * 7., -12., 1.6)
			for i in range(-6, 7):
				_prop("Shore", 2. * i, -11. - _rng.randf(), 1.65, 0., -.8)
		"town":
			_prop("MoonBridge", 0, -9., 1.2)
			for side in [-1, 1]:
				_prop("TileHouse", 5.6 * side, -8.3, 1.)
				_prop("Booth", 4.4 * side, -4.92, .88)
				_prop("Lantern", 2.36 * side, -4.53, 1.)
				_prop("Inn", 11. * side, -2., 1., -side * PI * .5)
				_prop("Maple", 1.9 * side, -9.7, .86)
			_prop("Well", -6.85, -4.93, .74)
			_prop("WineRack", 7.2, -5.5, .82)
		"wild":
			for i in 18:
				_prop(
					"WinterTree",
					_rng.randf_range(-10., 10.),
					_rng.randf_range(-11., -6.),
					_rng.randf_range(.88, 1.47)
				)
			var graves := id in ["2:1:7", "2:1:32"]
			for i in range(-4, 5):
				_prop(
					"Headstone" if graves else "Bush",
					i * 1.73,
					-4.9 - _rng.randf(),
					_rng.randf_range(.56, 1.08),
					_rng.randf_range(-.38, .38)
				)
			_prop("Stele" if graves else "Crag", 1.1, -5.6, 1.48)
		"cave":
			for row in 2:
				for i in range(-8, 9):
					_prop("Karst", i * 1.4, -6.4 - row * 3., _rng.randf_range(1.28, 2.4) + row * .6)
			_prop("CavePortal", 0, -5.25, 1.15)
			for side in [-1, 1]:
				_prop("Pillar", 5.85 * side, -5.2, 1.32)
				_prop("Torch", 3.1 * side, -4.3, 1.08)
				for i in 6:
					_prop("Karst", 8.93 * side, i * 1.8 - 4.6, 1.48)
		"hall":
			for i in range(-3, 4):
				_prop("Window", 4. * i, -5.98, 1.35)
			_prop("Furnace" if id == "2:2:6" else "Altar", 0, -4.9, 1.02)
			for side in [-1, 1]:
				_prop("Cabinet", 5.35 * side, -5., 1.12)
				_prop("Lamp", 2.66 * side, -4.33, 1.14)
				_prop("Screen", 8. * side, 0., 1.25, -side * 1.1)
	_edges()
	_lighting()
	if not _web:
		sun.shadow_blur = 2.6
		if camera.environment:
			camera.environment.ambient_light_energy *= 1.18
	_optics()
	camera.fov = 19.5
	if camera.attributes:
		camera.attributes.dof_blur_far_distance = 29.7
		camera.attributes.dof_blur_amount = .079
	track(Vector3(0, .12, .15), 32.)


func _edges() -> void:
	for side in [-1, 1]:
		if biome in ["cave", "hall", "town", "pier"]:
			for x in [2.9, 6.4]:
				builder.lights.append(Vector3(x * side, 1.7, -3.74))
			if biome != "town":
				builder.lights.append(Vector3(5.6 * side, 2.2, 1.3))
		if biome == "court":
			_prop("Lamp", side * 5.8, -4.02, .93)
			_prop("Bush", side * 6.83, -3.99, .85)
		if biome in ["hall", "pier"]:
			for i in range(4):
				_prop("Vessel" if biome == "hall" else "Spar", side * (6.7 + i), 4., 1.2)
			continue
		var rocky := biome == "cave"
		for i in 50:
			var x := _rng.randf_range(0., 9.)
			var z := (
				_rng.randf_range(5.78 if rocky and i % 2 else 4.45, 7.7) * (1. if i % 2 else -1.)
			)
			if z < 0 and biome in ["court", "town"]:
				continue
			var key: String = (
				("Scree" if rocky else "Fern") if i % 4 else ("Crag" if rocky else "Bush")
			)
			_prop(key, side * x, z, _rng.randf_range(.41, .94), _rng.randf_range(0., TAU))
		for i in 24:
			_prop(
				"Scree" if rocky else "Sedge",
				side * _rng.randf_range(6.95, 8.5),
				_rng.randf_range(-4., 4.),
				.85
			)
		if not rocky:
			_prop("Maple" if biome in ["town", "court"] else "Pine", side * 9.5, 4.9, 1.)


func _plane(w: float, d: float, y: float) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, d)
	surface.mesh = plane
	surface.position.y = y
	add_child(surface)
	return surface


func _prop(key: String, x: float, z: float, s: float, yaw := 0., base := 0.) -> void:
	var obj := MeshInstance3D.new()
	if not _web and FOLIAGE_CARDS.supports(key):
		var leaf_mesh := FOLIAGE_CARDS.build_mesh(key)
		var leaf_mat := FOLIAGE_CARDS.make_leaf_material(key, 0.72 if biome in ["cave", "hall", "pier"] else 0.14)
		FOLIAGE_CARDS.apply_materials(leaf_mesh, key, leaf_mat)
		obj.mesh = leaf_mesh
	else:
		obj.mesh = builder.catalog.meshes[key]
		obj.material_override = builder._material(key)
	obj.rotation.y = yaw
	obj.scale = Vector3.ONE * s
	var box := obj.transform * obj.get_aabb()
	obj.position = Vector3(x - box.get_center().x, base - box.position.y, z - box.get_center().z)
	# Reserve the entire floor even for animated and unusually large props.
	var ex := box.size * .5
	if absf(x) < CLEAR.end.x + ex.x and absf(z) < CLEAR.end.y + ex.z:
		if absf(z) > 3.7:
			obj.position.z += signf(z) * (CLEAR.end.y + ex.z + .06 - absf(z))
		else:
			obj.position.x += signf(x) * (CLEAR.end.x + ex.x + .12 - absf(x))
	bounds.append(obj.transform * obj.get_aabb())
	add_child(obj)
