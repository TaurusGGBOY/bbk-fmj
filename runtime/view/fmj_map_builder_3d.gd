class_name FMJMapBuilder3D
extends RefCounted
## Compile a single MAP in local coordinates. Integer X/Z are original cell centres.
const Catalog = preload("res://view/fmj_map_catalog.gd")
const SURFACE = preload("res://view/surface.gdshader")
const TerrainDetail = preload("res://view/fmj_terrain_detail.gd")
const GROUND = preload("res://view/fmj_ground.gdshader")
const WATER = preload("res://view/river.gdshader")
const FOLIAGE_CARDS = preload("res://view/fmj_foliage_cards.gd")
const GREEN := [
	"Fern",
	"Cypress",
	"BambooGrove",
	"Pine",
	"Maple",
	"Bush",
	"Laurel",
	"Reed",
	"Wildflowers",
	"Sedge",
	"Lotus"
]
const TIMBER := ["Deck", "Rope", "Pier", "Counter", "TeaTable", "Fence", "Bed", "CanopyBed"]
const FOCUS_OCCLUDERS := ["Cypress", "BambooGrove", "Pine", "Maple", "Bush", "Laurel", "WinterTree", "Karst"]
const FLOORS := [
	"stone_floor", "flagstone", "wood_floor", "woven_mat", "cave_floor", "earth", "path", "grass"
]
const BRIDGES := ["bridge_horizontal", "bridge_vertical", "village_bridge_ns", "city_bridge_floor"]
const WET_TILES := ["water", "lotus", "pond_rockery", "ravine_void"]
const SHOP := {
	"shop_sign_inn_left": "客 栈",
	"shop_sign_medicine": "药",
	"shop_sign_general": "杂 货",
	"shop_sign_pawn": "当",
	"shop_sign_weapon": "兵 器"
}
const PROPS := {
	"guardian_statue": ["Guardian", .91],
	"stone_table": ["TeaTable", 1.13],
	"well": ["Well", .86],
	"grave_tablet": ["Stele", .86],
	"grave_side": ["Headstone", .75, 1.57],
	"grave_round": ["Headstone", .79],
	"fallen_branch": ["WinterTree", .88],
	"lotus": ["Lotus", 1.2],
	"pond_rockery": ["Shore", .69],
	"bed": ["Bed", .91],
	"canopy_bed": ["CanopyBed", 1.08],
	"cushion": ["Seat", .84],
	"bucket": ["Pail", .94],
	"wall_scroll": ["Silk", 1.0],
	"wall_painting": ["Landscape", 1.0],
	"pedestal_ornament": ["Finial", 1.],
	"plant_table": ["PlantStand", 1.13],
	"food_basket": ["Fruit", .96],
	"basket": ["Trug", .95],
	"basket_tile": ["Trug", .85],
	"storage_basket": ["Hamper", 1.],
	"firewood": ["Logs", 1.],
	"stove": ["Hearth", 1.],
	"hanging_utensils": ["Utensils", 1.],
	"potted_herb": ["Orchid", 1.],
	"potted_herb_small": ["Orchid", .72],
	"offering_bowl": ["Offering", .85],
	"kitchen_pantry": ["Pantry", 1.],
	"weapon_wall_display": ["SwordRack", 1.],
	"armor_wall_display": ["Armour", 1.],
	"dining_seat_left": ["Seat", .92],
	"dining_seat_right": ["Seat", .92, PI],
	"cave_arch_tile": ["Portal", 1.],
	"ch67_wall_passage": ["Portal", 1.],
	"stairs_diagonal_tile": ["StoneFlight", .73, PI/4],
	"stairs_diagonal_tile_mirrored": ["StoneFlight", .73, -PI/4],
	"house_side_table": ["TeaTable", .62],
	"inn_dining_set": ["TeaTable", 1.04],
	"inn_wine_jar": ["Vessel", 1.52],
	"cabinet": ["Cabinet", .68],
	"shelf": ["Cabinet", 1.0],
	"ch45_old_house_shelf": ["Cabinet", 1.08],
	"large_jar": ["Vessel", 1.26],
	"jar": ["Vessel", .83],
	"jar_tile": ["Vessel", .82],
	"hanging_gourd": ["Gourd", 1.1],
	"incense_burner": ["Furnace", .72],
	"deity_statue_left": ["Immortal", .86],
	"deity_statue_center": ["Immortal", 1.05],
	"deity_statue_right": ["Immortal", .86],
	"hall_armchair": ["Seat", 1.14],
	"village_hut": ["Farmhouse", .53],
	"rural_sign_gate": ["Arch", .69],
	"observation_pavilion": ["Sanqing", .82],
	"cave_entry_pavilion": ["Arch", .97],
	"cave_mouth": ["CavePortal", .6],
	"city_gate_lantern": ["Lantern", .79],
	"city_stone_lantern": ["Lantern", .78],
	"ch67_courtyard_cylinder": ["Baluster", 1.22]
}
const DEFAULT_FLOOR := {
	1: "stone_floor",
	2: "path",
	3: "wood_floor",
	5: "stone_floor",
	6: "stone_floor",
	7: "stone_floor",
	8: "cave_floor",
	9: "earth"
}

var gate: Node3D
var catalog: Catalog
var record: Dictionary
var routes: Dictionary
var errors: Array[String] = []
var lights: Array[Vector3] = []
var entries: Array[Dictionary] = []
var heights := PackedFloat32Array()
var instances := 0
var invalid_transforms := 0
var checked_transforms := 0
var batches := 0
var _width: int
var _height: int
var _set: int
var _id: String
var _wet: float
var _coverage: Texture2D
var _bank_floor := ""
var _parts := {}
var _web := OS.has_feature("web")
const DETAIL := [
	"Fern",
	"Wildflowers",
	"Sedge",
	"Reed",
	"Lotus",
	"Bush",
	"River",
	"Deep",
	"Scree",
	"Petals",
	"Gravel"
]
var _materials := {}
var _occluders: Array[ShaderMaterial] = []
var _ridges: Array[ShaderMaterial] = []
var _geometry := {}
var _anchors := {}
var _labels := []
var _detail := RandomNumberGenerator.new()
var _rng := RandomNumberGenerator.new()


func _init(source: Catalog) -> void:
	catalog = source


static func ecology(record: Dictionary) -> String:
	match str(record.id):
		"2:1:4", "2:1:8", "2:1:10", "2:1:11", "2:1:45":
			return "pier"
		"2:1:23", "2:1:24", "2:1:31", "2:1:37", "2:1:39", "2:1:42", "2:1:43":
			return "town"
		"2:1:36":
			return "court"
	match int(record.tile_set):
		1:
			return "court"
		2:
			return "grove"
		3, 5, 6, 7:
			return "hall"
		8:
			return "cave"
		_:
			return "wild"


# The two graveyards share wild battle staging but use cooler slate underfoot.
func bind_pbr(mat: ShaderMaterial) -> void:
	var pack := ecology(record)
	if pack == "grove":
		pack = "meadow"
	elif record.id in ["2:1:7", "2:1:32"]:
		pack = "grave"
	for channel in ["albedo", "normal", "roughness"]:
		var path := "res://assets/hd2d/textures/pbr/%s_%s.png" % [pack, channel]
		var texture := load(path) as Texture2D
		if not texture:
			errors.append("Missing PBR texture " + path)
			return
		mat.set_shader_parameter("pbr_" + channel, texture)
	mat.set_shader_parameter("use_pbr", true)


func set_debug_pbr(enabled: bool) -> void:
	for mat in _materials.values():
		if mat is ShaderMaterial and mat.shader == GROUND:
			mat.set_shader_parameter("debug_pbr", enabled)


