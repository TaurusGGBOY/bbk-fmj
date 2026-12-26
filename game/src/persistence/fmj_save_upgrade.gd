extends RefCounted
## One-way migration of the original remake's LIB checkpoints to the 1.3 LIB.
## The envelope and its checksum are verified by SaveStore before migration.
const PACK := "fmj-chapter1-candidate"
const CLASSIC := "2c4c3cc25c4e659fc69b453243509ba9ef19c0e9416b19227550f5b835ac13bb"
const V13 := "97580833189be2e20df0091257e197e48461afe3d311b80e4892fac086126618"
const INN_CODE := 59034 + 24


static func for_content(saved: Dictionary, target: String) -> Dictionary:
	if target != V13 or saved.get("content_hash") != CLASSIC or saved.get("content_id") != PACK:
		return saved
	if saved.get("schema_version") != 1 or saved.get("mode") != "candidate":
		return saved
	for key in ["actors", "flags", "source_runtime"]:
		if not saved.get(key) is Dictionary: return saved
	var runtime: Dictionary = saved.source_runtime
	if runtime.get("adapter_version") != 1 or not runtime.get("request") is Dictionary or not runtime.get("objects") is Dictionary:
		return saved
	var copy := saved.duplicate(true)
	copy.content_hash = V13
	copy.flags.erase("199") # Only the removed inn visitor ever read or set this flag.
	var rt: Dictionary = copy.source_runtime
	if rt.get("script") == "1:7:2":
		_upgrade_inn(rt)
	_relocate_request(rt.request)
	if rt.get("battle_request") is Dictionary:
		_relocate_request(rt.battle_request)
	if rt.get("combat") is Dictionary and not rt.combat.is_empty():
		# The combat driver copies its party into actors after every action.
		# Leave the ongoing fight intact, including a second save before settlement.
		rt["classic_weapon_pending"] = true
	else:
		refresh_weapon(copy)
	return copy


static func refresh_weapon(saved: Dictionary) -> void:
	var hero: Variant = saved.actors.get("3:1:1")
	if not hero is Dictionary: return
	var equipment: Variant = hero.get("equipment_ids")
	if equipment is Array and equipment.size() > 4 and equipment[4] == "6:7:9":
		hero["attack_mask_raw"] = 16 # 钨龙剑 gained the all-target bit in 1.3.


static func _upgrade_inn(rt: Dictionary) -> void:
	var visitor: Variant = rt.objects.get("1")
	if visitor is Dictionary and visitor.get("resource") == "3:2:15":
		rt.objects.erase("1")
	# CREATENPC at 103 disappeared. The shared instructions moved back nine bytes.
	if Checks.integer(rt.get("pc")):
		var pc := int(rt.pc)
		if pc >= 112 and pc < 653:
			rt.pc = pc - 9
		elif pc in [653, 658, 713, 716, 717, 787, 788]:
			# Removed event 1 has no continuation. Return to free movement,
			# without restarting the scene or replaying the visitors' fight.
			var source: Variant = rt.request.get("source")
			var removed_line: bool = (rt.request.get("kind") == "dialogue"
				and Checks.integer(source) and int(source) in [INN_CODE + 658, INN_CODE + 717])
			if rt.request.is_empty() or removed_line:
				rt.request = {}
				rt.pc = 644
				rt.active = false
	if (rt.get("battle_resume_pc") == 231 and rt.get("battle_request") is Dictionary
			and rt.battle_request.get("source") == INN_CODE + 200):
		rt.battle_resume_pc = 222


static func _relocate_request(request: Dictionary) -> void:
	if not Checks.integer(request.get("source")): return
	var source := int(request.source)
	if source >= INN_CODE + 112 and source <= INN_CODE + 652:
		request.source = source - 9
		var token: Variant = request.get("token")
		var prefix := "1:7:2:%d:" % (source - INN_CODE)
		if token is String and token.begins_with(prefix):
			request.token = "1:7:2:%d:" % (source - INN_CODE - 9) + token.trim_prefix(prefix)
		if source == INN_CODE + 200 and request.get("kind") in ["battle", "battle_result"]:
			request.loss = 222
			request.win = 224
			if request.get("args") is Array and request.args.size() == 15:
				request.args[13] = 222
				request.args[14] = 224
	elif source == 16501 and request.get("kind") == "prologue":
		request.images = [1, 0]
	elif source == 26435 and request.get("kind") == "prologue":
		request.images = [0, 0]
	elif source == 48416 and request.get("kind") == "dialogue":
		request.portrait = 3
	# Unchanged GUT records repacked into different 16 KiB LIB banks.
	# These are classic absolute byte ranges. Local instruction PCs stay put.
	elif source >= 59846 and source < 65275: request.source = source - 144
	elif source >= 65275 and source < 65503: request.source = source + 3500
	elif source >= 65552 and source < 65899: request.source = source - 421
	elif source >= 65899 and source < 69122: request.source = source - 347
	elif source >= 69122 and source < 81843: request.source = source - 119
	elif source >= 88463 and source < 88651: request.source = source - 6739
	elif source >= 88651 and source < 94125: request.source = source - 188
