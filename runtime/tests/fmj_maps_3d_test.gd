extends SceneTree
## godot --headless --path game --script res://tests/fmj_maps_3d_test.gd [-- /absolute/report.csv]
const Catalog = preload("res://view/fmj_map_catalog.gd")
const World = preload("res://view/chapter_world_3d.gd")
var failures: Array[String] = []
var total_instances := 0
var total_batches := 0
var total_cells := 0
var total_routes := 0
var total_assets := {}
var invalid := 0
var missing := 0
var readback := 0
var cpu_checked := 0
var report: FileAccess
var content := ChapterContent.new()
var walkable := 0
var blocked := 0
var levels := 0
var neighbours := 0
var packs := {}
var ledge_faces := 0
var skirt_faces := 0


# The dummy renderer discards MultiMesh transforms. Inspect the same instance
# buffers immediately before upload, and read back the GPU versions on Metal.
class Probe:
	extends "res://view/fmj_map_builder_3d.gd"
	var screens := {}
	var support := {}
	var uploads := {}

	func _flush(parent: Node3D) -> void:
		for sector in _parts:
			var chunk: Dictionary = _parts[sector]
			for key in chunk:
				if key == "Screen":
					for t: Transform3D in chunk[key]:
						var footprint := t * _mesh(key).get_aabb()
						var x := roundi(t.origin.x)
						var lo := floori(t.origin.z)
						var hi := ceili(t.origin.z)
						if footprint.position.x < x-.501 or footprint.end.x > x+.501:
							errors.append(record.id+" screen blocks aisle")
						for z in range(lo,hi+1):
							if not _solid_piece(x,z,"folding_screen"):
								errors.append(record.id+" screen outside blocked cell")
							screens[Vector2i(x,z)] = true
				if DisplayServer.get_name() != "headless":
					uploads["%s_%d_%d" % [key, sector.x, sector.y]] = chunk[key]
				if (
					not key.begins_with("Floor_")
					and key not in ["River", "Deep", "Deck", "GraniteStair"]
				):
					continue
				var bounds := _mesh(key).get_aabb()
				for t: Transform3D in chunk[key]:
					var at := Vector2i(roundi(t.origin.x), roundi(t.origin.z))
					if not support.has(at):
						support[at] = {}
					support[at][key] = t * bounds
		super(parent)


class AuditWorld:
	extends "res://view/chapter_world_3d.gd"

	func _make_builder(source: Catalog) -> Builder:
		return Probe.new(source)


func inspect_ground(b: Probe, at: Vector2i, i: int) -> void:
	var id: String = b.record.id
	var c := content.cell(id, at.x, at.y)
	var label := "%s %s" % [id, at]
	check(c == b.record.cells[i], label + " MAP differs from ChapterContent")
	if c.walkable:
		walkable += 1
	else:
		blocked += 1
	var asset: String = b.entries[i].asset
	var parts: Dictionary = b.support.get(at, {})
	var expected := ""
	if asset in b.BRIDGES:
		expected = "Deck"
	elif asset == "stairs":
		expected = "GraniteStair"
	elif asset in ["water", "lotus", "pond_rockery", "ravine_void"]:
		expected = "River"
	elif asset == "chasm_edge" and int(b.record.tile_set) == 8 and not c.walkable:
		expected = "Deep"
	else:
		for part in parts:
			if part.begins_with("Floor_"):
				expected = part
	if not parts.has(expected):
		check(false, label + " missing support " + asset)
		return
	var bounds: AABB = parts[expected]
	var foot := b.position_at(at)
	# Foot anchors on stairs are halfway up the four risers. Deck nails
	# protrude slightly above the boards, so allow 2 cm at the surface.
	var surface := bounds.get_center().y if expected == "GraniteStair" else bounds.end.y
	var centre := bounds.get_center()
	check(absf(centre.x - at.x) < .01 and absf(centre.z - at.y) < .01, label + " off grid")
	check(
		absf(foot.y - surface) < .02,
		"%s %s foot %.3f surface %.3f" % [label, asset, foot.y, surface]
	)
	if c.walkable:
		check(expected != "Deep" and asset != "ravine_void", label + " walk into void")
		# Each undirected edge once. A complete stair tile rises .32.
		for next in [at + Vector2i.RIGHT, at + Vector2i.DOWN]:
			if content.cell(id, next.x, next.y).get("walkable", false):
				neighbours += 1
				var step := absf(foot.y - b.position_at(next).y)
				check(step <= .321, "%s -> %s height jump %.3f" % [label, next, step])
	levels += 1


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func valid(t: Transform3D) -> bool:
	return t.is_finite() and t.basis.determinant() > 0.000001


