extends "res://tests/fmj_m3_combat_test.gd"
## Exercise the live battle presentation with a process-local manifest override.
const Anim = preload("res://view/fmj_hero_anim.gd")
const HEROES := ["hero", "xiaomei", "yuan"]
var stage


func attack(slot: int, frame: int) -> FMJPuppet:
	stage._active_action = {
		"action": {"side": "party", "actor": slot, "command": "attack", "target": 0, "resource_id": ""},
		"round": 1, "events": []
	}
	stage._action_age = (frame + .5) * stage.RELEASE / 16.
	stage._perform(vm.runtime().combat)
	return stage.fighters["party:%d" % slot]


func check_frame(actor: FMJPuppet, slug: String, frame: int, weapon: String) -> void:
	var sheet := slug + "_battle_attack"
	var label := "%s_s%d" % [sheet, frame]
	check(actor.art_key == label, label + " displayed")
	var row := Anim.weapon_track(sheet, frame)
	var sprite := actor.weapon_sprite
	check(not row.is_empty() and sprite != null and sprite.visible, label + " visible")
	if row.is_empty() or not sprite or not sprite.texture:
		errors.append(label + " missing track or weapon")
		return
	check(sprite.texture.resource_path == "res://assets/hd2d/weapons/weapon_%s.png" % weapon, label + " equipment")
	check(sprite.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, label + " filter")
	check(sprite.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, label + " shadows")
	check(sprite.alpha_cut == actor.body.alpha_cut and sprite.modulate == actor.body.modulate, label + " opacity")
	# Transform actual hilt and tip back into the visible relief's native texels.
	var relative := actor.figure.relief.global_transform.affine_inverse() * sprite.global_transform
	var grip := sprite.offset + Vector2(16, 0) - Vector2(sprite.texture.get_width() * .5, 0)
	var point := relative * (Vector3(grip.x, grip.y, 0) * sprite.pixel_size)
	var xy := Vector2(point.x, 192 - point.y)
	check(xy.distance_to(Vector2(row.hand_pivot_px[0], row.hand_pivot_px[1])) < .01, label + " grip")
	check(signf(point.z) == (1. if row.z_order == "front" else -1.), label + " depth")
	var blade := relative.basis.x * sprite.pixel_size * 48.
	var expected := Vector2.RIGHT.rotated(deg_to_rad(row.angle_deg)) * (48. * float(row.scale))
	check(Vector2(blade.x, -blade.y).distance_to(expected) < .01, label + " angle and scale")


func run() -> void:
	await process_frame
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "initial orphans")
	check(data.load_file("res://data/game/classic.json").ok, "content")
	app = APP.instantiate()
	var folder := "/tmp/codextmp/fmj-layer-%d" % OS.get_process_id()
	app.saves = SaveStore.new(folder.path_join("saves"))
	app.replay_directory = folder.path_join("log")
	root.add_child(app)
	app.set_process(false)
	vm = app.session
	stage = app.stage
	fixture("2:1:3")
	vm.state.inventory["6:7:9"] = 1
	fight([6])
	check(not Anim.is_layered_weapon("hero_battle_idle"), "idle opt-out")
	check(Anim.weapon_track("hero_attack", -1).is_empty(), "negative frame")
	check(Anim.weapon_track("hero_battle_attack", 16).is_empty(), "past end")
	check(Anim.weapon_track("hero_battle_idle", 0).is_empty(), "no unrelated fallback")
	var original := Anim._info
	Anim._info = original.duplicate(true)
	Anim._info.hero_battle_attack.layered_weapon = false
	check(attack(0, 8).weapon_sprite == null, "baked sheet stays unlayered")
	for slug in HEROES:
		Anim._info[slug + "_battle_attack"].layered_weapon = true
		check(Anim.is_layered_weapon(slug + "_battle_attack"), slug + " opt-in")
	var layers := {}
	for slot in HEROES.size():
		var slug: String = HEROES[slot]
		for frame in 16:
			var actor := attack(slot, frame)
			check_frame(actor, slug, frame, slug)
			layers[Anim.weapon_track("hero_attack", frame).z_order] = true
		stage._active_action = {}
		stage._perform(vm.runtime().combat)
		var idle: FMJPuppet = stage.fighters["party:%d" % slot]
		check(not idle.weapon_sprite.visible and not idle.weapon_sprite.texture, slug + " hidden on idle")
	check(layers.has("front") and layers.has("behind"), "both depth orders")
	check(vm.equip("6:7:9", 4, 0).ok, "battle equip wulong")
	var hero := attack(0, 10)
	check_frame(hero, "hero", 10, "wulong")
	var sprite_ref: WeakRef = weakref(hero.weapon_sprite)
	var texture_ref: WeakRef = weakref(hero.weapon_sprite.texture)
	stage._update_battle({}, 0.)
	check(sprite_ref.get_ref() == null and texture_ref.get_ref() == null, "battle exit released weapon")
	stage._update_battle(vm.runtime().combat, 0.)
	hero = attack(0, 4)
	check_frame(hero, "hero", 4, "wulong")
	sprite_ref = weakref(hero.weapon_sprite)
	texture_ref = weakref(hero.weapon_sprite.texture)
	Anim._info = original
	await app.sound.drain()
	app.queue_free()
	await process_frame
	await process_frame
	check(sprite_ref.get_ref() == null and texture_ref.get_ref() == null, "queue_free released weapon")
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(after == 0, "orphan nodes %d" % after)
	OS.remove_logger(watch)
	errors.append_array(watch.errors)
	for error in errors:
		push_error(error)
	print("FMJ_LAYERED_WEAPON_PASS" if errors.is_empty() else "FMJ_LAYERED_WEAPON_FAIL", " orphans=", after)
	quit(0 if errors.is_empty() else 1)
