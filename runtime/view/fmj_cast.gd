class_name FMJCast
extends RefCounted
## Resource IDs, sprite indices and atlas prefixes are three different namespaces.
const Catalog = preload("res://view/fmj_map_catalog.gd")
const Shapes = preload("res://view/fmj_enemy_shapes.gd")
const HeroAnim = preload("res://view/fmj_hero_anim.gd")
const FACING := ["north", "east", "south", "west"]
const PARTY := ["hero", "xiaomei", "yuan"]
const TRANSPARENT := "3:4:18"
const EXTRA := ["object_12", "object_21", "object_27", "object_43"]
var catalog: Catalog
var prefixes := {}
var textures := {}
var portraits := preload("res://view/fmj_portraits.gd").new()
var models := {}
var boxes := {}
var lift_pixels := {}
var _hd2d_sprites := {}
var _hd2d_quads := {}


func _hd2d_sprite_path(key_: String) -> String:
	# Allow crisp Nano Banana HD-2D enemy/boss replacements without modifying classic data.
	var candidates := [key_]
	if key_.ends_with("_0") or key_.ends_with("_1"):
		candidates.append(key_.substr(0, key_.length() - 2) + "_idle")
	elif key_.ends_with("_attack"):
		candidates.append(key_.trim_suffix("_attack") + "_idle")
	for c in candidates:
		var p := "res://assets/hd2d/sprites/%s.png" % c
		if ResourceLoader.exists(p):
			return p
	return ""


func _hd2d_quad(tex: Texture2D) -> ArrayMesh:
	var sz := tex.get_size()
	var k := "%dx%d" % [sz.x, sz.y]
	if _hd2d_quads.has(k):
		return _hd2d_quads[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := float(sz.x)
	var h := float(sz.y)
	# Match fmj_figure.gd coordinates: model-local native texels, +Y up, UV2 = UV.
	var pts := [Vector3(0, 0, 0), Vector3(w, 0, 0), Vector3(w, h, 0), Vector3(0, h, 0)]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3(0, 0, 1))
		st.set_uv(uvs[i])
		st.set_uv2(uvs[i])
		st.add_vertex(pts[i])
	var mesh := st.commit()
	_hd2d_quads[k] = mesh
	return mesh


func _init(source: Catalog, actors: Dictionary) -> void:
	catalog = source
	for kit in ["cast","bestiary","tableaux"]:
		var scene := load("res://models/%s.glb" % kit) as PackedScene
		var library := scene.instantiate()
		for piece in library.find_children("*","MeshInstance3D",true,false):
			models[str(piece.name)] = piece.mesh
		library.free()
	for id in actors:
		var row: Dictionary = actors[id]
		var prefix := ""
		match int(row.type):
			1:
				prefix = PARTY[int(row.index) - 1]
			2:
				prefix = "npc_%d" % row.walking_sprite_index
			3:
				prefix = "enemy_%d" % row.battle_sprite_index
			4:
				prefix = "object_%d" % row.walking_sprite_index
		prefixes[id] = catalog.actors.get(id, {}).get("atlas_prefix", prefix)


func dress(actor: FMJPuppet, rest: Texture2D = null) -> void:
	actor.equip()
	var art_key := actor.art_key if not actor.art_key.is_empty() else actor.frame_key
	var model := art_key
	var tex := actor.body.texture
	if not boxes.has(tex):
		boxes[tex] = tex.get_image().get_used_rect()
	var morph := 0.
	if rest and rest != tex and rest.get_size() == tex.get_size():
		morph = 1. - .84 * absf(actor.swing)
	actor.figure.ink.set_shader_parameter("human",
		actor.resource.left(4) in ["3:1:", "3:2:"] and not "_battle" in actor.frame_key)
	var mesh: Mesh
	if _hd2d_sprites.has(art_key):
		mesh = _hd2d_quad(tex)
	else:
		if catalog.artwork.has(model):
			var path: String = catalog.artwork[art_key].path
			model = path.get_file().get_basename()
		mesh = models[model]
	actor.figure.sculpt(mesh, actor.body, boxes[tex], rest, morph)


func key(id: String, facing := 2, step := 1, phase := "") -> String:
	var prefix: String = prefixes[id]
	var frame := ChapterWorld.sprite_frame(step)
	if id.begins_with("3:4:"):
		match id:
			TRANSPARENT:
				return ""
			"3:4:5":
				return "tree"
			"3:4:37", "3:4:38", "3:4:39":
				return "enemy_26_%d" % (frame % 2)
		return _first([prefix + "_%d" % frame, prefix, prefix + "_0"])
	if id.begins_with("3:3:") or not phase.is_empty():
		if id.begins_with("3:1:"):
			prefix += "_battle"
		return _first(
			[
				prefix + "_" + phase,
				prefix + "_%d" % (step % 2),
				prefix + "_idle",
				prefix + "_0",
				prefix
			]
		)
	var face := clampi(facing, 0, 3)
	var numeric := prefix + "_%d_" % face
	var named: String = prefix + "_" + FACING[face] + "_"
	return _first([numeric + str(frame), named + str(frame), numeric + "1", named + "1"])