func inspect_detail(world: World) -> void:
	var map := world.builder.record
	var exterior := int(map.tile_set) in [1, 2, 9]
	var decor := world.get_node_or_null("ExteriorDetail")
	check((decor != null) == exterior and (world.godrays != null) == exterior, map.id + " exterior")
	if not decor:
		return
	check(decor.find_children("InkRidge*", "MeshInstance3D", false, false).size() == 3, map.id + " ridges")
	check(decor.find_children("*", "CollisionObject3D", true, false).is_empty(), map.id + " collision")
	for key in ["SteppedRelief", "RoadSkirt"]:
		var node := decor.get_node_or_null(key) as MeshInstance3D
		if not node:
			check(key == "RoadSkirt", map.id + " missing relief")
			continue
		var vertices := node.mesh.get_faces()
		for i in range(0, vertices.size(), 3):
			var bounds := AABB(vertices[i], Vector3.ZERO).expand(vertices[i+1]).expand(vertices[i+2])
			if key == "SteppedRelief":
				ledge_faces += 1
				if (bounds.end.x <= -.5 or bounds.end.z <= -.5
						or bounds.position.x >= map.width - .5 or bounds.position.z >= map.height - .5):
					continue
			else:
				skirt_faces += 1
				var at := Vector2i(roundi(bounds.position.x), roundi(bounds.position.z))
				if (at == Vector2i(roundi(bounds.end.x), roundi(bounds.end.z))
						and Rect2i(0, 0, map.width, map.height).has_point(at)
						and not map.cells[at.y * int(map.width) + at.x].walkable
						and not world.builder.routes.has(at)):
					continue
			check(false, "%s %s outside decorative footprint %s" % [map.id, key, bounds])
			break