func assemble(parent: Node3D, id: String, wet := 0.0) -> bool:
	record = catalog.maps.get(id, {})
	if record.is_empty() or not entries.is_empty():
		errors.append("Expected one known MAP per builder: " + id)
		return false
	_id = id
	_wet = wet
	_set = int(record.tile_set)
	_width = int(record.width)
	_height = int(record.height)
	routes = catalog.exits.get(id, {})
	_rng.seed = int(record.absolute_offset)
	_detail.seed = int(record.resource[1]) * 256 + int(record.resource[2])
	var mask := Image.create(_width, _height, false, Image.FORMAT_RGBA8)
	for c in record.cells:
		var entry := catalog.resolve(record, c)
		if not entry.has("asset"):
			errors.append("%s unmapped tile %s" % [id, c.tile])
			return false
		entries.append(entry)
		var grass: bool = (
			entry.asset in ["grass", "flowers", "dry_grass", "bamboo", "tree", "hedge", "shrub"]
		)
		var amount := 1. if grass else 0.
		if _set in [2, 9] and not grass and entry.asset not in ["flagstone", "water"]:
			amount = .11 if c.walkable else .47
		# One filtered texel per MAP cell: turf, channel, light spill, solid rim.
		var channel := float(entry.asset in WET_TILES or entry.asset in BRIDGES)
		if _id == "2:1:4" and c.y >= 8 and c.x <= 20 and c.walkable:
			amount = .9 if c.y == _height - 1 else .2 + .14 * sin(c.x + c.y)
		mask.set_pixel(c.x, c.y, Color(amount, channel, 0, float(not c.walkable)))
		heights.append(_level(c.x, c.y, entry.asset))
	_index_modules()
	for i in entries.size():
		var c: Dictionary = record.cells[i]
		var p := Vector3(c.x, heights[i], c.y)
		_terrain(c, entries[i], p)
		_feature(c, entries[i], p)
	_landmarks()
	_mark_boundaries()
	_support_edges()
	# Project lanterns towards the foreground and let the water and paving
	# shaders break up the reflection. No per-pixel loop over all lights.
	for lamp in lights:
		var cx := roundi(lamp.x)
		var cz := roundi(lamp.z)
		for x in range(maxi(cx - 1, 0), mini(cx + 2, _width)):
			for z in range(maxi(cz - 1, 0), mini(cz + 5, _height)):
				var value := mask.get_pixel(x, z)
				var offset := Vector2((x - lamp.x) * 1.45, (z - lamp.z - 1.1) * .55)
				value.b = maxf(value.b, exp(-offset.length_squared()))
				mask.set_pixel(x, z, value)
	_coverage = ImageTexture.create_from_image(mask)
	_flush(parent)
	if _set in [1, 2, 9]:
		_exterior(parent)
	if id == "2:1:1":
		# The three CREATEBOX fragments form one structure. Keep its batches
		# separate from the temple so a session can hide it between scripts.
		gate = Node3D.new()
		gate.name = "PalaceGate"
		parent.add_child(gate)
		_add("Paifang", Vector3(22.5, 0, 42), Vector3.ONE * 1.21)
		_add("Plaque", Vector3(22.5, 3.16, 43.52))
		_sign("三清宫", Vector3(22.5, 3.16, 43.62), .41)
		_flush(gate)
	return errors.is_empty() and catalog.errors.is_empty()


func _exterior(parent: Node3D) -> void:
	var decor := Node3D.new()
	decor.name = "ExteriorDetail"
	parent.add_child(decor)
	var detail := TerrainDetail.new()
	var has_skirt := false
	for i in entries.size():
		var c: Dictionary = record.cells[i]
		var at := Vector2i(c.x, c.y)
		var key: String = entries[i].asset
		if int(c.event) or routes.has(at) or key in WET_TILES or key in BRIDGES or key == "stairs":
			continue
		var wall := key in ["wall", "wall_cap", "brick_wall", "city_wall_vertical",
			"village_fence_h", "village_fence_v", "temple_facade", "regional_house_wall"]
		var verge := key in ["grass", "flowers", "dry_grass", "bamboo", "tree", "hedge",
			"shrub", "rock", "cliff", "earth", "path"]
		var p := position_at(at)
		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = at + dir
			var neighbour := _key(next.x, next.y)
			var outward := Vector3(dir.x, 0, dir.y)
			var shade := .5 + .49 * sin(at.x * 2.1 + at.y * .86 + dir.x * 5.)
			if neighbour.is_empty():
				# Front ledges descend away from the camera. Leave the gorge and sea open.
				if key != "chasm_edge" and not (_id == "2:1:4" and at.y == 0):
					detail.terrace(p + outward * .5, outward, dir.y <= 0 and not c.walkable, shade)
			elif not c.walkable and (wall or verge) and neighbour in FLOORS:
				var j := next.y * _width + next.x
				if record.cells[j].walkable and absf(heights[j] - p.y) < .02:
					detail.border(p, outward, shade, wall)
					has_skirt = true
	detail.finish(decor, has_skirt)
	_mountains(decor)


func _mountains(parent: Node3D) -> void:
	# With the field camera pitched down 33 degrees, a plane behind the entire
	# apron would be above the frame. Stagger the ridges in the north ravine.
	var quad := QuadMesh.new()
	quad.size = Vector2(_width + 48., 6.)
	for layer in 3:
		var ink := ShaderMaterial.new()
		ink.shader = preload("res://view/shaders/ink_mountains.gdshader")
		ink.set_shader_parameter("layer_index", float(layer))
		ink.render_priority = -2 - layer
		_ridges.append(ink)
		var ridge := MeshInstance3D.new()
		ridge.name = "InkRidge%d" % layer
		ridge.mesh = quad
		ridge.material_override = ink
		ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ridge.position = Vector3((_width - 1) * .5, -.81 + .15 * layer, -2.85 - 1.55 * layer)
		parent.add_child(ridge)


func set_mist(color: Color) -> void:
	for ridge in _ridges:
		ridge.set_shader_parameter("haze_color", color)


func position_at(at: Vector2i) -> Vector3:
	return Vector3(at.x, heights[at.y * _width + at.x], at.y)


func _key(x: int, z: int) -> String:
	if x < 0 or z < 0 or x >= _width or z >= _height:
		return ""
	return entries[z * _width + x].asset


func _level(x: int, z: int, key: String) -> float:
	if _id == "2:1:4":
		# The upper and lower banks are separate walkable components.
		# Follow each bank to its ends, including the cliff-painted cells.
		if z == 0 or (z >= 8 and x <= 20) or (z == 7 and x <= 5):
			if record.cells[z * _width + x].walkable:
				return -3.6
	if _id == "2:1:1" and absf(x - 22.5) <= clampf(z - 6.5, 4.5, 7.5):
		return clampf(13.5 - z, 0, 4) * .32
	if key == "stairs":
		return .16
	if key in ["water", "lotus", "pond_rockery"]:
		return -.32
	if _set == 8 and key == "chasm_edge":
		# The shelf at 2:3:4 (5,4) shares the pit tile but is walkable.
		return 0. if record.cells[z * _width + x].walkable else -4.
	if key == "ravine_void":
		return -3.6
	return 0.


