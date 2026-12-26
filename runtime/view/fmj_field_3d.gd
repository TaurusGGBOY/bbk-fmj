extends "res://view/chapter_world_3d.gd"
## Reconcile the live slot table. No collision, flag or facing writes to the VM.
const Cast = preload("res://view/fmj_cast.gd")
const Puppet = preload("res://view/fmj_puppet.gd")
const EventProbe = preload("res://view/fmj_field_event_probe.gd")
const PORTAL_SHADER = preload("res://view/fmj_portal_ring.gdshader")
var cast: Cast
var actors := {}
var time := 0.
var speaker := -1
var dust := preload("res://view/fmj_dust.gd").new()
var _epoch := -1
var _state := {}
var _look := Vector3.ZERO
var _map := Vector2i.ZERO
var _gate_parts := {}
var _lantern: OmniLight3D
var pickups := {}
var portals := {}
var portal_groups: Array = []
var _tile_events := {}
var _portal_root: Node3D
var _portal_nodes: Array[MeshInstance3D] = []
var _portal_mesh: PlaneMesh
var _portal_material := ShaderMaterial.new()
# Scene objects whose state is authored as individual film frames (door,
# chest etc.) switch to the exact open pose when the script requests it.
const SOLIDS := {
	4: ["Railing", 1.], 5: ["Maple", .84], 6: ["Shutter", 1.], 7: ["Torch", .76],
	8: ["Sword", .79], 9: ["Chest", .81], 10: ["Crag", .58], 11: ["StoneFlight", .95],
	15: ["Chest", .91], 16: ["JadeHorse", .87], 17: ["Finial", .78],
	19: ["Shutter", .94], 20: ["Marker", .66], 21: ["Bell", 1.], 30: ["Straw", 1.],
	40: ["Pillar", .61], 41: ["Offering", 1.], 43: ["Tomes", 1.]
}


func setup(frames: Cast, id: String, weather := "") -> bool:
	cast = frames
	add_child(dust)
	if not build(cast.catalog, id, weather):
		return false
	_map = Vector2i(builder.record.width, builder.record.height)
	_tile_events.clear()
	for c in builder.record.cells:
		var raw := int(c.event)
		if raw == 0:
			continue
		_tile_events[Vector2i(c.x, c.y)] = {
			"raw": raw,
			"step": EventProbe.tile_step_event(raw),
			"action": EventProbe.tile_action_event(raw),
		}
	if not _portal_root:
		_portal_root = Node3D.new()
		_portal_root.name = "PortalHints"
		add_child(_portal_root)
	if not _portal_mesh:
		_portal_mesh = PlaneMesh.new()
		_portal_mesh.size = Vector2.ONE * 1.88
		_portal_material.shader = PORTAL_SHADER
		_portal_mesh.material = _portal_material
	if builder.gate:
		builder.gate.hide()
	if int(builder.record.tile_set) == 8:
		_lantern = OmniLight3D.new()
		_lantern.light_color = Color("ffbf77")
		_lantern.light_energy = 2.6
		_lantern.omni_range = 5.3
		add_child(_lantern)
	return true


func landscape(seconds: float) -> void:
	time = seconds
	var night := .5 - .5 * cos(time * .105)
	_shaft_light(night)
	sun.light_color = Color(profile[2]).lerp(Color("769dec"), night)
	sun.light_energy = lerpf(profile[3], .48, night)
	camera.environment.ambient_light_energy = lerpf(profile[1], .31, night)
	camera.environment.fog_light_color = Color(profile[4]).lerp(Color("293e70"), night)
	builder.set_mist(camera.environment.fog_light_color)
	for light in _lamps:
		light.light_energy = lerpf(profile[5], 2.9, night)
	if builder.record.id == "2:1:4":
		camera.fov = 20. + 1.35 * sin(time * .27)
		track(Vector3(13.7 + .85 * cos(time * .22), .46, 5.), 29., -6. + 4. * sin(time * .21))
		return
	camera.fov = 26.0 + 1.3 * cos(time * .153)
	track(
		Vector3(17.85 + .65 * sin(time * .17), 3.58, 8.8 + .42 * sin(time * .21)),
		30.,
		-6. + 3. * sin(time * .12)
	)


