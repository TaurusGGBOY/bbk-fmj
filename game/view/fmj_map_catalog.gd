class_name FMJMapCatalog
extends RefCounted
## Share immutable MAP records, source artwork and imported meshes across world changes.

const CHAPTERS := ["chapter1", "chapter2", "chapter3", "chapter45", "chapter67"]
const KITS := ["street", "ridge", "interior", "cavern", "water", "fmj", "housewares"]
var maps := {}
var tiles := {}
var overrides := {}
var exits := {}
var actors := {}
var artwork := {}
var meshes := {}
var errors: Array[String] = []


func _init(data := {}) -> void:
	if data.is_empty():
		data = _read("res://data/game/classic.json")
	for record in data.get("maps", []):
		maps[record.id] = record
	for chapter in CHAPTERS:
		var folder := "res://data/%s/" % chapter
		var mapping := _read(folder + "tile_mapping.json")
		tiles.merge(mapping.get("tiles", {}), true)
		overrides.merge(mapping.get("map_overrides", {}), true)
		if chapter in ["chapter2", "chapter45"]:
			for edge in _read(folder + "road_atlas.json").get("exits", []):
				var id := str(edge.from).get_slice("|", 0)
				var at := Vector2i(edge.trigger[0], edge.trigger[1])
				if not exits.has(id):
					exits[id] = {}
				if not exits[id].has(at):
					exits[id][at] = []
				exits[id][at].append(edge)
		if chapter in ["chapter45", "chapter67"]:
			for actor in _read(folder + "actor_mapping.json").get("actors", []):
				actors[actor.actor_id] = actor
		for file in ["atlas", "terrain-atlas", "npc-atlas", "character-atlas"]:
			var path := "res://assets/%s/%s.json" % [chapter, file]
			if FileAccess.file_exists(path):
				artwork.merge(_read(path), true)
	for kit in KITS:
		var path := "res://models/%s.glb" % kit
		var scene := load(path) as PackedScene
		if not scene:
			errors.append(path)
			continue
		var library := scene.instantiate()
		for node in library.find_children("*", "MeshInstance3D", true, false):
			if not node.mesh or not node.mesh.get_surface_count():
				errors.append("%s/%s" % [kit, node.name])
			else:
				# Only the local mesh is used. Object translation is the Blender display grid.
				meshes[str(node.name)] = node.mesh
		library.free()
	if OS.has_feature("web"):
		for key in WEB_LOD:
			if meshes.has(key):
				meshes[key] = compact(meshes[key], WEB_LOD[key])


# MultiMesh on WebGL still submits the full pine index buffer. Select a
# fixed imported LOD once, retaining the original vertex colours and normals.
const WEB_LOD := {"Pine": 1, "Bush": 0}


static func compact(source: ArrayMesh, level: int) -> ArrayMesh:
	if source.get_surface_count() != 1:
		return source
	var surface := RenderingServer.mesh_get_surface(source.get_rid(), 0)
	var lods: Array = surface.get("lods", [])
	if level >= lods.size():
		return source
	var bytes: PackedByteArray = lods[level].index_data
	var arrays := source.surface_get_arrays(0)
	var indices := PackedInt32Array()
	if surface.vertex_count >= 65536:
		indices = bytes.to_int32_array()
	else:
		indices.resize(bytes.size() / 2)
		for i in indices.size():
			indices[i] = bytes.decode_u16(i * 2)
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, source.surface_get_material(0))
	return result


func _read(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	errors.append(path)
	return {}


func resolve(record: Dictionary, cell: Dictionary) -> Dictionary:
	var tile := int(cell.tile)
	var key := "%d:%d" % [record.tile_set, tile]
	var entry: Dictionary = overrides.get(record.id, {}).get(str(tile), tiles.get(key, {}))
	for choice in entry.get("conditional_assets", []):
		var matches := true
		for field in choice.when:
			if cell.get(field) != choice.when[field]:
				matches = false
		if matches:
			return entry.merged(choice, true)
	return entry


func texture(key: String) -> Texture2D:
	var art: Dictionary = artwork.get(key, {})
	if not art.has("path") or not ResourceLoader.exists(art.path):
		errors.append("texture " + key)
		return null
	var source := load(art.path) as Texture2D
	if not art.has("rect"):
		return source
	var r: Array = art.rect
	if source and (source.get_width() != int(r[2]) or source.get_height() != int(r[3])):
		var region := AtlasTexture.new()
		region.atlas = source
		region.region = Rect2(r[0], r[1], r[2], r[3])
		return region
	return source


func actor_frame(resource: String, pose: String) -> Texture2D:
	var definition: Dictionary = actors.get(resource, {})
	if definition.get("hidden", false):
		return null
	return texture(str(definition.get("atlas_prefix", "")) + "_" + pose)