func _terrain(c: Dictionary, entry: Dictionary, p: Vector3) -> void:
	var key: String = entry.asset
	var ground: String = entry.get("base_asset", "")
	if key in FLOORS:
		ground = key
	if key in ["water", "lotus", "pond_rockery", "village_bridge_ns"]:
		_add("River", Vector3(p.x, -.32, p.z))
		return
	if p.y < -2 and c.walkable:
		_add("Floor_path", p - Vector3.UP * 2., Vector3(1, 4, 1))
		# Keep centres clear even when the source art is a cliff.
		var angle: float = sin(c.x * 1.37 + c.y * 2.76) * 53.
		var fringe := p + Vector3(.44 * cos(angle), 0, .44 * sin(angle))
		if sin(angle) > -.35:
			_add("Fern", fringe, Vector3.ONE * .76, angle)
		if cos(angle) > .65:
			_add("Scree", fringe, Vector3(.54, .31, .58), angle)
		return
	if key in BRIDGES or p.y < -2:
		if _set == 2:
			_add("River", Vector3(p.x, -3.6, p.z))
		else:
			_add("Deep", Vector3(p.x, -4, p.z))
		return
	if ground not in FLOORS:
		ground = DEFAULT_FLOOR[_set]
	if key in ["bamboo", "flowers", "dry_grass", "grass"]:
		ground = "path"
	if key == "pond_border":
		ground = "flagstone"
	if _set == 2 and key == "rock":
		ground = "path"
	if key == "cave_entrance":
		ground = "path"
	if key == "stairs":
		_add("GraniteStair", p - Vector3.UP * .16)
		p.y -= .16
	_add("Floor_" + ground, p - Vector3.UP * 2., Vector3(1, 4, 1))
	if _set in [1, 9] and key in ["flagstone", "earth", "stone_floor"] and _detail.randf() < .12:
		_add("Petals", p, Vector3.ONE * _detail.randf_range(.61, 1.1), _detail.randf() * TAU)
	if ground in ["path", "earth"] and key not in BRIDGES:
		if _detail.randf() < .41 and key == "path":
			_add("Gravel", p, Vector3.ONE * _detail.randf_range(.5, .98), _detail.randf() * TAU)
		if key in ["flowers", "dry_grass", "grass", "bamboo"] and _detail.randf() < .56:
			_add("Fern", p, Vector3.ONE * _detail.randf_range(.54, 1.02), _detail.randf() * TAU)
		var edge := not bool(c.walkable) or key in ["flowers", "grass", "dry_grass"]
		if key == "flowers" or (edge and _rng.randf() < .16):
			_scatter("Wildflowers", p, .64, 1.13)
		elif edge or _rng.randf() < .14:
			_scatter("Sedge", p, .36, .99 if edge else .46)
		if _id == "2:1:2" and not c.walkable and key in ["grass", "dry_grass"]:
			if c.y <= 2 or c.y >= 13:
				if int(c.x + c.y) % 3 == 0 and (c.y < 13 or int(c.x) not in range(8, 18)):
					_scatter(
						["Pine", "Laurel", "Maple", "BambooGrove"][_rng.randi_range(0, 3)],
						p,
						.77,
						1.16
					)
			elif int(c.x) in [4, 7, 23] and int(c.y) % 3 == 0:
				_scatter("BambooGrove", p, .64, .94)
			elif _rng.randf() < .43:
				_scatter("Bush", p, .56, 1.05)


func _feature(c: Dictionary, entry: Dictionary, p: Vector3) -> void:
	var key: String = entry.asset
	var x := int(c.x)
	var z := int(c.y)
	if p.y < -2. and c.walkable:
		return
	if key in FLOORS or key in ["flowers", "dry_grass", "water", "stairs", "ravine_void"]:
		return
	if key in BRIDGES:
		_bridge(p, key, int(c.tile))
		return
	# Several TILs reuse the canopy or upper facade on walkable ground.
	# A full-height wall there would run straight through the player.
	if c.walkable and key in ["wood_frame", "wood_wall_panel", "wall", "brick_wall",
			"city_wall_vertical", "wall_cap", "village_fence_h", "village_fence_v",
			"shop_counter", "shop_counter_vertical_tile", "round_post", "stone_column"]:
		return
	match key:
		"folding_screen":
			_screen(x, z, p)
		"steam":
			# The old steam tile sat above the stove.
			_add("Vessel", p + Vector3.UP * .77, Vector3.ONE * .45)
		"cliff", "cliff_edge", "rock", "rock_wall_tile", "stone_niche", "chasm_edge":
			_rock(p, key)
		"tree":
			if (
				int(c.tile) in [8, 24, 109]
				and _key(x, z + 1) != "tree"
				and (_id != "2:1:45" or x > 12)
			):
				var bare := int(c.tile) == 24 or _id in ["2:1:7", "2:1:32", "2:1:35"]
				var species := (
					"WinterTree" if bare else ("Maple" if _rng.randf() < .24 else "Laurel")
				)
				if bare and int(c.tile) != 24 and x % 4 == 0:
					species = "Cypress"
				_scatter(species, p, .62, 1.1)
		"bamboo":
			if _key(x, z + 1) != "bamboo" or (x + z) % 3 == 0:
				if _key(x, z - 1) == "path" or (_id == "2:1:3" and z >= 12):
					_scatter("BambooGrove", p, .22, .36)
				else:
					_scatter("BambooGrove", p, .74, 1.16)
		"hedge", "shrub", "shrub_tile":
			_shrub_cluster(p)
		"village_fence_h", "village_fence_v":
			_add("Fence", p, Vector3.ONE, PI / 2 if key.ends_with("_v") else 0.)
		"temple_facade":
			_house(c, p)
		"regional_house_wall", "regional_door_open", "regional_door_closed":
			pass  # Part of the façade generated from the top left of its roof.
		"roof", "wall_cap", "wall", "brick_wall", "city_wall_vertical", "wood_frame", "wood_wall_panel":
			_wall(x, z, key, p)
		"stone_column", "round_post", "stone_pedestal":
			if key != "stone_column" or int(c.tile) == 56 or (z < 8 and z % 2 == 0):
				_add("Baluster", p, Vector3.ONE * (.82 if key == "stone_column" else 1.04))
			if key == "stone_column" and z < 8:
				_add("Railing", p, Vector3.ONE, PI / 2)
		"pond_border":
			_add("Shore", p - Vector3.UP * .23, Vector3(.34, .51, .49))
		"shop_counter", "shop_counter_vertical_tile":
			if _key(x, z + 1) != key or _key(x + 1, z) != key and _key(x - 1, z) != key:
				_add("Counter", p)
		"inn_tableware":
			pass  # TeaTable includes its own bowls on the tabletop.
		"rubble", "rubble_tile":
			_scatter("Stone", p, .09, .22)
		"furniture_shadow", "ch45_furniture_cast_shadow":
			pass  # SSAO and dynamic cast shadows replace the baked floor marks.
		_:
			if key.begins_with("shop_sign_"):
				if key == "shop_sign_blank":
					_add("Marker", p, Vector3.ONE * .7)
			else:
				_module(c, entry, p)


func _screen(x: int, z: int, p: Vector3) -> void:
	# Screen fragments use a repeated 2x2 source stamp for both orientations.
	# Build leaves along the actual line. A double row shares one folded screen
	# with two feet reaching across its base, a single column turns by 90°.
	var horizontal := _key(x-1,z) == "folding_screen" or _key(x+1,z) == "folding_screen"
	var depth := 1.
	if horizontal:
		if _key(x,z-1) == "folding_screen":
			return
		if _key(x,z+1) == "folding_screen":
			depth = 2.
			p.z += .5
	var angle := 0. if horizontal else PI/2
	_add("Screen", p - Vector3.UP*.045, Vector3(.538, .9, 1.8), angle)
	for side in [-1,1]:
		var offset := Vector3(.406*side, .075, 0).rotated(Vector3.UP, angle)
		_add("Beam", p+offset, Vector3(depth*.87, 1., .85), angle+PI/2)


func _mark_boundaries() -> void:
	# Mark bare solid edges, never change the VM collision or block a transition.
	for i in entries.size():
		var c: Dictionary = record.cells[i]
		var key: String = entries[i].asset
		if c.walkable or int(c.event) or routes.has(Vector2i(c.x,c.y)):
			continue
		if key not in FLOORS and key not in ["flowers", "dry_grass", "tree",
				"furniture_shadow", "ch45_furniture_cast_shadow", "bridge_horizontal", "stairs"]:
			continue
		var cell := Vector2i(c.x,c.y)
		var p := position_at(cell)
		for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var at: Vector2i = cell + dir
			if _key(at.x,at.y).is_empty() or not record.cells[at.y*_width+at.x].walkable:
				continue
			if key == "bridge_horizontal" or key == "stairs":
				var edge := p + Vector3(dir.x,0,dir.y)*.39
				_add("Railing", edge, Vector3(.96,.93,1.), PI/2 if dir.x else 0.)
			elif _set in [3,5,6,7]:
				_add("Seat",p,Vector3.ONE*.94)
				break
			else:
				var wild := key in ["tree","flowers","dry_grass","grass"]
				_add("Bush" if wild else "Scree", p, Vector3(.59,.59,.59))
				break