func receive_patrol(session: ChapterSession, events: Array) -> void:
	if _epoch != session.map_load_sequence or not is_same(_state, session.state):
		return
	for event in events:
		if event.type == "npc_moved" and actors.has(event.slot):
			var actor: Puppet = actors[event.slot]
			actor.patrol_step(Vector2(event.from_x, event.from_y), Vector2(event.x, event.y))


func sync(session: ChapterSession, motion: Dictionary, delta: float) -> void:
	time += delta
	var rt := session.runtime()
	var w: Dictionary = session.state.world
	var reset := _epoch != session.map_load_sequence or not is_same(_state, session.state)
	if reset:
		_clear()
		_epoch = session.map_load_sequence
		_state = session.state
	_find_pickups(session)
	var live := {}
	for obj in rt.objects.values():
		if _hidden_object(obj):
			continue
		live[int(obj.slot)] = obj
	if not session.state.party.is_empty():
		live[0] = {
			"kind": 1,
			"resource": session.state.party[0],
			"x": w.x,
			"y": w.y,
			"facing": w.facing,
			"step": w.step,
			"slot": 0
		}
	for slot in actors.keys():
		if not live.has(slot) or actors[slot].resource != live[slot].resource:
			actors[slot].free()
			actors.erase(slot)
	_gate_parts.clear()
	for slot in live:
		var obj: Dictionary = live[slot]
		if builder.gate and int(obj.kind) == 4 and int(obj.index) in [1, 2, 3]:
			_gate_parts[int(obj.index)] = obj
	var assembled := _gate_parts.size() == 3
	if builder.gate:
		builder.gate.visible = assembled
	var last_speaker := speaker
	speaker = _partner(live, rt.request)
	var player := Vector2(w.x, w.y)
	var nearest_torch: OmniLight3D
	for slot in live:
		var obj: Dictionary = live[slot]
		if assembled and obj in _gate_parts.values():
			if actors.has(slot):
				actors[slot].free()
				actors.erase(slot)
			continue
		var target := Vector2(obj.x, obj.y)
		if not actors.has(slot):
			var fresh := Puppet.new()
			fresh.cell = target
			fresh.resource = obj.resource
			fresh.name = "Slot%d" % slot
			actors[slot] = fresh
			add_child(fresh)
		var actor: Puppet = actors[slot]
		var moving: bool = motion.get("slot", -1) == slot
		var base_speed := Puppet.PLAYER_WALK_SPEED if slot == 0 else Puppet.NPC_WALK_SPEED
		var grace := 0.075 if slot == 0 else 0.12
		var walking := actor.travel(
			motion.position if moving else target, delta, moving, base_speed, grace
		)
		if slot == 0:
			player = actor.cell
		actor.visible = Rect2(Vector2.ZERO, Vector2(_map)).has_point(actor.cell)
		if not actor.visible:
			continue
		actor.position = _foot(actor.cell)
		var step := int(obj.step)
		actor.facing = int(obj.facing)
		if moving:
			actor.facing = int(motion.facing)
			step = int(motion.step)
		elif walking and slot != 0 and actor.travel_facing >= 0:
			actor.facing = actor.travel_facing
		elif (
			int(obj.kind) != 4
			and rt.request.get("kind") != "pose"
			and int(obj.get("move_mode", 0)) in [0, 3]
		):
			step = 1
		if speaker > 0 and slot in [0, speaker]:
			if last_speaker != speaker:
				actor.nod = 0.
			var other: Dictionary = live[speaker if slot == 0 else 0]
			var diff := Vector2(other.x, other.y) - target
			if diff.x:
				actor.facing = 1 if diff.x > 0 else 3
			elif diff.y:
				actor.facing = 2 if diff.y > 0 else 0
		if (
			walking
			and actor.contact == 0.
			and int(obj.kind) != 4
			and int(builder.record.tile_set) in [1, 2, 9]
		):
			dust.land(
				actor.position, Color("dfce94") if builder.record.tile_set == 2 else Color("eadac1")
			)
		_draw_slot(actor, obj, step, walking, session)
		if _web and actor.lamp:
			actor.lamp.hide()
			if (
				actor.lamp.light_energy > 0.
				and (
					not nearest_torch
					or (
						actor.cell.distance_squared_to(player)
						< nearest_torch.get_parent().cell.distance_squared_to(player)
					)
				)
			):
				nearest_torch = actor.lamp
	if nearest_torch:
		nearest_torch.show()
	dust.advance(delta, camera.basis)
	var centre := player
	if session.state.party.is_empty():
		centre = Vector2(w.camera_x + 4, w.camera_y + 3)
	builder.reveal_player(_foot(player), actors.has(0) and actors[0].visible)
	if not motion.is_empty() and int(motion.slot) != 0:
		centre = centre.lerp(motion.position, .48)
	var target := _foot(centre) + Vector3.UP * .69
	var margin := Vector2(minf(6.25, (_map.x - 1) * .5), minf(4.3, (_map.y - 1) * .5))
	if builder.record.id == "2:1:2":
		margin.x = 7.3
	# A landscape edge clamp can push the hero entirely out of portrait view.
	var screen := get_viewport().get_visible_rect().size
	margin.x *= minf(1., screen.aspect() / 1.6)
	target.x = clampf(target.x, margin.x, _map.x - 1 - margin.x)
	target.z = clampf(target.z, margin.y, _map.y - 1 - margin.y)
	_look = target if reset else _look.lerp(target, 1. - exp(-delta * 6.5))
	var interior := int(builder.record.tile_set) in [3, 5, 6, 7, 8]
	camera.fov = 16.8 if interior else 18.8
	var tilt := 38. if interior else 33.
	if _lantern:
		_lantern.position = _foot(player) + Vector3(-.55, 1.85, .74)
		tilt = 47.
	if builder.gate and builder.gate.visible:
		var glimpse := 1. - smoothstep(4., 9., player.distance_to(Vector2(22.5, 40.)))
		var framed := _look.lerp(Vector3(22.5, 1.52, 41.5), glimpse * .75)
		camera.fov += 1.8 * glimpse
		track(framed, tilt - 6. * glimpse)
	else:
		track(_look, tilt)
	# At the near corners of the map perspective narrows the visible floor.
	# Correct only a clipped leader, leaving scripted camera pans alone.
	if actors.has(0) and actors[0].visible and (motion.is_empty() or motion.slot == 0):
		var foot: Vector3 = actors[0].position
		var depth := (camera.position - foot).dot(camera.basis.z)
		var half_height := depth * tan(deg_to_rad(camera.fov) * .5)
		var limit := maxf(0., half_height * screen.aspect() - .48)
		camera.position.x = clampf(camera.position.x, foot.x - limit, foot.x + limit)
		# On steep cave views the sole can disappear below the last row.
		var vertical := (foot - camera.position).dot(camera.basis.y)
		camera.position += camera.basis.y * minf(0., vertical + half_height - .12)