func _first(options: Array) -> String:
	for option in options:
		if catalog.artwork.has(option) or option in EXTRA or Shapes.FORMS.has(option):
			return option
	return ""


func texture(frame: String) -> Texture2D:
	if not textures.has(frame):
		# Slice single-sheet remastered character action frames (e.g. hero_battle_attack_s3)
		var sep := frame.rfind("_s")
		if sep > 0 and frame.substr(sep + 2).is_valid_int():
			var sheet_name := frame.substr(0, sep)
			if HeroAnim.has(sheet_name):
				var all_frames := HeroAnim.extract_all(sheet_name)
				if not all_frames.is_empty():
					for k in all_frames.size():
						var fk := "%s_s%d" % [sheet_name, k]
						textures[fk] = all_frames[k]
						_hd2d_sprites[fk] = true
					return textures[frame]
		var hd_path := _hd2d_sprite_path(frame)
		if not hd_path.is_empty() and ResourceLoader.exists(hd_path):
			var tex := load(hd_path) as Texture2D
			if tex:
				textures[frame] = tex
				_hd2d_sprites[frame] = true
				return textures[frame]
		if Shapes.FORMS.has(frame) and not catalog.artwork.has(frame):
			_enemy_pose(frame)
		else:
			textures[frame] = _extra(frame) if frame in EXTRA else catalog.texture(frame)
	return textures[frame]


# Use the original ink cells for the missing limbs and weapons. Take only
# swatches from the existing illustrated idle pose, never its silhouette.
func _enemy_palette(source: Image, box: Rect2i) -> Array:
	var colors := []
	var bands := [[],[],[],[],[],[]]
	for y in range(box.position.y,box.end.y,2):
		var band := floori(6.*(y-box.position.y)/box.size.y)
		for x in range(box.position.x,box.end.x,2):
			var c := source.get_pixel(x,y)
			if c.a > .8:
				colors.append(c)
				bands[band].append(c)
	var by_light := func(a: Color,b: Color): return a.get_luminance() < b.get_luminance()
	colors.sort_custom(by_light)
	var result := []
	for band in bands:
		band.sort_custom(by_light)
		if band.size() < 12:
			band = colors
		var ink: Color = colors[floori(colors.size()*.08)]
		var middle: Color = band[floori(band.size()*.59)]
		var high: Color = band[floori(band.size()*.88)]
		result.append([ink, middle, high.lightened(.11)])
	return result


func _enemy_pose(key_: String) -> void:
	var form: Array = Shapes.FORMS[key_]
	var w: int = form[0]
	var h: int = form[1]
	var raw: PackedByteArray = str(form[6]).hex_decode()
	var idle := texture(key_.rsplit("_",true,1)[0]+"_0").get_image()
	var box := idle.get_used_rect()
	var palette := _enemy_palette(idle,box)
	var frame := Image.create(w,h,false,Image.FORMAT_RGBA8)
	# In the GAM, the high bit of each two-bit cell is transparency.
	# Reverse X once to follow the desktop stage. Leave a border around
	# the occupancy grid for the distance and rim-light calculations.
	var stride := w+2
	var depth := PackedInt32Array()
	depth.resize((h+2)*stride)
	for j in w*h:
		var bit := (raw[j>>2] >> (6-2*(j%4))) & 3
		if bit < 2:
			var x := w-1-(j%w)
			var y := floori(float(j)/w)
			depth[(y+1)*stride+x+1] = 8
			frame.set_pixel(x,y,Color.WHITE if bit==0 else Color.BLACK)
	# Distance to the silhouette produces raised muscles and recessed seams.
	for k in range(stride,depth.size()-stride):
		depth[k] = mini(depth[k],1+mini(depth[k-stride],depth[k-1]))
	for k in range(depth.size()-stride-1,stride-1,-1):
		depth[k] = mini(depth[k],1+mini(depth[k+stride],depth[k+1]))
	var used := frame.get_used_rect()
	var scale_ := minf(float(box.size.y)/form[3],1.75*box.size.x/used.size.x)
	var size := Vector2i(roundi(w*scale_),roundi(h*scale_))
	var unit := Vector2(size)/Vector2(w,h)
	lift_pixels[key_] = maxi(0,form[4]-used.end.y)*unit.y
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := PackedFloat32Array()
	profile.resize((w+1)*(h+1))
	for y in h+1:
		for x in w+1:
			var k := y*stride+x
			profile[y*(w+1)+x] = sqrt(float(depth[k]+depth[k+1]+depth[k+stride]+depth[k+stride+1]))*1.74
	for y in h:
		var row := clampf(6.*(y-used.position.y)/used.size.y-.5,0.,5.)
		var band := floori(row)
		var tones: Array[Color] = []
		for i in 3:
			tones.append(palette[band][i].lerp(palette[mini(band+1,5)][i],row-band))
		for x in w:
			var k := (y+1)*stride+x+1
			if depth[k] == 0:
				continue
			var lit := frame.get_pixel(x,y).r > .5
			var value := clampf(.28+.14*depth[k]+.13*(depth[k+stride]-depth[k-stride]),.16,1.)
			var dye := tones[1].lerp(tones[2],value) if lit else tones[0].lerp(tones[1],value)
			if depth[k] == 1:
				dye = dye.lerp(tones[0],.35 if lit else .71)
			dye.a = 1.
			frame.set_pixel(x,y,dye)
			for point in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.ZERO,Vector2i.ONE,Vector2i.DOWN]:
				var at: Vector2i = Vector2i(x,y)+point
				mesh.set_uv(Vector2(at)/Vector2(w,h))
				mesh.add_vertex(Vector3(at.x*unit.x,(h-at.y)*unit.y,profile[at.y*(w+1)+at.x]))
	mesh.index()
	mesh.generate_normals()
	models[key_] = mesh.commit()
	frame.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
	frame.generate_mipmaps()
	textures[key_] = ImageTexture.create_from_image(frame)