# The source art can include an entire counter or raised dais in its
# blocked footprint. Fill exposed margins only, after all landmarks exist.
func _support_edges() -> void:
	var covered := {}
	for chunk in _parts.values():
		for key in chunk:
			if key.begins_with("Floor_") or key in ["River","Deep","Gravel","Petals",
					"Sedge","Wildflowers","Fern","Deck","GraniteStair"]:
				continue
			var bounds := _mesh(key).get_aabb()
			for transform: Transform3D in chunk[key]:
				var box := transform * bounds
				if box.position.y > 1.7 or box.end.y < .16:
					continue
				for z in range(maxi(0,ceili(box.position.z-.39)),mini(_height,floori(box.end.z+.39)+1)):
					for x in range(maxi(0,ceili(box.position.x-.39)),mini(_width,floori(box.end.x+.39)+1)):
						covered[Vector2i(x,z)] = true
	for i in entries.size():
		var c: Dictionary = record.cells[i]
		if c.walkable or int(c.event) or heights[i] < -2.:
			continue
		var at := Vector2i(c.x,c.y)
		var key: String = entries[i].asset
		if covered.has(at) or routes.has(at) or key in WET_TILES:
			continue
		for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var next: Vector2i = at+dir
			if _key(next.x,next.y).is_empty() or not record.cells[next.y*_width+next.x].walkable:
				continue
			var p := position_at(at)
			match key:
				"brick_wall","wall_cap","wall_painting","wall_scroll":
					_add("Enclosure",p,Vector3(.96,.27,.86),PI/2 if dir.x else 0.)
				"shop_counter":
					_add("Counter",p,Vector3(.98,1.,.95))
				"inn_dining_set","inn_tableware","dining_seat_left","dining_seat_right":
					_add("Seat",p)
				"inn_wine_jar":
					_add("Vessel",p)
				"pond_border":
					_add("Baluster",p,Vector3(.84,.41,.84))
				"plant_table","potted_herb":
					_add("Orchid",p,Vector3.ONE*.86)
				"stove","deity_statue_left":
					_add("Paving",p+Vector3.UP*.23,Vector3(.495,1.56,.495))
				_:
					_add("Planks",p+Vector3.UP*.19,Vector3(.493,1.16,.493))
			break


func _index_modules() -> void:
	# A repeated middle or clipped end can yield several candidate origins for
	# one object. Give priority to the one supported by most source fragments.
	# Keep adjacent modules, but never draw intersecting copies of the same one.
	var votes := {}
	for i in entries.size():
		var e := entries[i]
		if not e.has("module") or e.asset in BRIDGES:
			continue
		if (
			e.asset
			in [
				"shrub",
				"tree",
				"rock",
				"bamboo",
				"roof",
				"wall",
				"wall_cap",
				"temple_facade",
				"stone_column"
			]
		):
			continue
		var c: Dictionary = record.cells[i]
		var m: Dictionary = e.module
		var origin := Vector2i(c.x - m.part[0], c.y - m.part[1])
		var rect := Rect2i(origin, Vector2i(m.size[0], m.size[1]))
		if not votes.has(m.id):
			votes[m.id] = {}
		var candidates: Dictionary = votes[m.id]
		if not candidates.has(rect):
			candidates[rect] = []
		candidates[rect].append(i)
	for candidates: Dictionary in votes.values():
		var footprints := candidates.keys()
		footprints.sort_custom(func(a, b): return candidates[a].size() > candidates[b].size())
		var placed: Array[Rect2i] = []
		for rect: Rect2i in footprints:
			if placed.any(func(other): return other.intersects(rect)):
				continue
			placed.append(rect)
			_anchors[candidates[rect][0]] = rect


# Art stamps include headroom, shadows and sometimes a slice across an aisle.
# Anchor furniture to a contiguous occupied rectangle inside the stamp.
func _furniture(key: String, model: String, rect: Rect2i, p: Vector3, scale: Vector3, yaw := 0.) -> void:
	var base := Rect2i()
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if not _solid_piece(x,z,key):
				continue
			var width := rect.end.x - x
			for row in range(z, rect.end.y):
				var run := 0
				while run < width and _solid_piece(x+run,row,key):
					run += 1
				width = run
				if not width:
					break
				var candidate := Rect2i(x,z,width,row-z+1)
				if candidate.get_area() >= base.get_area():
					base = candidate
	if base.has_area():
		var dim: Vector3 = (Transform3D(Basis(Vector3.UP,yaw),Vector3.ZERO) * catalog.meshes[model].get_aabb()).size
		p.x = base.position.x + (base.size.x-1)*.5
		p.z = base.position.y + (base.size.y-1)*.5
		if yaw == 0. or is_equal_approx(yaw,PI):
			scale.x = minf(scale.x,(base.size.x-.045)/dim.x)
			scale.z = minf(scale.z,(base.size.y-.045)/dim.z)
	elif model not in ["Landscape","Silk","Utensils","Armour","SwordRack","Portal","StoneFlight"]:
		# A clipped foreground fragment with no collision cell is decoration.
		return
	if model in ["Landscape","Silk","Utensils","Armour","SwordRack"]:
		scale.x = maxf(1.,rect.size.x*.86)
		p.y += .65
		p.z += .29
	_add(model,p,scale,yaw)


func _solid_piece(x: int, z: int, key: String) -> bool:
	return _key(x,z) == key and not record.cells[z*_width+x].walkable


func _module(c: Dictionary, entry: Dictionary, p: Vector3) -> void:
	var key: String = entry.asset
	var span := Vector2i.ONE
	var base := Rect2i(int(c.x),int(c.y),1,1)
	if entry.has("module"):
		var index := int(c.y) * _width + int(c.x)
		if not _anchors.has(index):
			return
		var rect: Rect2i = _anchors[index]
		span = rect.size
		p.x = rect.position.x + (span.x - 1) * .5
		p.z = rect.position.y + (span.y - 1) * .5
		if key in ["low_table", "altar_table", "wall_painting"]:
			while _key(rect.position.x + span.x, rect.position.y) == key:
				span.x += 1
				p.x += .5
		base = Rect2i(rect.position,span)
	match key:
		"temple_hall":
			_add("Sanqing", p)
			_sign(record.name, p + Vector3(0, 2.65, 2.65), .4)
			for s in [-1, 1]:
				lights.append(p + Vector3(2.3 * s, 2.1, 2.8))
		"cave_entrance":
			_add("CavePortal", p)
			_sign(record.name.trim_suffix("口"), p + Vector3(0, 2.67, .68), .4)
			for s in [-1, 1]:
				lights.append(p + Vector3(s * 1.52, 1.63, .84))
		"cauldron":
			_add("Furnace", p, Vector3.ONE * 1.27)
			lights.append(p + Vector3(0, .64, 1.14))
		"taiji_floor", "bagua_floor":
			_add("Inlay_" + key, p + Vector3.UP * .025, Vector3(span.x, 1, span.y * 1.46))
		"low_table", "table":
			_furniture(key, "TeaTable", base, p, Vector3(span.x * .36, .78, .58))
		"altar_table":
			_furniture(key, "Altar", base, p, Vector3(span.x * .23, .68, .68))
		_:
			if PROPS.has(key):
				var asset: Array = PROPS[key]
				if key == "hanging_gourd":
					_add("Window", p + Vector3(0, 0, .25), Vector3(.252, .89, 1))
					p += Vector3(0, .83, .89)
				if key == "cabinet" and span.x == 1:
					_furniture(key, "Cabinet", base, p, Vector3(.37, .86, .84))
				elif _set in [3,5,6,7] and key != "hanging_gourd":
					_furniture(key, asset[0], base, p, Vector3.ONE*float(asset[1]), asset[2] if asset.size()>2 else 0.)
				else:
					_add(
						asset[0],
						p,
						Vector3.ONE * float(asset[1]),
						asset[2] if asset.size() > 2 else 0.
					)
				if asset[0] == "Lantern":
					lights.append(p + Vector3(0, 1.45, .29))
			else:
				errors.append(_id + " unmapped scenery " + key)


func _bridge(p: Vector3, key: String, tile: int) -> void:
	var north := (
		key in ["bridge_vertical", "village_bridge_ns"] or (_set == 2 and tile in [29, 30, 114])
	)
	var angle := PI / 2 if north else 0.
	_add("Deck", p, Vector3.ONE, angle)
	for s in [-1, 1]:
		var offset := Vector3(s, 0, 0) if north else Vector3(0, 0, s)
		var side := _key(int(p.x + offset.x), int(p.z + offset.z))
		if side not in BRIDGES:
			_add("Rope", p + offset * .458, Vector3.ONE, angle)