func _partner(live: Dictionary, request: Dictionary) -> int:
	if not live.has(0) or request.get("kind") != "dialogue":
		return -1
	var who := -1
	var closest := 3.
	var player := Vector2(live[0].x, live[0].y)
	for slot in live:
		var obj: Dictionary = live[slot]
		if slot == 0 or int(obj.kind) != 2:
			continue
		var diff := Vector2(obj.x, obj.y) - player
		var dist := diff.length()
		if diff == Vector2(ChapterSession.DIRECTIONS[int(live[0].facing)]):
			return slot
		if dist < closest:
			closest = dist
			who = slot
	return who


func _draw_slot(
	actor: Puppet, obj: Dictionary, step: int, walking: bool, session: ChapterSession
) -> void:
	var prop := int(obj.kind) == 4
	var face := actor.facing if prop else actor.orient(walking)
	var rest: Texture2D
	var cycling := not prop and (walking or absf(actor.swing)>.001) and not actor.resource.begins_with("3:3:")
	# The two native vertical strides lift the same boot. Articulate
	# the neutral mesh instead, keeping the scabbard, hips and stance fixed.
	var axial := cycling and face % 2 == 0 and actor.resource.begins_with("3:1:")
	if axial:
		step = 1
	elif cycling:
		step = 0 if actor.swing >= 0. else 2
		rest = cast.texture(cast.key(actor.resource, face, 1))
	var k := cast.key(actor.resource, face, step)
	var tex := (
		cast.stride(actor.resource, face, step) if cycling and not axial else cast.texture(k)
	)
	if not tex:
		return
	actor.frame_key = k
	var grid: Array = cast.catalog.artwork.get(k, {}).get("grid_anchor", [.5, .88])
	var offset := (tex.get_width() - 32.) * .5 if prop and grid[0] == 0 else 0.
	var unit := 1. / 32. if prop else (.0275 * (32. / maxf(32., float(tex.get_width()))))
	var fit_player: bool = obj.slot == 0 and actor.body.texture != tex
	actor.set_frame(tex, camera.basis, unit, offset)
	if prop:
		var n := int(obj.index)
		var frame := ChapterWorld.sprite_frame(step)
		if SOLIDS.has(n) and not actor.model:
			var part: Array = SOLIDS[n]
			actor.model = MeshInstance3D.new()
			actor.model.mesh = cast.catalog.meshes[part[0]]
			actor.model.scale = Vector3.ONE * part[1]
			actor.add_child(actor.model)
		actor.prop(camera.basis, n, frame, time)
		if actor.model:
			actor.model.visible = n not in [9,15,19] or frame == 0
			actor.body.hide()
			if n == 7:
				actor.model.material_override = builder._material("Torch") if frame else null
		if n not in [11,12,14,25,26,27] and (not actor.model or not actor.model.visible):
			# Preserve authored event poses on sculpted geometry, including
			# the bound painter, fallen fighters and transformations.
			cast.dress(actor)
			actor.figure.show()
		elif actor.figure:
			actor.figure.hide()
	else:
		var prompt := (
			int(obj.kind) == 2
			and session.ready()
			and session.content.event_address(session.runtime().script, obj.slot) > 0
		)
		cast.dress(actor,rest)
		# Integrate character sprite tint/emission with active scene lighting (day vs cavern/night/rain).
		if not profile.is_empty():
			var is_dark := int(builder.record.tile_set) in [3, 5, 6, 7, 8] or bool(profile[6])
			var amb_col := Color(profile[0]).lerp(Color(profile[2]), 0.35)
			actor.figure.ink.set_shader_parameter("env_tint", amb_col)
			actor.figure.ink.set_shader_parameter("env_mix", 0.34 if is_dark else 0.14)
			actor.figure.ink.set_shader_parameter("self_lit", 0.14 if is_dark else 0.24)
			actor.figure.ink.set_shader_parameter("rim_light", 0.22 if is_dark else 0.12)
		if fit_player:
			# Reuse the cropped mesh bounds. Only the leader needs a painted silhouette.
			var box: Rect2i = cast.boxes[tex]
			var height := float(tex.get_height())
			var trim := height * .5 - actor.body.offset.y
			actor.rim.set_shader_parameter("player_frame", Vector3(box.size.y, box.end.y, trim) / height)
		if obj.slot == 0:
			# The raised ankle and a turning shoulder project in front of the sprite plane.
			actor.rim.set_shader_parameter("motion_depth", Vector2(absf(actor.turn), absf(actor.swing) if axial else 0.))
		actor.figure.ink.set_shader_parameter("foot_phase", actor.swing if axial else 0.)
		actor.figure.ink.set_shader_parameter("toward", face == 2)
		if absf(actor.turn)>.001 and not actor.resource.begins_with("3:3:"):
			# Aim the head first. For a reversal, visit the side view before the back.
			var neighbour := posmod(face + int(signf(actor.turn)),4)
			var adjacent := cast.texture(cast.key(actor.resource,neighbour,step))
			actor.figure.ink.set_shader_parameter("profile",adjacent)
			actor.figure.ink.set_shader_parameter("leading",actor.turn*actor.turn_direction > 0.)
			actor.figure.ink.set_shader_parameter("along_x",face % 2 == 1)
		actor.pose(camera.basis, time, walking, prompt)


