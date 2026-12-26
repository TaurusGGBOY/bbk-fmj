class_name FMJHeroAnim
extends RefCounted
## Remastered single-sheet character battle animations (tools/fmj_hero_anim.py).
## Each action (e.g. hero_battle_attack, enemy_11_attack) is stored as ONE sprite-sheet
## PNG under res://assets/hd2d/anim/ and sliced into cached per-frame ImageTextures.
## Pure presentation: picks which frame of a sheet to show for a given phase progress.
const MANIFEST := "res://assets/hd2d/anim/manifest.json"
const BASE_DIR := "res://assets/hd2d/anim/"
const WEAPON_TRACK := "res://assets/hd2d/weapons/weapon_track.json"
static var _info := {}
static var _weapons := {}
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(MANIFEST):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if parsed is Dictionary:
			_info = parsed
	if FileAccess.file_exists(WEAPON_TRACK):
		var data = JSON.parse_string(FileAccess.get_file_as_string(WEAPON_TRACK))
		if data is Dictionary:
			_weapons = data


static func is_layered_weapon(name_: String) -> bool:
	_load()
	return bool(_info.get(name_, {}).get("layered_weapon", false))


static func weapon_track(sheet_name: String, frame_idx: int) -> Dictionary:
	_load()
	# The animation manifest uses hero_battle_attack, the pose rig uses hero_attack.
	var key_name := sheet_name.replace("_battle_", "_")
	var track: Array = _weapons.get("tracks", {}).get(key_name, [])
	if frame_idx < 0 or frame_idx >= track.size():
		return {}
	var row: Dictionary = track[frame_idx]
	return row if int(row.get("frame", -1)) == frame_idx else {}


static func weapon_grip() -> Vector2:
	_load()
	var grip: Array = _weapons.get("weapon_grip_px", [16, 32])
	return Vector2(grip[0], grip[1])


static func has(name_: String) -> bool:
	_load()
	return _info.has(name_)


static func frames(name_: String) -> int:
	_load()
	return int(_info[name_].frames)


static func scale(name_: String) -> float:
	_load()
	return float(_info[name_].scale)


static func ref_height_px(name_: String) -> float:
	_load()
	return float(_info.get(name_, {}).get("body_height_px", 0.0))


static func sheet_names() -> Array:
	_load()
	return _info.keys()


## Slice ALL frames out of the single RGBA sprite sheet PNG at once without retaining
## the raw uncompressed Image statically (avoids unbounded static memory growth).
static func extract_all(name_: String) -> Array:
	_load()
	if not _info.has(name_):
		return []
	var e: Dictionary = _info[name_]
	var path := BASE_DIR + str(e.get("file", name_ + ".png"))
	var sheet: Image = null
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex:
			sheet = tex.get_image()
			if sheet and sheet.is_compressed():
				sheet.decompress()
	if (sheet == null or sheet.is_empty()) and FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK:
				sheet = img
	if sheet == null or sheet.is_empty():
		return []
	var cols := int(e.cols)
	var rows := int(e.rows)
	var count := int(e.frames)
	var cw := int(e.get("cell_w", sheet.get_width() / maxi(1, cols)))
	var ch := int(e.get("cell_h", sheet.get_height() / maxi(1, rows)))
	var out := []
	for idx in count:
		var region := Rect2i((idx % cols) * cw, (idx / cols) * ch, cw, ch)
		out.append(ImageTexture.create_from_image(sheet.get_region(region)))
	return out


## Slice frame `index` (0..frames-1) out of the single RGBA sprite sheet PNG.
static func extract_frame(name_: String, index: int) -> ImageTexture:
	var all := extract_all(name_)
	if all.is_empty():
		return null
	return all[clampi(index, 0, all.size() - 1)]


## Frame key for `name_` (e.g. hero_battle_attack_s3). `progress` is 0..1 across the phase;
## a looping strip uses `clock` seconds at its own fps.
static func key(name_: String, progress: float, clock: float) -> String:
	_load()
	var e: Dictionary = _info[name_]
	var count := int(e.frames)
	var k := 0
	if bool(e.loop):
		k = posmod(floori(clock * float(e.fps)), count)
	else:
		k = clampi(floori(clampf(progress, 0., 1.) * count), 0, count - 1)
	return "%s_s%d" % [name_, k]