# No native PNG for these SceneObj numbers. Draw on a 32px grid, independent
# of map tiles. The North Sea vortex rotates on its own horizontal plane.
func _extra(frame: String) -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	if frame == "object_27":
		for y in 32:
			for x in 32:
				var p := Vector2(x - 15.5, y - 15.5)
				var r := p.length()
				if r > 15.5:
					continue
				var wave := sin(p.angle() * 3. + r * 1.22)
				var tone := clampi(int(r * .12 + wave * 1.55 + 1.7), 0, 4)
				image.set_pixel(
					x, y, Color(["092139", "133950", "176576", "47a6a5", "ddfff0"][tone])
				)
	else:
		var rows: Array
		match frame:
			"object_21":
				rows = [
					"......####......",
					".....#yggg#.....",
					"......#g##......",
					"....##yygg##....",
					"...#yyggoooo#...",
					"..#gyggoooobg#..",
					"..#yyyyggggog#..",
					"..#gogoobobo#...",
					"..#yyggggggo#...",
					"..#googoobbo#...",
					"..#yogygoobo#...",
					".#gygooooobbog#.",
					".#yyyyggggggoo#.",
					"#goooooooooobog#",
					"#######gg#######",
					".......##......."
				]
			"object_12":
				rows = [
					"......www.......",
					"....wwwwwss.....",
					"..wwwwwswwwss...",
					".wwwswwwwwwwss..",
					"ssswwwwsswwwwsss",
					"..sssss..sssss.."
				]
			"object_43":
				rows = [
					"..############..",
					"..#wy#bbbbbbbo#.",
					"..#ww#sssssssb#.",
					"..#wy#bsbybsbb#.",
					"..#ww#bsbybsbb#.",
					"..#wy#bsbybsbb#.",
					"..#ww#bbbbbbbb#.",
					"..#wy#bbbbbbbb#.",
					"..#ww#bbbbbbbb#.",
					"..#yyyyyyyyyyy#.",
					"..############.."
				]
		var palette := {
			"#": "231923",
			"w": "fff8dd",
			"s": "92cad5",
			"y": "ffda75",
			"g": "c08038",
			"o": "754328",
			"b": "304162"
		}
		for y in rows.size():
			for x in rows[y].length():
				var pixel: String = rows[y][x]
				if palette.has(pixel):
					image.fill_rect(
						Rect2i(x * 2, 32 - rows.size() * 2 + y * 2, 2, 2), Color(palette[pixel])
					)
	return ImageTexture.create_from_image(image)


# Synthesize only missing contact frames. Sample whole texels from the standing
# silhouette, keeping the head fixed and moving sleeves against the leading leg.
func stride(id: String, facing: int, step: int) -> Texture2D:
	var frame := key(id, facing, step)
	var src := texture(frame)
	if step % 2 or frame != key(id, facing, 1) or id.begins_with("3:3:"):
		return src
	var cache := "%s:stride:%d" % [frame, step % 4]
	if not textures.has(cache):
		var img := src.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var box := img.get_used_rect()
		var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
		var px := maxf(1., float(img.get_width()) / 32.)
		var px_i := roundi(px)
		var sign_x := 1 if step % 4 == 0 else -1
		var centre := box.get_center().x
		for y in range(box.position.y, box.end.y):
			var h := float(y - box.position.y) / box.size.y
			for x in range(
				maxi(0, box.position.x - roundi(2. * px)),
				mini(img.get_width(), box.end.x + roundi(2. * px))
			):
				var side := 1 if x >= centre else -1
				var swing := sign_x * side
				var hem := roundi(smoothstep(.59, .94, h) * 1.6 * px)
				var sleeve := px_i * int(h > .38 and h < .71 and absf(x - centre) > box.size.x * .21)
				var dx := sign_x * (hem - sleeve) if facing % 2 == 1 else 0
				var dy := px_i * (int(h > .76 and swing < 0) + int(h > .91 and swing < 0))
				var pos := Vector2i(x - dx, y + dy)
				if box.has_point(pos):
					out.set_pixel(x, y, img.get_pixelv(pos))
		textures[cache] = ImageTexture.create_from_image(out)
	return textures[cache]