func surface_material_at(cell: Vector2i) -> String:
	var c := cell.clamp(Vector2i.ZERO, _map - Vector2i.ONE)
	var idx := c.y * _map.x + c.x
	if idx < 0 or idx >= builder.entries.size():
		return "stone"
	var asset: String = str(builder.entries[idx].get("asset", ""))
	var base: String = str(builder.entries[idx].get("base_asset", ""))
	var key := asset if asset in ["water", "lotus", "pond_rockery", "bridge_horizontal", "bridge_vertical", "village_bridge_ns", "city_bridge_floor", "wood_floor", "woven_mat", "grass", "flowers", "dry_grass", "bamboo", "path", "earth", "cave_floor", "flagstone", "stone_floor"] else base
	if key in ["water", "lotus", "pond_rockery"]:
		return "water"
	if key in ["bridge_horizontal", "bridge_vertical", "village_bridge_ns", "wood_floor", "woven_mat"]:
		return "wood"
	if key in ["grass", "flowers", "dry_grass", "bamboo", "path", "earth"]:
		return "grass"
	if int(builder.record.tile_set) == 8 or key == "cave_floor":
		return "cave"
	return "stone"


func _foot(p: Vector2) -> Vector3:
	var cell := Vector2i(p.floor()).clamp(Vector2i.ZERO, _map - Vector2i.ONE)
	var east := mini(cell.x + 1, _map.x - 1)
	var south := mini(cell.y + 1, _map.y - 1)
	var north_y := lerpf(
		builder.position_at(cell).y, builder.position_at(Vector2i(east, cell.y)).y, p.x - cell.x
	)
	var south_y := lerpf(
		builder.position_at(Vector2i(cell.x, south)).y,
		builder.position_at(Vector2i(east, south)).y,
		p.x - cell.x
	)
	return Vector3(p.x, lerpf(north_y, south_y, p.y - cell.y), p.y)


