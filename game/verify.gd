extends SceneTree

var failures := 0

func check(result: bool, message: String) -> void:
	if not result:
		push_error(message)
		failures += 1

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var scene = preload("res://gallery.tscn").instantiate()
	root.add_child(scene)
	for i in scene.COUNT:
		scene.select(i)
		check(scene.item.mesh != null and scene.item.mesh.get_surface_count() > 0, "Missing surface")
		check(scene.item.transform.is_finite() and scene.pivot.transform.is_finite(), "Invalid transform")
		check(scene.caption.text.ends_with(scene.order[i]) and not scene.NAMES[scene.order[i]].is_empty(), "Incorrect label")
	scene.select(-1)
	check(scene.cursor == scene.COUNT - 1, "Wraparound")
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_RIGHT
	scene._unhandled_key_input(event)
	check(scene.cursor == 0, "Next")
	event.keycode = KEY_SPACE
	scene._unhandled_key_input(event)
	check(not scene.spinning, "Pause")
	scene.free()
	core_checks()
	print("Public checks: ", failures, " failures")
	quit(0 if failures == 0 else 1)

func core_checks() -> void:
	const Session = preload("res://src/chapter1/chapter_session.gd")
	const MapGeometry = preload("res://src/chapter1/chapter_map_geometry.gd")
	const Combat = preload("res://src/chapter1/chapter_combat.gd")
	var battle := Combat.new()
	battle.configure({})
	var bag := {}
	for i in Session.BAG_TYPES:
		bag[str(i)] = 1
	check(Session.bag_room(bag, "new") == 0, "Bag limit")
	check(Session.bag_room(bag, "0") == Session.STACK_LIMIT - 1, "Existing stack")
	bag["0"] = 0
	check(Session.bag_room(bag, "new") == Session.STACK_LIMIT, "Empty slot")
	var grid := {"width":3, "height":1, "cells":[{"walkable":true}, {"walkable":false}, {"walkable":true}]}
	var mask := MapGeometry.region_mask(grid, Vector2i.ZERO)
	check(mask.cells == PackedByteArray([1, 1, 0]), "Disconnected tile")
	check(not ChapterContent.new().load_file("res://missing.json").ok, "Missing catalog")
