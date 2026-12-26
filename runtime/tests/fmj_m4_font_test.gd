extends SceneTree

const FACES := [
	preload("res://assets/fonts/NotoSansCJKsc-Regular.otf"),
	preload("res://assets/fonts/NotoSerifCJKsc-Regular.otf"),
	preload("res://fonts/WenKai.ttf")
]


static func collect(text: String, codes: Dictionary) -> void:
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 32:
			codes[code] = true


static func audit() -> Dictionary:
	var codes := {}
	collect(FileAccess.get_file_as_string("res://data/game/classic.json"), codes)
	var original := codes.size()
	var han := 0
	for code in codes:
		if code >= 0x3400 and code <= 0x9fff:
			han += 1
	for folder in [
		"res://view",
		"res://src/chapter1",
		"res://src/core",
		"res://src/persistence",
		"res://scenes"
	]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") or file.ends_with(".tscn"):
				collect(FileAccess.get_file_as_string(folder.path_join(file)), codes)
	var errors := []
	if original == 0:
		errors.append("classic.json unavailable")
	var server := TextServerManager.get_primary_interface()
	for font in FACES:
		if font.allow_system_fallback:
			errors.append(font.resource_path + " system fallback")
		var missing := ""
		for code in codes:
			var ch := String.chr(code)
			var glyph := false
			for rid in font.get_rids():
				if server.font_get_glyph_index(rid, 22, code, 0) > 0:
					glyph = true
					break
			if (
				not glyph
				or not font.has_char(code)
				or font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x <= 0
			):
				missing += ch
		if not missing.is_empty():
			errors.append(font.resource_path + " missing " + missing)
	print(
		(
			"M4 fonts classic=%d han=%d union=%d faces=%d errors=%s"
			% [original, han, codes.size(), FACES.size(), errors]
		)
	)
	return {"total": codes.size(), "errors": errors}


func _initialize() -> void:
	var result := audit()
	if result.errors.is_empty():
		print("FMJ_M4_FONT_PASS")
		quit()
	else:
		quit(1)