func _clear() -> void:
	dust.marks.clear()
	dust.batch.clear_surfaces()
	for actor in actors.values():
		actor.free()
	actors.clear()
	pickups.clear()
	portals.clear()
	portal_groups.clear()
	for node in _portal_nodes:
		node.free()
	_portal_nodes.clear()


# Follow only immediate, non-interactive reward paths. Never pump a duplicate
# VM, draw from encounter RNG, fire a switch, or read past dialogue/choices.
static func reward_path(vm: ChapterSession, address: int) -> bool:
	return EventProbe.trace(vm, address).get("kind", "none") == "pickup"


static func _hidden_object(obj: Dictionary) -> bool:
	return obj.hidden or obj.get("invisible", false) or obj.resource == Cast.TRANSPARENT


func _find_pickups(vm: ChapterSession) -> void:
	pickups.clear()
	portals.clear()
	portal_groups.clear()
	var interactive := vm.ready()
	var rt := vm.runtime()
	var script_id: String = str(rt.get("script", ""))
	var occupied := {}
	var probe_cache := {}
	var trace_cached := func(addr: int) -> Dictionary:
		if addr <= 0:
			return {"kind": "none"}
		if not probe_cache.has(addr):
			probe_cache[addr] = EventProbe.trace(vm, addr)
		return probe_cache[addr]
	# Same precedence as ChapterSession.interact, including empty map events.
	for at in _tile_events:
		var info: Dictionary = _tile_events[at]
		var action_id := int(info.action)
		if action_id > 0:
			occupied[at] = true
		if not interactive:
			continue
		var step_addr := vm.content.event_address(script_id, int(info.step))
		if step_addr > 0:
			var step_res: Dictionary = trace_cached.call(step_addr)
			if step_res.get("kind") == "portal" and EventProbe.has_valid_approach(vm, _map, at, true):
				portals[at] = {
					"map_id": step_res.map_id,
					"script": step_res.get("script", ""),
					"entry": step_res.get("entry", Vector2i.ZERO),
					"via_step": true,
				}
		if action_id > 0:
			var action_addr := vm.content.event_address(script_id, action_id)
			if action_addr > 0:
				var act_res: Dictionary = trace_cached.call(action_addr)
				if act_res.get("kind") == "pickup":
					pickups[at] = builder.position_at(at) + Vector3.UP * .57
				elif act_res.get("kind") == "portal" and not portals.has(at) and EventProbe.has_valid_approach(vm, _map, at, false):
					portals[at] = {
						"map_id": act_res.map_id,
						"script": act_res.get("script", ""),
						"entry": act_res.get("entry", Vector2i.ZERO),
						"via_step": false,
					}
	for obj in rt.objects.values():
		var at := Vector2i(obj.x, obj.y)
		if not Rect2i(Vector2i.ZERO, _map).has_point(at):
			continue
		if occupied.has(at):
			continue
		occupied[at] = true
		if not interactive or int(obj.kind) != 4:
			continue
		var obj_addr := vm.content.event_address(script_id, int(obj.slot))
		if obj_addr <= 0:
			continue
		var obj_res: Dictionary = trace_cached.call(obj_addr)
		if obj_res.get("kind") == "pickup":
			var height := .72 if _hidden_object(obj) else .94
			pickups[at] = builder.position_at(at) + Vector3.UP * height
		elif obj_res.get("kind") == "portal" and EventProbe.has_valid_approach(vm, _map, at, false):
			portals[at] = {
				"map_id": obj_res.map_id,
				"script": obj_res.get("script", ""),
				"entry": obj_res.get("entry", Vector2i.ZERO),
				"via_step": false,
			}
	_sync_portal_rings(interactive)