func _rock(p: Vector3, key: String) -> void:
	var x := int(p.x)
	var z := int(p.z)
	var h := _rng.randf_range(.75, 1.27)
	if _set == 8:
		if key == "chasm_edge":
			if p.y < -2.:
				# Recessed basalt teeth on the exposed face of the shelf.
				for direction in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
					var tile := _key(x + direction.x, z + direction.y)
					if tile not in ["", "chasm_edge"] and tile not in BRIDGES:
						var rim := Vector3(x + direction.x * .48, -1.74, z + direction.y * .48)
						_add("Karst", rim, Vector3(.58, 1.41 + .14 * sin(x + z), .61), x * 1.3)
			return
		if key == "cliff":
			h *= 2.9
		elif key == "cliff_edge":
			h *= 1.32
		elif key == "rock":
			h *= .54
		_add("Karst", p, Vector3(.94, h, .91), _rng.randi_range(0, 3) * PI / 2)
		if key == "stone_niche" or (key == "cliff_edge" and (x + z * 3) % 17 == 0):
			_add("Torch", p + Vector3(0, .34, .38), Vector3.ONE * .82)
			lights.append(p + Vector3(0, 1.81, .88))
		elif key == "cliff_edge" and _rng.randf() < .16:
			_add("Spar", p + Vector3(0, .74, .23))
		return
	if key == "cliff":
		h *= 2.6
	elif key == "cliff_edge" or key == "chasm_edge":
		h *= .56
	elif key == "rock":
		h *= 1.18
	if _id == "2:1:4" and z >= 7:
		h *= .45
	if _id == "2:1:6" and key == "cliff" and z >= 3:
		_add("Scree", p, Vector3(1., h, 1.), _detail.randf() * TAU)
		_add("Fern", p + Vector3(0, h * .55, .17))
		return
	if _id == "2:1:6" and key == "rock":
		h *= .8
	if key in ["rock", "cliff_edge", "chasm_edge"]:
		_add("Scree", p, Vector3(.91, h * .98, .84), _detail.randf() * TAU)
		if _detail.randf() < .64:
			_add("Fern", p + Vector3(0, h * .46, .44))
		if key == "rock":
			return
	_add("Crag", p, Vector3(.95, h, .96), _rng.randi_range(0, 3) * PI / 2)
	if key == "cliff" and _rng.randf() < .16 and not (_id == "2:1:4" and z >= 7):
		_scatter("Pine", p + Vector3.UP * h * .6, .62, 1.14)


func _wall(x: int, z: int, key: String, p: Vector3) -> void:
	if _set in [3, 5, 7]:
		if key == "wood_frame" and z > _height * .72 and _key(x + 1, z) == key:
			_add("Fence", p)
		elif key == "wood_frame" or key == "wood_wall_panel":
			_add("Enclosure", p, Vector3(1, 1.22, .85), PI / 2 if _key(x, z + 1) == key else 0.)
		elif _key(x, z + 1) != key and z < _height * .8:
			_add("Window", p, Vector3(.253, .89, 1))
		return
	if (
		key == "wall_cap"
		and (_key(x, z + 1) in ["wall", "brick_wall"] or _key(x, z - 1) in ["wall", "brick_wall"])
	):
		return
	var side := key in ["roof", "city_wall_vertical"]
	if key == "roof" and _key(x - 1, z) == key:
		return
	if key == "roof":
		p.x += .5
	if not int(record.cells[z * _width + x].event):
		_add("Enclosure", p, Vector3(1, 1.14, 1.5 if side else 1.), PI / 2 if side else 0.)


func _house(c: Dictionary, p: Vector3) -> void:
	# Repeating middle roof pieces stretch one bay. Adjacent end/start pairs
	# delimit two buildings even where a shop sign interrupts the roof.
	if (_set == 1 and int(c.tile) not in [41, 115]) or (_set == 9 and int(c.tile) not in [56, 60]):
		return
	if (
		_key(c.x, c.y + 2) == "temple_facade"
		and int(record.cells[(int(c.y) + 2) * _width + int(c.x)].tile) == int(c.tile)
	):
		# Paired roof rows facing opposite sides of a narrow street.
		return
	var x := int(p.x)
	var z := int(p.z)
	var w := 1
	while x + w < _width:
		var tile := int(record.cells[z * _width + x + w].tile)
		w += 1
		if (_set == 1 and tile in [43, 116]) or (_set == 9 and tile in [57, 62]):
			break
		if w >= 7:
			break
	var caption := ""
	var open := false
	var rows := 1
	while rows < 5 and z + rows < _height:
		var side := _key(x, z + rows)
		if side not in ["temple_facade", "regional_house_wall"]:
			break
		for col in range(x, x + w):
			var cell_key := _key(col, z + rows)
			if SHOP.has(cell_key):
				caption = SHOP[cell_key]
			if cell_key == "regional_door_open":
				open = true
		rows += 1
		if (
			side == "regional_house_wall"
			or int(record.cells[(z + rows - 1) * _width + x].tile) in [49, 59]
		):
			break
	var tall := caption == "客 栈" or w >= 5
	var scale := Vector3(w / (5.84 if tall else 5.4), .89 if tall else .76, rows / 4.95)
	p += Vector3((w - 1) * .5, 0, (rows - 1) * .5)
	var house := "TileHouse" if (_id != "2:1:23" and (x + z) % 3 != 0) else "Farmhouse"
	_add("Inn" if tall else house, p, scale)
	if open:
		_add("OpenDoor", p, scale)
	if not caption.is_empty():
		var flag := p + Vector3(-w * .44, 0, rows * .48)
		_add("Banner", flag, Vector3.ONE * .83)
		_sign(caption.replace(" ", "").left(1), flag + Vector3(.33, 1.58, .065), .29, true)
		_sign(caption, p + Vector3(0, 2.19, 2.27) * scale, .33 * scale.x)
	if _id == "2:1:43":
		lights.append(p + Vector3(0, 1.78, rows * .48))
	else:
		for s in [-1, 1]:
			lights.append(p + Vector3(s * w * .34, 1.66, rows * .51))


func _sign(caption: String, p: Vector3, size: float, banner := false) -> void:
	_labels.append([caption, p, size, banner])


func _scatter(name: String, p: Vector3, lo: float, hi: float) -> void:
	# The player first appears at (19, 3). Leave the face clear of branches.
	if _id == "2:1:2" and name == "BambooGrove" and p.x == 19 and p.z == 2:
		p += Vector3(1.8, 0., -1.2)
	p += Vector3(_rng.randf_range(-.14, .14), 0, _rng.randf_range(-.14, .14))
	_add(name, p, Vector3.ONE * _rng.randf_range(lo, hi), _rng.randf_range(0, TAU))


func _shrub_cluster(p: Vector3) -> void:
	var offset := Vector3(_rng.randf_range(-.26, .26), 0., _rng.randf_range(-.24, .24))
	var yaw := _rng.randf_range(0., TAU)
	var base_s := _rng.randf_range(.72, 1.12)
	var sx := base_s * _rng.randf_range(.74, 1.24)
	var sy := base_s * _rng.randf_range(.64, 1.14)
	var sz := base_s * _rng.randf_range(.72, 1.20)
	_add("Bush", p + offset, Vector3(sx, sy, sz), yaw)
	var tufts := 1 if _rng.randf() < .45 else 2
	for _t in tufts:
		var ang := _rng.randf_range(0., TAU)
		var rad := _rng.randf_range(.24, .46)
		var tp := p + offset * .4 + Vector3(cos(ang) * rad, 0., sin(ang) * rad)
		var kind: String = ["Fern", "Sedge", "Bush"][_rng.randi_range(0, 2)]
		if kind == "Bush":
			var ms := _rng.randf_range(.38, .62)
			_add(kind, tp, Vector3(ms * _rng.randf_range(.8, 1.2), ms * _rng.randf_range(.7, 1.1), ms * _rng.randf_range(.8, 1.2)), _rng.randf_range(0., TAU))
		else:
			var fs := _rng.randf_range(.42, .74)
			_add(kind, tp, Vector3.ONE * fs, _rng.randf_range(0., TAU))
	var stones := 1 if _rng.randf() < .62 else 2
	for _r in stones:
		var sang := _rng.randf_range(0., TAU)
		var srad := _rng.randf_range(.22, .48)
		var sp := p + Vector3(cos(sang) * srad, 0., sin(sang) * srad)
		var rs := _rng.randf_range(.11, .24)
		_add("Stone", sp, Vector3(rs * _rng.randf_range(.85, 1.35), rs * _rng.randf_range(.65, 1.1), rs * _rng.randf_range(.8, 1.25)), _rng.randf_range(0., TAU))


