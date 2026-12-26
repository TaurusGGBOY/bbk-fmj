class_name FieldEventProbe
extends RefCounted
## Strictly read-only tracer for deterministic GUT field events (rewards & cross-map portals).
## Never writes to vm.state, never calls _trigger/pump/_execute, and never rolls encounter RNG.


static func tile_step_event(raw_event: int) -> int:
	return raw_event + 40 if raw_event != 0 else 0


static func tile_action_event(raw_event: int) -> int:
	var event := ((raw_event + 40) & 255) if raw_event != 0 else 0
	return event if event >= 1 and event <= 80 else 0


static func trace(vm: ChapterSession, address: int, budget := 128) -> Dictionary:
	if not vm or address <= 0:
		return {"kind": "none"}
	var rt := vm.runtime()
	var script_id: String = str(rt.get("script", ""))
	if script_id.is_empty():
		return {"kind": "none"}
	var origin_map: String = str(vm.state.get("world", {}).get("map_id", ""))
	var flags := {}
	var vars := {}
	var visited := {}
	var loaded_map := ""
	var loaded_entry := Vector2i.ZERO
	var addr := address
	for _step in budget:
		if addr <= 0:
			break
		var visit_key := "%s:%d" % [script_id, addr]
		if visited.has(visit_key):
			break
		visited[visit_key] = true
		var op := vm.content.instruction(script_id, addr)
		if op.is_empty():
			break
		addr = int(op.address) + int(op.size)
		var args: Array = op.args
		match str(op.name):
			"GAINGOODS":
				var goods_id := "6:%d:%d" % [int(args[0]), int(args[1])]
				if loaded_map.is_empty() and vm.content.goods.has(goods_id):
					return {"kind": "pickup", "goods": goods_id}
				break
			"GAINMONEY":
				if loaded_map.is_empty():
					return {"kind": "pickup", "money": int(args[0])}
				break
			"IF":
				var fid := int(args[0])
				if bool(flags.get(fid, vm.flag(fid))):
					addr = int(args[1])
			"IFCMP":
				var vkey := str(int(args[0]))
				var cur := int(vars.get(vkey, int(rt.variables.get(vkey, 0))))
				if cur == int(args[1]):
					addr = int(args[2])
			"GOTO":
				addr = int(args[0])
			"SETEVENT", "CLREVENT":
				flags[int(args[0])] = op.name == "SETEVENT"
			"SET":
				vars[str(int(args[0]))] = int(args[1])
			"ADD":
				var akey := str(int(args[0]))
				var total := int(vars.get(akey, int(rt.variables.get(akey, 0)))) + int(args[1])
				vars[akey] = ((total + 2147483648) & 0xffffffff) - 2147483648
			"DELETEBOX", "DELETENPC", "DELALLNPC", "SETSCENENAME", "SHOWSCENENAME", "ENABLESAVE", "DISABLESAVE", "FIGHTDISENABLE", "INITFIGHT":
				pass
			"LOADMAP":
				var map_id := "2:%d:%d" % [int(args[0]), int(args[1])]
				if not vm.content.maps.has(map_id):
					return {"kind": "none"}
				loaded_map = map_id
				loaded_entry = Vector2i(int(args[2]), int(args[3]))
			"STARTCHAPTER":
				var next_script := "1:%d:%d" % [int(args[0]), int(args[1])]
				if not vm.content.scripts.has(next_script):
					break
				if not loaded_map.is_empty() and loaded_map != origin_map:
					return {
						"kind": "portal",
						"map_id": loaded_map,
						"script": next_script,
						"entry": loaded_entry,
					}
				var list: Array = vm.content.scripts[next_script].instructions
				if list.is_empty():
					break
				# Match ChapterSession._start_script(): clear local vars 200..239.
				for v in range(200, 240):
					vars[str(v)] = 0
				script_id = next_script
				addr = int(list[0].address)
			"CALLBACK", "RETURN":
				if not loaded_map.is_empty() and loaded_map != origin_map:
					return {
						"kind": "portal",
						"map_id": loaded_map,
						"script": script_id,
						"entry": loaded_entry,
					}
				return {"kind": "none"}
			_:
				if not loaded_map.is_empty() and loaded_map != origin_map:
					return {
						"kind": "portal",
						"map_id": loaded_map,
						"script": script_id,
						"entry": loaded_entry,
					}
				return {"kind": "none"}
	if not loaded_map.is_empty() and loaded_map != origin_map:
		return {
			"kind": "portal",
			"map_id": loaded_map,
			"script": script_id,
			"entry": loaded_entry,
		}
	return {"kind": "none"}


static func has_valid_approach(
	vm: ChapterSession, map_size: Vector2i, cell: Vector2i, via_step: bool
) -> bool:
	var map_id: String = str(vm.state.get("world", {}).get("map_id", ""))
	if map_id.is_empty():
		return false
	var bounds := Rect2i(Vector2i.ZERO, map_size)
	for dir in ChapterSession.DIRECTIONS:
		var from: Vector2i = cell - dir
		if not bounds.has_point(from):
			continue
		if not bool(vm.content.cell(map_id, from.x, from.y).get("walkable", false)):
			continue
		if not via_step and ChapterSession.interaction_blocked(cell.x, cell.y, dir):
			continue
		return true
	return false