func _sync_portal_rings(interactive: bool) -> void:
	if not _portal_root:
		return
	if not interactive or portals.is_empty():
		_portal_root.hide()
		for node in _portal_nodes:
			node.hide()
		return
	_portal_root.show()
	_portal_material.set_shader_parameter("clock", time)
	# One continuous tile event can run down a cliff (后山浮桥). Keep its
	# complete footprint together, with one seal on the walkable approach.
	# Distinct events for the same map still split across height changes.
	var unvisited := {}
	for cell in portals:
		unvisited[cell] = true
	var keys: Array = portals.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x
	)
	for start in keys:
		if not unvisited.has(start):
			continue
		var target_map: String = portals[start].map_id
		var base_y := builder.position_at(start).y
		var event_id := int(_tile_events.get(start, {}).get("raw", 0))
		var cluster: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		unvisited.erase(start)
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			cluster.append(cur)
			for dir in ChapterSession.DIRECTIONS:
				var nb: Vector2i = cur + dir
				if not unvisited.has(nb):
					continue
				if portals[nb].map_id != target_map:
					continue
				var same_event := event_id != 0 and event_id == int(_tile_events.get(nb, {}).get("raw", 0))
				if not same_event and absf(builder.position_at(nb).y - base_y) > 0.35:
					continue
				unvisited.erase(nb)
				queue.append(nb)
		_append_portal_groups(target_map, cluster)
	while _portal_nodes.size() < portal_groups.size():
		var mesh_node := MeshInstance3D.new()
		mesh_node.name = "PortalRing%d" % _portal_nodes.size()
		mesh_node.mesh = _portal_mesh
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_portal_root.add_child(mesh_node)
		_portal_nodes.append(mesh_node)
	for i in _portal_nodes.size():
		var node := _portal_nodes[i]
		if i >= portal_groups.size():
			node.hide()
			continue
		var g: Dictionary = portal_groups[i]
		node.position = _foot(g.center) + Vector3.UP * 0.02
		node.show()