# Hand-placed scenery is additive. It never supplies movement or event data.
func _landmarks() -> void:
	match _id:
		"2:1:1":
			for s in [-1, 1]:
				_add("Maple", Vector3(22.5 + s * 8.3, 0, 7.5), Vector3.ONE * 1.55)
				_add("Pine", Vector3(22.5 + s * 9, 0, 3), Vector3.ONE * 1.46)
				_add("Guardian", Vector3(22.5 + s * 6.5, .27, 13))
				for z in [8, 14, 19]:
					_lantern(22.5 + s * (4.36 if z == 8 else 5.27), z)
				for z in [6, 10, 13]:
					_shrub_cluster(Vector3(22.5 + s * 7.3 + _rng.randf_range(-.22, .22), 0, z + _rng.randf_range(-.18, .18)))
				_add("Cypress", Vector3(22.5 + s * 5.24, 0, 7), Vector3.ONE * 1.46)
		"2:1:2":
			for x in [1, 6, 10, 13, 18, 21]:
				_add("Bush", Vector3(x, 0, 2), Vector3.ONE * 1.25)
			for x in [8, 11, 15]:
				_add("Wildflowers", Vector3(x, 0, 10), Vector3.ONE * 1.32)
		"2:1:3":
			_add("Marker", Vector3(10, 0, 8), Vector3.ONE * .86)
			for x in range(7, 18):
				var z := 8 if x in range(10, 15) else 7
				_add("Fern", Vector3(x, .01, z + .54), Vector3.ONE * (.7 + .28 * sin(x * 3.7)), x)
				_add("Sedge", Vector3(x, .01, 11.86), Vector3.ONE * (.56 + .22 * cos(x)), x)
				if x % 3 == 0:
					_add("Scree", Vector3(x, -.12, 11.96), Vector3(1.2, .65, .62), x)
					_add("Petals", Vector3(x, 0, 9.55), Vector3.ONE, x)
		"2:1:4":
			for x in [9, 22]:
				for z in [3.5, 6.5]:
					_lantern(x, z)
			for x in range(13, 22):
				for z in range(-9, 0):
					_add("River", Vector3(x, -3.6, z))
				_add("Scree", Vector3(x, -3.1, -4), Vector3(1.25, 2.8, 1.4), _detail.randf() * TAU)
				if x in [13, 21]:
					_add("Pine", Vector3(x, -2.96, -4), Vector3.ONE * .71)
			for x in [13, 21]:
				for z in range(1, 8 if x == 13 else 13):
					_add("Scree", Vector3(x, -1.65, z), Vector3(1.72, 2., 1.33))
			for x in [7, 8, 9]:
				_add("Crag", Vector3(x, -2.33, 8.24), Vector3(1.2, 2.37, .77), x)
				_add("Scree", Vector3(x, -.92, 8.25), Vector3(1.15, 1.9, .84), x * 1.4)
			for x in range(6, 14):
				_add("Crag", Vector3(x, -2.53, 7.29), Vector3(1., 1.91, .7), x)
				_add("Scree", Vector3(x, -.94, 7.14), Vector3(1.12, 1.49, .99), x)
				_add("Fern", Vector3(x, -3.61, 7.73), Vector3.ONE * 1.17, x)
			for x in [6, 11, 24, 28]:
				_add("Pine", Vector3(x, .49, 1.4), Vector3.ONE * 1.04)
		"2:1:6":
			for x in [3, 10]:
				_add("Pine", Vector3(x, .64, 2), Vector3.ONE * 1.27)
		"2:1:23":
			_add("Arch", Vector3(15.5, 0, 27), Vector3.ONE * .69)
			for z in [19, 26]:
				for x in [14, 17]:
					_lantern(x, z)
			for x in [8, 14, 23]:
				_add("Cypress", Vector3(x, 0, 12), Vector3.ONE * 1.14)
			_add("Booth", Vector3(17, 0, 14.88), Vector3.ONE * .67)
			for z in [20, 22, 24]:
				_add("Reed", Vector3(12.4, -.25, z), Vector3.ONE * .75)
		"2:1:37":
			_add("Paifang", Vector3(8.5, 0, 27), Vector3.ONE * 1.1)
			for x in [11, 19, 24]:
				_add("Lantern", Vector3(x, 0, 7.35), Vector3.ONE * .71)
				lights.append(Vector3(x, 1.27, 7.52))
			_add("Booth", Vector3(8, 0, 16.45), Vector3.ONE * .76)
			for x in [16, 21]:
				_add("Lantern", Vector3(x, 0, 18.97), Vector3.ONE * .69)
				lights.append(Vector3(x, 1.31, 19.1))
			for x in [15.2, 17.3, 19.75, 20.3]:
				_add("Reed", Vector3(x, -.32, 22.68), Vector3.ONE * .67, x)
			for x in [28, 38]:
				for z in [21, 24]:
					_lantern(x, z)
		"2:1:39":
			_add("Paifang", Vector3(15.5, 0, 24), Vector3.ONE * .99)
			for x in [6, 25]:
				_add("Maple" if x == 6 else "Laurel", Vector3(x, 0, 4), Vector3.ONE * 1.06)
			for x in [11, 20]:
				_add("Booth", Vector3(x, 0, 6.86), Vector3.ONE * .74)
				_lantern(x, 10)
		"2:1:42":
			_add("Maple", Vector3(19, 0, 3.58), Vector3.ONE * .94, 1.25)
			for x in [10.3, 13.32]:
				_add("Bush", Vector3(x, 0, 3.24), Vector3.ONE * .93)
				_add("Fern", Vector3(x, 0, 3.64), Vector3.ONE * 1.16)
			for z in [6, 10]:
				_add("Fern", Vector3(19.92, 0, z), Vector3.ONE * 1.32)
				_add("Wildflowers", Vector3(19.16, 0, z), Vector3.ONE * 1.19)
		"2:1:43":
			for x in [7, 12, 17, 22]:
				_lantern(x, 4)
				_lantern(x, 7)
		"2:1:45":
			_add("Pier", Vector3(6, 0, 2.1), Vector3(.83, .91, 1.14))
			_add("Skiff", Vector3(9.31, -.33, 1.16), Vector3.ONE * .68, 1.24)
			# This coast replaces _foothills(). Extend rows 0–2 of sea and
			# 3–6 of land past both ends of the pier map, including wide views.
			# Both shaders use world coordinates, so each apron can be one mesh.
			var margin := 20.
			var centre := (_width - 1) * .5
			var span := _width + 2. * margin
			_add("River", Vector3(centre, -.32, -8.5), Vector3(span, 1, 16))
			_add("Floor_earth", Vector3(centre, -2, 9.5), Vector3(span, 4, 6))
			for x in [-.5 - margin * .5, _width - .5 + margin * .5]:
				_add("River", Vector3(x, -.32, 1), Vector3(margin, 1, 3))
				_add("Floor_earth", Vector3(x, -2, 4.5), Vector3(margin, 4, 4))
			for x in range(-4, 36):
				_add("Bush", Vector3(x, 0, 6.65), Vector3.ONE * _detail.randf_range(1., 1.55))
				if x % 3 == 0:
					_add(
						"Cypress",
						Vector3(x, -.65, 8.12),
						Vector3.ONE * _detail.randf_range(.52, .82)
					)
				_add("Fern", Vector3(x, 0, 5.43), Vector3.ONE * _detail.randf_range(.61, 1.21))
				if x % 4 == 0:
					_add("Reed", Vector3(x, -.42, 2.38), Vector3.ONE * .72)
		"2:3:1":
			for x in [11, 22]:
				for z in [8, 14]:
					_add("Pillar", Vector3(x, 0, z), Vector3(.86, .54, .86))
					_add("Torch", Vector3(x, .23, z + .56))
					lights.append(Vector3(x, 1.88, z + 1))
			for x in [12, 14, 18, 19, 21]:
				_add("Stone", Vector3(x, .15, 8), Vector3(.36, .23, .43), _detail.randf() * TAU)
			for x in [13, 20]:
				_add("Spar", Vector3(x, .43, 8), Vector3.ONE * 1.14)
		"2:2:21", "2:2:22":
			var row := 4 if _id == "2:2:21" else 8
			for x in [5, 7, 9]:
				_add("Vessel", Vector3(x, 1, row), Vector3.ONE * .56)
			var sign_at := Vector3(8.5 if row == 4 else 9.5, 2.36, row - 1.9)
			_add("Beam", sign_at + Vector3(0, .87, 0), Vector3(4, 1.36, 1))
			_add("Plaque", sign_at)
			_sign(record.name, sign_at + Vector3.BACK * .09, .39)
			_add("WineRack", Vector3(6.1, 0, row - 1.85), Vector3.ONE * .86)
			for x in [5, 8] if row == 4 else [6, 9]:
				_add("Valance", Vector3(x, .17, row + .51), Vector3(1.33, .8, 1))
	if _set in [3, 5, 6, 7]:
		for x in [5, _width - 6]:
			for z in range(3, _height - 2, 6):
				_add("Lamp", Vector3(x, 2.62, z))
				var side := -1 if x == 5 else 1
				_add("Beam", Vector3(x + side * 1.04, 4.05, z), Vector3(2.66, 1.4, 1.4))
				_add("Beam", Vector3(x + side * 2.11, 3.51, z), Vector3(.17, 8., 1.4))
				lights.append(Vector3(x, 2.34, z))
	if _id == "2:2:6":
		for x in [7, 12]:
			_add("Vessel", Vector3(x, 0, 8.7), Vector3.ONE * .78)
			_add("Orchid", Vector3(x, 0, 6.45), Vector3.ONE * 1.22)
	if _set == 8 and lights.is_empty():
		for cell in record.cells:
			if not cell.walkable and _key(cell.x, cell.y + 1) == "cave_floor":
				var p := Vector3(cell.x, .1, cell.y + .51)
				_add("Torch", p)
				lights.append(p + Vector3(0, 1.46, .23))
				if lights.size() == 3:
					break
	if _set in [1, 2, 9] and _id != "2:1:45":
		_foothills()


