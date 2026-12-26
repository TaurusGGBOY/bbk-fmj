extends Control
## Directed junction diagram. Audited components preserve exit directions.
signal region_selected(key: String)
signal region_opened(key: String)
const Atlas = preload("res://src/chapter1/chapter_road_atlas.gd")
const SPACING := Vector2(240,112)
const CARD := Vector2(150,64)
const DIRS := [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
var regions: Dictionary = {}
var edges: Array = []
var current_key := ""
var labels: Dictionary = {}
var positions: Dictionary = {}
var bounds := Rect2()
var zoom := 1.0
var fitted_zoom := 1.0
var offset := Vector2.ZERO
var dragging := false
var travel := 0.0
var journal: RefCounted
var places = preload("res://src/chapter1/chapter_map_places.gd").new()
var actual_current_key := ""
var selected_key := ""
# The world diagram groups rooms under a town. Confirm the actual picker
# destination even when it shares its highlighted node with other rooms.
var selected_destination := ""
var hovered_key := ""
var route_edges: Array = []
var group_boxes: Array = []
var terrain := {}
var pictures := {}
var label_rects: Dictionary = {}
var degrees: Dictionary = {}
var route_focus := false

func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	resized.connect(fit_map)

func show_world(content: ChapterContent, history: RefCounted) -> void:
	journal = history
	var snapshot: Dictionary = journal.snapshot()
	places.rebuild(content,snapshot.regions)
	regions.clear()
	for key in snapshot.regions:
		if not places.parent.has(key): regions[key] = snapshot.regions[key]
	edges = []
	for key in regions:
		edges.append_array(journal.exits_from(key))
	terrain.clear()
	for key in regions:
		var record: Dictionary = regions[key]
		var map: Dictionary = content.maps.get(record.map_id,{})
		if map.is_empty():
			continue
		var start := Vector2i(int(record.at[0]),int(record.at[1]))
		var mask := preload("res://src/chapter1/chapter_map_geometry.gd").region_mask(map,start)
		var w := int(map.width)
		var h := int(map.height)
		var picture := Image.create(w,h,false,Image.FORMAT_RGBA8)
		var base := Color("587d87") if map.tile_set in [1,2,9] else Color("957964") if map.tile_set in [3,5,6,7] else Color("746681")
		for n in map.cells.size():
			if mask.cells[n] == 0:
				continue
			var tile: Dictionary = map.cells[n]
			var tone := base.lightened(.24 if tile.walkable else .035)
			if tile.walkable or (n >= w and map.cells[n-w].walkable):
				picture.set_pixel(n % w, n / w,Color(tone,.74 if tile.walkable else .47))
		terrain[key] = ImageTexture.create_from_image(picture)
	actual_current_key = journal.current_key
	current_key = places.world_key(actual_current_key)
	positions.clear()
	labels.clear()
	for key in snapshot.regions: labels[key] = places.label(key,journal)
	_layout_regions()
	degrees.clear()
	for edge in edges:
		for key in [edge.from,edge.to]: degrees[key] = int(degrees.get(key,0))+1
	selected_key = current_key
	select_region(current_key)
	fit_map()

func landmark(key: String, texture: Texture2D, visibility: Texture2D) -> void:
	var layer := TextureRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.texture = texture
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.show_behind_parent = true
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://src/chapter1/chapter_map_mask.gdshader")
	paint.set_shader_parameter("visibility_mask",visibility)
	paint.set_shader_parameter("preview",true)
	layer.material = paint
	pictures[key] = layer
	add_child(layer)
	queue_redraw()


func _layout_regions() -> void:
	# Preserve each audited four-direction grid; join connected components using
	# actual departure directions. Only disconnected networks are packed freely.
	var groups: Dictionary = {}
	var membership: Dictionary = {}
	var local: Dictionary = {}
	var ordered: Array = regions.keys()
	ordered.sort_custom(func(a,b): return int(regions[a].order)<int(regions[b].order))
	for key in ordered:
		var source: Dictionary = Atlas.region(key)
		var group: String = "component:"+str(source.component) if not source.is_empty() else "unplaced:"+key
		if not groups.has(group):groups[group]=[]
		groups[group].append(key)
		membership[key]=group
		local[key]=Vector2(source.grid[0],source.grid[1])*SPACING if not source.is_empty() else Vector2.ZERO
	var seeds: Array = groups.keys()
	seeds.sort_custom(func(a,b):return groups[a].size()>groups[b].size())
	var placed: Dictionary = {}
	var networks: Array = []
	for seed in seeds:
		if placed.has(seed):continue
		var members: Array = []
		var pending: Array = [seed]
		placed[seed]=true
		for key in groups[seed]:positions[key]=local[key];members.append(key)
		while not pending.is_empty():
			var group: String = pending.pop_front()
			for edge in edges:
				if not membership.has(edge.from) or not membership.has(edge.to):continue
				var forward: bool = membership[edge.from]==group
				if not forward and membership[edge.to]!=group:continue
				var origin: String = edge.from if forward else edge.to
				var destination: String = edge.to if forward else edge.from
				var next: String = membership[destination]
				if placed.has(next):continue
				var direction: Vector2 = DIRS[edge.direction] if edge.direction>=0 and edge.direction<4 else Vector2.RIGHT
				if not forward:direction=-direction
				var shift: Vector2 = positions[origin]+direction*SPACING-local[destination]
				# Longer straight roads retain direction when another node occupies
				# the nearest grid square. Never collapse distinct route identities.
				for distance in range(1,128):
					shift=positions[origin]+direction*SPACING*distance-local[destination]
					var collision:=false
					for key in groups[next]:
						for taken in members:
							if Rect2(local[key]+shift-CARD*0.5,CARD).grow(12).intersects(_rect(taken)):collision=true;break
						if collision:break
					if not collision:break
				for key in groups[next]:positions[key]=local[key]+shift;members.append(key)
				placed[next]=true
				pending.append(next)
		networks.append(members)
	var packed: Array[Rect2] = []
	var first:=true
	group_boxes.clear()
	for members in networks:
		var local_bounds: Rect2 = _rect(members[0])
		for key in members:local_bounds=local_bounds.merge(_rect(key))
		var group_size: Vector2 = local_bounds.size+Vector2(32,32)
		var cursor:=Vector2.ZERO
		var candidates: Array[Vector2]=[Vector2.ZERO]
		for box in packed:
			candidates.append(Vector2(box.end.x+48,box.position.y))
			candidates.append(Vector2(box.position.x,box.end.y+48))
		var best_cost:=INF
		for candidate in candidates:
			var trial:=Rect2(candidate,group_size)
			var collision:=false
			for taken in packed:
				if trial.grow(12).intersects(taken):collision=true;break
			if collision:continue
			var total: Rect2 = trial if first else bounds.merge(trial)
			var cost:=pow(maxf(total.size.x/1.6,total.size.y),2)*1.6+total.get_area()*0.1
			if cost<best_cost:best_cost=cost;cursor=candidate
		var shift:=cursor-local_bounds.position+Vector2(16,16)
		for key in members:positions[key]+=shift
		var box:=Rect2(cursor,group_size)
		group_boxes.append({"rect":box,"title":labels[members[0]],"count":members.size()})
		bounds=box if first else bounds.merge(box)
		first=false
		packed.append(box)

func select_region(key: String) -> void:
	route_focus=false
	selected_destination = key
	selected_key = places.world_key(key)
	route_edges = journal.route_to(key) if journal != null else []
	queue_redraw()

func focus_route() -> void:
	route_focus=true
	var points: Array = [current_key,selected_key]
	for edge in route_edges:
		points.append(places.world_key(edge.from))
		points.append(places.world_key(edge.to))
	var box := Rect2()
	var initial := true
	for key in points:
		if not positions.has(key): continue
		box = _rect(key) if initial else box.merge(_rect(key))
		initial = false
	if initial: return
	zoom = clampf(minf((size.x-80)/box.size.x,(size.y-100)/box.size.y),0.1,1.25)
	offset = size*0.5-box.get_center()*zoom
	queue_redraw()

func _rect(key: String) -> Rect2:
	return Rect2(positions[key]-CARD*0.5,CARD)

func fit_map() -> void:
	route_focus=false
	if regions.is_empty(): return
	fitted_zoom=minf((size.x-48.0)/bounds.size.x,(size.y-48.0)/bounds.size.y)
	zoom=clampf(fitted_zoom,0.1,1.72 if regions.size() <= 2 else 1.25)
	offset=size*0.5-bounds.get_center()*zoom
	queue_redraw()

func center_player() -> void:
	if not positions.has(current_key): return
	zoom=maxf(zoom,1.0)
	offset=size*0.5-positions[current_key]*zoom
	queue_redraw()

func zoom_by(factor: float, anchor := Vector2(-1,-1)) -> void:
	if anchor.x<0: anchor=size*0.5
	var point:Vector2=(anchor-offset)/zoom
	zoom=clampf(zoom*factor,minf(fitted_zoom*0.6,0.3),2.0)
	offset=anchor-point*zoom
	_place()

func _place() -> void:
	offset.x=clampf(offset.x,48.0-bounds.end.x*zoom,size.x-48.0-bounds.position.x*zoom)
	offset.y=clampf(offset.y,48.0-bounds.end.y*zoom,size.y-48.0-bounds.position.y*zoom)
	queue_redraw()

func _hit_region(at: Vector2) -> String:
	for key in label_rects:
		if label_rects[key].has_point(at):return str(key)
	for key in pictures:
		if pictures[key].visible and pictures[key].get_rect().has_point(at):
			return key
	var nearest := ""
	var distance := 14.0
	for key in regions:
		if not _display_key(key):continue
		var gap: float=at.distance_to(positions[key]*zoom+offset)
		if gap<distance:nearest=key;distance=gap
	return nearest

func _get_tooltip(at: Vector2) -> String:
	for key in regions:
		if _hit_region(at)==key:
			var parts:Array[String]=[labels[key]]
			for room in places.children.get(key,[]): parts.append("室内 · "+journal.title_for(room))
			for edge in journal.exits_from(key,true):
				parts.append((["北 ↑","东 →","南 ↓","西 ←"][edge.direction] if edge.direction>=0 else "连接")+"  "+journal.title_for(edge.to))
			return "\n".join(parts)
	return "拖动浏览全部已探索区域；滚轮缩放，点选查看出口。"

func _gui_input(event: InputEvent) -> void:
	var pad_accept: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A
	if (pad_accept or event.is_action_pressed("ui_accept")) and regions.has(selected_key):
		region_opened.emit(selected_destination)
		accept_event()
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed: zoom_by(1.2,event.position)
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed: zoom_by(1.0/1.2,event.position)
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				if event.double_click:
					for key in regions:
						if _hit_region(event.position)==key: region_opened.emit(key); return
				dragging=true
				travel=0.0
				grab_focus()
			else:
				if dragging and travel<6.0:
					var at: Vector2 = (event.position-offset)/zoom
					for key in regions:
						if _hit_region(event.position)==key:
							select_region(key)
							region_selected.emit(key)
							break
				dragging=false
		accept_event()
	elif event is InputEventMouseMotion and not dragging:
		hovered_key = ""
		for key in regions:
			if _hit_region(event.position)==key: hovered_key=key; break
		queue_redraw()
	elif event is InputEventMouseMotion and dragging:
		travel+=event.relative.length()
		offset+=event.relative
		_place()
		accept_event()
	elif event is InputEventMagnifyGesture:
		zoom_by(event.factor,event.position)
		accept_event()
	elif event is InputEventPanGesture:
		offset-=event.delta*16.0
		_place()
		accept_event()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: zoom_by(1.2)
			KEY_MINUS,KEY_KP_SUBTRACT: zoom_by(1.0/1.2)
			KEY_0,KEY_HOME: fit_map()
			KEY_UP: offset.y+=36.0; _place()
			KEY_DOWN: offset.y-=36.0; _place()
			KEY_LEFT: offset.x+=36.0; _place()
			KEY_RIGHT: offset.x-=36.0; _place()
			_: return
		accept_event()

func _arrow(at: Vector2, direction: Vector2, color: Color) -> void:
	var tip:=at
	var tail:=at-direction*8.0
	var perpendicular:=direction.orthogonal()*3.8
	draw_colored_polygon(PackedVector2Array([tip,tail+perpendicular,tail-perpendicular]),color)

func _display_key(key: String) -> bool:
	if not route_focus or key in [current_key,selected_key]:return true
	for step in route_edges:
		if key in [places.world_key(step.from),places.world_key(step.to)]:return true
	return false

func _edge_on_route(edge: Dictionary) -> bool:
	for step in route_edges:
		if places.world_key(step.from)==edge.from and places.world_key(step.to)==edge.to: return true
	return false

func _node_size(key: String) -> Vector2:
	var font:=get_theme_default_font()
	var font_size:=clampi(int(29*zoom),12,21)
	var lines:PackedStringArray=str(labels[key]).replace(" · ","\n").split("\n")
	var result:=Vector2(0,lines.size()*(font_size+2)+4)
	for line in lines:result.x=maxf(result.x,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+8)
	return result

func _edge_path(edge: Dictionary) -> PackedVector2Array:
	var a: Vector2 = positions[edge.from]*zoom+offset
	var b: Vector2 = positions[edge.to]*zoom+offset
	var direction: Vector2 = DIRS[edge.direction] if edge.direction>=0 and edge.direction<4 else Vector2.RIGHT
	var delta:=b-a
	var source_size:=_node_size(edge.from)
	var target_size:=_node_size(edge.to)
	var source_radius:float=(source_size.x if absf(direction.x)>0.5 else source_size.y)*0.5+2
	var target_radius:float=(target_size.x if absf(direction.x)>0.5 else target_size.y)*0.5+2
	var start:=a+direction*source_radius
	var finish:=b-direction*target_radius
	if absf(delta.cross(direction))<0.1 and delta.dot(direction)>source_radius+target_radius:
		return PackedVector2Array([start,finish])
	var departure:=a+direction*(source_radius+maxf(12,SPACING.y*zoom*0.2))
	var approach:=b-direction*(target_radius+maxf(12,SPACING.y*zoom*0.2))
	var points: Array[Vector2]=[start,departure]
	# Orthogonal bends carry a connection around the schematic without claiming
	# that a diagonal screen segment is a different in-game exit direction.
	if absf(direction.y)>0.5:
		var lane: float=(a.x+b.x)*0.5 if absf(delta.x)>48 else maxf(a.x,b.x)+48
		points.append(Vector2(lane,departure.y));points.append(Vector2(lane,approach.y))
	else:
		var lane: float=(a.y+b.y)*0.5 if absf(delta.y)>48 else maxf(a.y,b.y)+48
		points.append(Vector2(departure.x,lane));points.append(Vector2(approach.x,lane))
	points.append(approach);points.append(finish)
	var result:=PackedVector2Array()
	for point in points:
		if result.is_empty() or point.distance_to(result[-1])>0.01:result.append(point)
	return result

func _draw() -> void:
	var font:=get_theme_default_font()
	var icons := zoom > .31
	for key in pictures:
		var layer: TextureRect = pictures[key]
		layer.visible = icons and _display_key(key) and positions.has(key)
		if layer.visible:
			var dims := layer.texture.get_size()
			var h := 137. if regions.size() <= 2 and bounds.size.y < 132. else 82.
			layer.size = dims * minf(198./dims.x,h/dims.y) * zoom
			layer.position = positions[key]*zoom+offset-layer.size*Vector2(.5,.82)
	if icons and pictures.is_empty():
		for key in regions:
			if not _display_key(key) or not terrain.has(key):
				continue
			var image: Texture2D = terrain[key]
			var scale_factor := minf(190. / image.get_width(),100. / image.get_height()) * zoom
			var extent := image.get_size()*scale_factor
			var place: Vector2 = positions[key]*zoom+offset
			draw_texture_rect(image,Rect2(place-extent*.5,extent),false,Color(1.,1.,1.,.93 if key in [selected_key,current_key] else .62))


	# All connectors are roads, including edges with the legacy layout-only
	# special flag. Arrows express verified travel direction, never teleportation.
	for edge in edges:
		if not positions.has(edge.from) or not positions.has(edge.to):continue
		if route_focus and not _edge_on_route(edge):continue
		var active:=_edge_on_route(edge)
		var adjacent: bool = edge.from==selected_key or edge.to==selected_key
		var color:=Color("ff9d70") if active else (Color("b7e2ee") if adjacent else Color("8c9eab"))
		var path:=_edge_path(edge)
		var width:=3.0 if active else 1.4
		for i in range(1,path.size()):draw_line(path[i-1],path[i],color,width,true)
		if path.size()>1:
			_arrow(path[-1],(path[-1]-path[-2]).normalized(),color)
			if active:_arrow(path[0].lerp(path[1],0.7),(path[1]-path[0]).normalized(),color)
		if active:
			var step_number:=1
			for step in route_edges:
				if places.world_key(step.from)==edge.from and places.world_key(step.to)==edge.to:break
				step_number+=1
			var departure:String=["北口","东口","南口","西口"][edge.direction] if edge.direction>=0 else "连接处"
			var text:="%d · %s"%[step_number,departure]
			var at:Vector2=path[0].lerp(path[1],0.5)
			var direction:Vector2=(path[1]-path[0]).normalized()
			at+=Vector2(48,0) if absf(direction.y)>0.5 else Vector2(0,-20)
			draw_rect(Rect2(at-Vector2(38,14),Vector2(76,28)),Color("131928"))
			draw_string(font,at+Vector2(-30,6),text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("ffb493"))
	label_rects.clear()
	var font_size:=clampi(int(29*zoom),12,21)
	var occupied: Dictionary = {}
	var sorted := regions.keys()
	sorted.sort_custom(func(a,b): return _label_priority(a) > _label_priority(b))
	for key in sorted:
		if not _display_key(key):continue
		var at: Vector2=positions[key]*zoom+offset
		if not Rect2(Vector2.ZERO,size).grow(40).has_point(at):continue
		var current:bool=key==current_key
		var selected:bool=key==selected_key
		var text: String=labels[key]
		var lines: PackedStringArray=text.replace(" · ","\n").split("\n")
		var label_size:=Vector2(0,lines.size()*(font_size+2)+4)
		for line in lines:label_size.x=maxf(label_size.x,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+8)
		var box:=Rect2(at-label_size*0.5,label_size)
		# Source can reuse an identical schematic position for distinct identities.
		# Keep independently selectable stacked cards at that one junction.
		if zoom < .44 and not selected and not current:
			var overlap := false
			for previous in label_rects.values():
				if box.grow(2.).intersects(previous):
					overlap = true
					break
			if overlap and key != hovered_key:
				draw_circle(at,3,Color("b0c8de"))
				continue
		var stack:int=occupied.get(at,0)
		occupied[at]=stack+1
		box.position.y+=stack*(label_size.y+3)
		label_rects[key]=box
		var paper := Color("f6f3e9") if selected else Color("161f32")
		var text_color := Color("22263b") if selected else Color("fffbf2") if current else Color("d7e5f4")
		draw_rect(box.grow(2.),paper)
		if selected:
			var foot := box.end + Vector2(2,2)
			draw_line(Vector2(box.position.x-2,foot.y),foot,Color("ea805c"),3,true)
		for index in lines.size():
			var line_width:=font.get_string_size(lines[index],HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
			draw_string(font,Vector2(box.get_center().x-line_width*0.5,box.position.y+2+font_size+index*(font_size+2)),lines[index],HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,text_color)
		if current:
			draw_circle(box.position-Vector2(2,2),6,Color("11182b"),true,-1,true)
			draw_circle(box.position-Vector2(2,2),4.5,Color("9ce6f5"),true,-1,true)


func _label_priority(key: String) -> int:
	if key==selected_key:return 100
	if key==current_key:return 99
	if key==hovered_key:return 98
	if places.children.has(key):return 90
	if not "|r:" in key:return 80
	return int(degrees.get(key,0))