func _append_portal_groups(target_map: String, cluster: Array[Vector2i]) -> void:
	var min_x := cluster[0].x
	var max_x := cluster[0].x
	var min_y := cluster[0].y
	var max_y := cluster[0].y
	for c in cluster:
		min_x = mini(min_x, c.x)
		max_x = maxi(max_x, c.x)
		min_y = mini(min_y, c.y)
		max_y = maxi(max_y, c.y)
	var same_row := min_y == max_y and cluster.size() == (max_x - min_x + 1)
	var same_col := min_x == max_x and cluster.size() == (max_y - min_y + 1)
	if same_row or same_col or cluster.size() == 1:
		var center := Vector2((min_x + max_x) * 0.5, (min_y + max_y) * 0.5)
		portal_groups.append({
			"cells": cluster,
			"map_id": target_map,
			"trigger_center": center,
			"center": _portal_anchor(cluster, center),
		})
	else:
		# Split L-shaped or irregular clusters into clean single-cell rings.
		for c in cluster:
			var center := Vector2(c)
			portal_groups.append({
				"cells": [c],
				"map_id": target_map,
				"trigger_center": center,
				"center": _portal_anchor([c], center),
			})


# A door event can be inside a wall, or on the stone sill of an elevated hall.
# Mark the adjacent landing while keeping every source cell in the event group.
func _landing(at: Vector2i) -> bool:
	if not Rect2i(Vector2i.ZERO, _map).has_point(at):
		return false
	var index := at.y * _map.x + at.x
	return builder.record.cells[index].walkable and builder.entries[index].asset != "stairs"


func _portal_anchor(cluster: Array[Vector2i], center: Vector2) -> Vector2:
	# These paths have a full bamboo canopy and a stone column in front
	# of the threshold. Place the seal on the clear approach, not over them.
	if builder.record.id == "2:1:2" and center == Vector2(4, 3.5):
		return center + Vector2.RIGHT * 1.42
	if builder.record.id == "2:1:1" and center == Vector2(4, 6):
		return center + Vector2.RIGHT * 1.47
	var anchor := center
	var open := true
	for c in cluster:
		if not _landing(c):
			open = false
			break
	# A one-cell gap can be a walkable doorway flanked by walls or trees.
	if open:
		if cluster.size() > 1:
			return center
		var at := cluster[0]
		var sides := 0
		for dir in ChapterSession.DIRECTIONS:
			if _landing(at + dir):
				sides += 1
		if sides > 2:
			return center
	# Prefer the side that opens out into the room, not the map's empty apron.
	var best := 0
	var landing_y := builder.position_at(cluster[0]).y
	for dir in ChapterSession.DIRECTIONS:
		var score := 0
		var near := Vector2.ZERO
		var count := 0
		for cell in cluster:
			# Do not average a lower bank into a doorway on the bridge deck.
			if absf(builder.position_at(cell).y - landing_y) > .35:
				continue
			var nb: Vector2i = cell + dir
			if portals.has(nb) or not _landing(nb):
				continue
			score += 2
			for step in ChapterSession.DIRECTIONS:
				if not portals.has(nb + step) and _landing(nb + step):
					score += 1
			near += Vector2(nb)
			count += 1
		if score > best:
			best = score
			anchor = near / count
	return anchor