# A continuous apron outside the MAP, sampled at half-tile boundaries. The
# near lip meets the tile tops. Trees use its actual vertices as root sockets.
func _bank_point(x: int, z: int) -> Vector3:
	var back := maxf(0., -z)
	var side := maxf(0., maxf(-x, x - _width))
	var front := maxf(z - _height, 0.)
	var rise := .4 + .14 * sin(x * .68) + .1 * cos(x * .39 + z)
	var y := back * rise - .03 + .12 * side - .21 * front
	# Open intermittent sightlines beyond the lip. The apron and its tree
	# sockets share this function, never the playable height array.
	if back > 1.:
		var gap := smoothstep(-.74, .12, sin(.38 * x) + .26 * cos(.83 * x))
		y -= gap * (back - 1.) * 1.16
	if _id == "2:1:4":
		# Keep the stream far below the bridge with a bend behind the gorge.
		if z <= 0:
			var channel := absf(x - 17.5 + 1.6 * sin(back * .52))
			y = lerpf(-3.85, y, smoothstep(2.3, 4.4, channel))
			y = lerpf(-3.63, y, smoothstep(0., 4., back))
		elif x <= 21:
			y -= 3.6 * smoothstep(6., 8., z)
			if z == _height:
				y += .07 + .05 * sin(2.1 * x)
	return Vector3(x - .5, y, z - .5)


func _foothills() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var olive := Color("78894a") if _set == 9 else Color("68813e")
	var pine := Color("264738")
	var grit := Color("685747")
	# The short roads and bamboo path expose the near apron. Along the
	# two open, vertical routes the side slope shows between the bushes.
	var near_edge := _height < 10 or _id == "2:1:3"
	var side_edge := _id in ["2:1:8", "2:1:22"]
	if near_edge or side_edge:
		_bank_floor = "Floor_" + DEFAULT_FLOOR[_set]
	var tint := Color(.75, .78, .92) if _height < 10 else Color(.73, .85, .78)
	if _set == 9:
		tint = Color(.51, .76, .52) if near_edge else Color(.60, .82, .58)
	elif side_edge:
		# Carry the cooler cliff tones onto the high sides of the gorge.
		tint = Color(.69, .84, .94)
	var stride := _width + 15
	for z in range(-11, _height + 6):
		for x in range(-7, _width + 8):
			var p := _bank_point(x, z)
			# Meet the floor at its lip. The usual .03 drop exposes a dark strip of
			# vertical wall on short roads. Leave slopes and recessed water alone.
			var lip := (near_edge and z == _height and x >= 0 and x <= _width
					or side_edge and (x == 0 or x == _width) and z >= 0 and z <= _height)
			if lip:
				p.y = 0.
			var shade := .5 + .27 * sin(x * 1.7 + z) + .21 * cos(z * 2.6 - x * .73)
			var pigment := grit.lerp(olive, shade).lerp(pine, smoothstep(.2, 6., -p.z) * .87)
			if (near_edge and z >= _height) or (side_edge and (x <= 0 or x >= _width)):
				pigment *= tint
			# RGB shades the distant slope. Alpha measures proximity to the shared edge.
			if not _bank_floor.is_empty():
				pigment.a = float(lip)
			st.set_color(pigment.srgb_to_linear())
			st.add_vertex(p)
			if x == -7 or z == -11 or (x > 0 and x <= _width and z > 0 and z <= _height):
				continue
			var i := (z + 11) * stride + x + 7
			for index in [i - stride - 1, i - stride, i, i, i - 1, i - stride - 1]:
				st.add_index(index)
	st.generate_normals()
	_geometry["Bank"] = st.commit()
	_add("Bank", Vector3.ZERO)
	var bare := _id in ["2:1:7", "2:1:32", "2:1:35", "2:1:43"]
	for x in range(-6, _width + 7):
		var p := _bank_point(x, -1)
		if _id == "2:1:4":
			if x in range(13, 22):
				continue
			p = _bank_point(x, -3)
		var size := _detail.randf_range(.6, 1.16)
		_add("Bush" if x % 3 else "Scree", p - Vector3.UP * .18, Vector3.ONE * size, x)
		_add("Fern", _bank_point(x, 0), Vector3.ONE * size, -x)
		if x % 2 == 0:
			var root := _bank_point(x, _detail.randi_range(-4, -2)) - Vector3.UP * .28
			var tree := "WinterTree" if bare else ("Laurel" if x % 6 == 0 else "Pine")
			_add(tree, root, Vector3.ONE * size * 1.21, x * 1.37)
		if x % 3 == 0:
			var peak := _bank_point(x, -8)
			_add("Crag", peak - Vector3.UP, Vector3(3.2, size * 4.7, 3.5), x)
	for z in range(0, _height + 1, 2):
		for x in [-1, _width + 1]:
			_add("Bush", _bank_point(x, z) - Vector3.UP * .16, Vector3.ONE * 1.18, z)
	# A narrow road shows the apron past the last row of MAP cells.
	# Keep low clumps outside the grid and leave the route itself clear.
	if near_edge:
		for x in range(-1, _width + 2):
			var size := _detail.randf_range(.54, 1.14)
			var jitter := Vector3.RIGHT * _detail.randf_range(-.41, .41)
			var near := _bank_point(x, _height).lerp(_bank_point(x, _height + 1), _detail.randf())
			_add("Fern", near + jitter - Vector3.UP * .09, Vector3.ONE * size, x * 1.53)
			if _height < 10:
				var p := _bank_point(x, _height + 1).lerp(_bank_point(x, _height + 2), _detail.randf())
				var rock := _set == 2 or _detail.randf() < .23
				_add("Scree" if rock else "Bush", p - jitter - Vector3.UP * .16,
					Vector3(1.15, size * .88, 1.3), x * 2.13)
	if side_edge:
		for z in range(1, _height, 2):
			for x in [0, _width]:
				var outer := _bank_point(x + (-1 if x == 0 else 1), z)
				var p := _bank_point(x, z).lerp(outer, _detail.randf_range(.24, .94))
				p.z += _detail.randf_range(-.35, .35)
				_add("Scree" if _set == 2 else "Fern", p, Vector3.ONE * _detail.randf_range(.78, 1.18), z)
	if _id == "2:1:4":
		for x in range(21):
			var rim := _bank_point(x, _height)
			_add("Sedge", rim - Vector3.UP * .13, Vector3.ONE * (1.12 + .36 * sin(x)), x)
			if x % 3 != 0:
				_add("Fern", rim + Vector3(.31, -.09, .18), Vector3.ONE * 1.05, x * .72)
		for x in range(0, 21, 2):
			var foot := _bank_point(x, _height + 1) + Vector3(.25 * sin(x), 0, .65 * cos(x))
			_add("Bush", foot, Vector3.ONE * 1.15, x)
			_add("Scree", foot - Vector3.UP * .16, Vector3(1.35, .89, 1.), x)