func inspect_map(world: World) -> void:
	inspect_detail(world)
	var b = world.builder
	var map: Dictionary = b.record
	var id: String = map.id
	var count := 0
	var batches := 0
	var meshes := {}
	var routes := 0
	var ground := {}
	var components := {}
	var display := DisplayServer.get_name() != "headless"
	for cell in b.routes:
		check(Rect2i(0, 0, map.width, map.height).has_point(cell), id + " route bounds")
		routes += b.routes[cell].size()
	check(
		b.entries.size() == map.cells.size() and map.cells.size() == int(map.width * map.height),
		id + " cell count"
	)
	for i in b.entries.size():
		var c: Dictionary = map.cells[i]
		var at := Vector2i(c.x, c.y)
		check(
			at.y * int(map.width) + at.x == i and b.position_at(at).is_finite(), id + " coordinate"
		)
		if b.entries[i].asset == "folding_screen":
			check(b.screens.has(at), id+" invisible screen at "+str(at))
		total_assets[b.entries[i].asset] = true
		inspect_ground(b, at, i)
	for node in world.find_children("*", "Node3D", true, false):
		if not valid(node.transform):
			invalid += 1
		if not node is MultiMeshInstance3D:
			continue
		batches += 1
		var mm: MultiMesh = node.multimesh
		var has_mat := node.material_override != null
		if str(node.name).begins_with("Floor_") and has_mat:
			var mat := node.material_override as ShaderMaterial
			check(mat.get_shader_parameter("use_pbr"), id + " PBR disabled")
			var albedo: Texture2D = mat.get_shader_parameter("pbr_albedo")
			var pack := albedo.resource_path.get_file().trim_suffix("_albedo.png")
			packs[pack] = true
			for channel in ["normal", "roughness"]:
				var tex: Texture2D = mat.get_shader_parameter("pbr_" + channel)
				check(tex.resource_path.get_file() == pack + "_" + channel + ".png", id + " PBR mix")
		if not has_mat and mm and mm.mesh and mm.mesh.get_surface_count() > 0:
			has_mat = true
			for s in mm.mesh.get_surface_count():
				if mm.mesh.surface_get_material(s) == null:
					has_mat = false
					break
		if not mm or not mm.mesh or not mm.mesh.get_surface_count() or not has_mat:
			missing += 1
			failures.append(id + " missing mesh/material " + node.name)
			continue
		check(not mm.mesh is QuadMesh, id+" flat object "+node.name)
		meshes[mm.mesh] = true
		var part := str(node.name).rsplit("_", true, 2)[0]
		components[part] = components.get(part, 0) + mm.instance_count
		if part == "Karst":
			var stone := node.material_override as ShaderMaterial
			check(stone != null, id + " missing cliff material")
			if stone:
				var code := stone.shader.code
				check("passage" not in code and "VERTEX.y *=" not in code
						and not stone.get_shader_parameter("foliage"), id + " moving cliff")
				b.reveal_player(Vector3(3, 0, 4), true)
				check(stone.get_shader_parameter("player_focus") == Vector4(3, .76, 4, 1)
						and "VERTEX.z > target.z" in code, id + " cliff focus")
				b.reveal_player(Vector3.ZERO, false)
				check(stone.get_shader_parameter("player_focus").w == 0., id + " stale cliff focus")
		check(
			mm.instance_count > 0 and mm.transform_format == MultiMesh.TRANSFORM_3D,
			id + " empty or 2D batch"
		)
		check(
			mm.mesh.get_aabb().is_finite() and mm.mesh.get_aabb().has_surface(),
			id + " invalid mesh bounds"
		)
		var terrain := (
			str(node.name).begins_with("Floor_")
			or str(node.name).begins_with("River_")
			or str(node.name).begins_with("Deep_")
		)
		if display:
			var uploaded: Array = b.uploads.get(str(node.name), [])
			check(uploaded.size() == mm.instance_count, id + " batch mismatch " + str(node.name))
			for i in mm.instance_count:
				var t: Transform3D = mm.get_instance_transform(i)
				readback += 1
				if not valid(t) or i >= uploaded.size() or not t.is_equal_approx(uploaded[i]):
					invalid += 1
					failures.append("%s %s transform %d" % [id, node.name, i])
				if terrain:
					ground[Vector2i(roundi(t.origin.x), roundi(t.origin.z))] = true
		count += mm.instance_count
	var fixtures := {
		"2:1:1": ["Sanqing", 1],
		"2:1:44": ["Sanqing", 1],
		"2:2:21": ["TeaTable", 3],
		"2:2:22": ["TeaTable", 5],
		"2:3:11": ["Inlay_bagua_floor", 3],
		"2:2:7": ["Altar", 3]
	}
	if fixtures.has(id):
		var expected: Array = fixtures[id]
		check(
			components.get(expected[0]) == expected[1],
			id + " repeated " + expected[0] + " " + str(components)
		)
	if display:
		for c in map.cells:
			check(ground.has(Vector2i(c.x, c.y)), id + " missing ground")
	check(
		b.checked_transforms == count and batches == b.batches and count == b.instances,
		id + " placement totals"
	)
	cpu_checked += b.checked_transforms
	check(world.camera.current and world.sun.shadow_enabled, id + " camera or shadow")
	check(
		world.find_children("*", "OmniLight3D", true, false).size() == b.lights.size(),
		id + " lights"
	)
	var row := PackedStringArray(
		[
			id,
			map.name,
			str(int(map.tile_set)),
			str(map.cells.size()),
			str(meshes.size()),
			str(batches),
			str(count),
			str(b.lights.size()),
			str(routes)
		]
	)
	if report:
		report.store_csv_line(row)
	print(",".join(row))
	total_instances += count
	total_batches += batches
	total_cells += map.cells.size()
	total_routes += routes


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		report = FileAccess.open(args[0], FileAccess.WRITE)
		if not report:
			push_error("Cannot open report")
			quit(1)
			return
		report.store_line("map,name,tile_set,cells,meshes,batches,instances,lights,exits")
	check(content.load_file("res://data/game/classic.json").ok, "classic.json")
	var catalog := Catalog.new()
	# The WebGL profile decodes 16- and 32-bit imported indices. Check the
	# rebuilt arrays before sending them to a browser or an actual GPU.
	for key in Catalog.WEB_LOD:
		var source: ArrayMesh = catalog.meshes[key]
		var reduced := Catalog.compact(source, Catalog.WEB_LOD[key])
		var arrays := reduced.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		check(
			(
				indices.size() > 0
				and indices.size() % 3 == 0
				and indices.size() < source.surface_get_array_index_len(0)
			),
			key + " LOD reduction"
		)
		check(
			arrays[Mesh.ARRAY_COLOR].size() == count and arrays[Mesh.ARRAY_NORMAL].size() == count,
			key + " LOD attributes"
		)
		for vertex in indices:
			if vertex < 0 or vertex >= count:
				check(false, key + " LOD index")
				break
		print(
			"Web LOD ",
			key,
			" ",
			source.surface_get_array_index_len(0) / 3,
			" -> ",
			indices.size() / 3
		)
	var sets := {}
	var inspected := 0
	check(catalog.maps.size() == 83, "MAP count")
	for id in catalog.maps:
		var world := AuditWorld.new()
		root.add_child(world)
		var built := world.build(catalog, id)
		invalid += world.builder.invalid_transforms
		if built:
			sets[int(world.builder.record.tile_set)] = true
			inspect_map(world)
			inspected += 1
			if id == "2:1:1":
				check(world.place_actor("3:1:1", Vector2i(22, 39)) != null, "hero frame")
				check(world.place_chest({"resource": "3:4:9", "x": 22, "y": 37}) != null, "chest")
				check(
					world.place_chest({"resource": "3:4:18", "hidden": true}) == null,
					"hidden chest"
				)
			if id == "2:1:4":
				check(world.builder.entries[1 * 32 + 15].asset == "ravine_void", "blocked override")
				check(world.builder.entries[15].asset == "path", "walkable override")
			if id == "2:1:43":
				check(world.rain != null, "rain")
		else:
			failures.append(id + " assembly " + str(world.builder.errors))
			missing += world.builder.errors.size() - world.builder.invalid_transforms
		world.free()
		if inspected % 10 == 0:
			await process_frame
	for key in total_assets:
		check(catalog.texture(key) != null, "atlas " + key)
	check(sets.size() == 8 and sets.has_all([1, 2, 3, 5, 6, 7, 8, 9]), "TIL coverage")
	check(
		inspected == 83 and total_cells == 41292 and total_assets.size() == 128,
		"MAP/asset coverage"
	)
	check(total_routes == 659, "lost route branches")
	check(catalog.errors.is_empty(), str(catalog.errors))
	check(
		(
			cpu_checked == total_instances
			and (DisplayServer.get_name() == "headless" or readback == cpu_checked)
		),
		"incomplete transform audit"
	)
	check(invalid == 0 and missing == 0, "mesh/transform failures")
	check(levels == total_cells and walkable + blocked == levels, "height coverage")
	# Catch lost routes even if both MAP indexes were changed together.
	check(walkable == 28236 and blocked == 13056 and neighbours == 43936, "walk grid changed")
	print(
		(
			"ground walkable=%d blocked=%d heights=%d neighbours=%d"
			% [walkable, blocked, levels, neighbours]
		)
	)
	if report:
		report.close()
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "orphan nodes %d" % orphans)
	check(packs.size() == 8 and ledge_faces > 0 and skirt_faces > 0, "terrain detail coverage")
	print("terrain packs=%d relief_triangles=%d skirt_triangles=%d orphans=%d" % [
		packs.size(), ledge_faces, skirt_faces, orphans])
	for error in failures:
		push_error(error)
	print(
		"backend=%s cpu_checked=%d readback=%d" % [DisplayServer.get_name(), cpu_checked, readback]
	)
	print(
		(
			(
				"maps=%d sets=%d cells=%d assets=%d exits=%d batches=%d "
				+ "instances=%d missing=%d invalid=%d failures=%d"
			)
			% [
				inspected,
				sets.size(),
				total_cells,
				total_assets.size(),
				total_routes,
				total_batches,
				total_instances,
				missing,
				invalid,
				failures.size()
			]
		)
	)
	if failures.is_empty():
		print("FMJ_MAPS_3D_PASS")
	quit(0 if failures.is_empty() else 1)