func _lantern(x: float, z: float) -> void:
	var pos := Vector3(x, 0, z)
	_add("Lantern", pos, Vector3.ONE * .85)
	lights.append(pos + Vector3(0, 1.61, .28))


func _add(key: String, p: Vector3, scale := Vector3.ONE, yaw := 0.) -> void:
	# Separate spatial chunks allow per-chunk frustum culling on the 50x50 maze.
	# Smaller bounds keep dense, off-camera foliage out of the WebGL vertex pass.
	var pitch := 6. if key in GREEN else 12.
	var chunk := Vector2i(floori(p.x / pitch), floori(p.z / pitch))
	if not _parts.has(chunk):
		_parts[chunk] = {}
	if not _parts[chunk].has(key):
		_parts[chunk][key] = []
	_parts[chunk][key].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(scale), p))


func _mesh(key: String) -> Mesh:
	if not _web and FOLIAGE_CARDS.supports(key):
		return FOLIAGE_CARDS.build_mesh(key)
	if catalog.meshes.has(key):
		return catalog.meshes[key]
	if _geometry.has(key):
		return _geometry[key]
	var mesh: Mesh
	if key.begins_with("Floor_"):
		mesh = BoxMesh.new()
	elif key == "River" or key == "Deep" or key.begins_with("Inlay_"):
		mesh = PlaneMesh.new()
		mesh.size = Vector2.ONE
	else:
		errors.append(_id + " missing mesh " + key)
		return null
	_geometry[key] = mesh
	return mesh


func reveal_player(foot: Vector3, active: bool) -> void:
	# These materials are shared only among the batches of this field.
	var focus := Vector4(foot.x, foot.y + .76, foot.z, float(active))
	for material in _occluders:
		material.set_shader_parameter("player_focus", focus)


func _material(key: String) -> Material:
	var kind := key
	if catalog.meshes.has(key):
		if _materials.has(key):
			return _materials[key]
		var imported := catalog.meshes[key].surface_get_material(0) as StandardMaterial3D
		var ember := key in ["Lamp", "Lantern", "Torch", "Furnace", "Window", "Sanqing", "Inn"]
		if key not in GREEN and key not in FOCUS_OCCLUDERS and not ember:
			return imported
		var animated := ShaderMaterial.new()
		animated.shader = SURFACE
		animated.set_shader_parameter("foliage", key in GREEN)
		animated.set_shader_parameter("ember", ember)
		animated.set_shader_parameter("dusk", maxf(_wet, .78 if _set in [3,5,6,7,8] else .12))
		animated.set_shader_parameter("pigment", imported.albedo_texture)
		animated.set_shader_parameter("relief", imported.normal_texture)
		animated.set_shader_parameter("finish_map", imported.roughness_texture)
		animated.set_shader_parameter("textured", true)
		if key in FOCUS_OCCLUDERS:
			_occluders.append(animated)
		_materials[key] = animated
		return animated
	if _materials.has(kind):
		return _materials[kind]
	var mat := ShaderMaterial.new()
	if kind.begins_with("Floor_"):
		var asset := kind.trim_prefix("Floor_")
		var image_name: String = {"path": "path_plain", "cave_floor": "cave_plain"}.get(
			asset, asset
		)
		mat.shader = GROUND
		bind_pbr(mat)
		mat.set_shader_parameter("coverage", _coverage)
		mat.set_shader_parameter("paint", catalog.texture(image_name))
		mat.set_shader_parameter("turf", catalog.texture("grass"))
		var trail := asset in ["path", "earth"]
		mat.set_shader_parameter("trail", trail)
		if trail:
			mat.set_shader_parameter("road_clay", preload("res://assets/hd2d/textures/pbr/wild_albedo.png"))
			mat.set_shader_parameter("meadow", preload("res://assets/hd2d/textures/pbr/meadow_albedo.png"))
		mat.set_shader_parameter("paving", asset in ["stone_floor", "flagstone", "cave_floor"])
		mat.set_shader_parameter("indoors", _set in [3, 5, 6, 7])
		mat.set_shader_parameter("karst", _set == 8)
		mat.set_shader_parameter("wet", _wet)
		var tint: Color = (
			{
				"path": Color("f0dda9"),
				"flagstone": Color("f8e6bf"),
				"cave_floor": Color("8496b1"),
				"earth": Color("f7efc4")
			}
			. get(asset, Color.WHITE)
		)
		mat.set_shader_parameter("tint", tint)
	elif kind == "River":
		mat.shader = WATER
		mat.set_shader_parameter("canal", false)
		mat.set_shader_parameter("mapped_shore", true)
		mat.set_shader_parameter("water_map", _coverage)
		mat.set_shader_parameter("dusk", _wet)
	elif kind == "Bank" and not _bank_floor.is_empty():
		# Keep the floor itself independent of vertex weights.
		mat = _material(_bank_floor).duplicate()
		mat.set_shader_parameter("bank", true)
	elif kind == "Bank" or kind == "Deep" or kind.begins_with("Inlay_"):
		var native := StandardMaterial3D.new()
		if kind == "Bank":
			# _foothills() supplies linear vertex colours for the terrain beyond the map.
			native.vertex_color_use_as_albedo = true
		elif kind == "Deep":
			native.albedo_color = Color("152632")
		else:
			native.albedo_texture = catalog.texture(kind.substr(kind.find("_") + 1))
			native.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			native.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			native.alpha_scissor_threshold = .46
			native.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			native.alpha_antialiasing_edge = .28
			native.roughness = .88
			native.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[kind] = native
		return native
	_materials[kind] = mat
	return mat


func _flush(parent: Node3D) -> void:
	for chunk in _parts:
		for key in _parts[chunk]:
			var mesh := _mesh(key)
			if not mesh:
				continue
			var transforms: Array = _parts[chunk][key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = transforms.size()
			# Dummy rendering returns an identity transform for every instance.
			# Validate the real CPU data before handing it to either backend.
			for i in transforms.size():
				var t: Transform3D = transforms[i]
				checked_transforms += 1
				if not t.is_finite() or t.basis.determinant() <= .000001:
					errors.append("%s invalid %s transform %d" % [_id, key, i])
					invalid_transforms += 1
					continue
				mm.set_instance_transform(i, t)
			var batch := MultiMeshInstance3D.new()
			batch.name = "%s_%d_%d" % [key, chunk.x, chunk.y]
			batch.multimesh = mm
			if not _web and FOLIAGE_CARDS.supports(key):
				if not _materials.has("leaf_" + key):
					var leaf_mat := FOLIAGE_CARDS.make_leaf_material(key, maxf(_wet, 0.78 if _set in [3, 5, 6, 7, 8] else 0.12))
					_materials["leaf_" + key] = leaf_mat
					_occluders.append(leaf_mat)
				var leaf_mat_cached: ShaderMaterial = _materials["leaf_" + key]
				FOLIAGE_CARDS.apply_materials(mesh as ArrayMesh, key, leaf_mat_cached)
			else:
				batch.material_override = _material(key)
			if (key.begins_with("Floor_") or key.begins_with("Inlay_")
					or key in ["Deep","Petals","Gravel"] or (_web and key in DETAIL)):
				batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(batch)
			batches += 1
			instances += mm.instance_count
	for item in _labels:
		var label := Label3D.new()
		label.font = preload("res://fonts/WenKai.ttf")
		label.text = item[0]
		label.position = item[1]
		label.font_size = 64
		label.pixel_size = item[2] / 64.
		label.outline_size = 0 if item[3] else 6
		label.modulate = Color("581f19" if item[3] else "ffe49f")
		parent.add_child(label)
	_parts.clear()
	_labels.clear()
