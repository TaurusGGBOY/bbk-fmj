extends Panel
## Discovered-world atlas and read-only local map inspection.
const Ink = preload("res://view/fmj_ink.gd")
var app: Control
var canvas: Control
var global_canvas: Control
var detail_canvas: Control
var subtitle: Label
var footer: Label
var side := Control.new()
var area_picker := OptionButton.new()
var capture: SubViewport
var map_world: ChapterWorld
var selected_key := ""
var render_ready := false
var mask_cells := PackedByteArray()
var visible_bounds := Rect2()
var global_button: Button
var region_button: Button

func _init(owner_app: Control) -> void:
	app = owner_app
	name = "MapBrowser"

func _ready() -> void:
	size = Ink.PAGE.size
	Ink.clear(self)
	Ink.shade(self,[Color("10162acb"),Color("131a2cf7"),Color("111730fa"),Color("161d31f0"),Color("13182af3")])
	Ink.label(self,"山河图",Rect2(11,23,190,78),39,Ink.LIGHT,Ink.BRUSH)
	subtitle = Ink.label(self,"",Rect2(428,45,370,44),17,Ink.JADE)
	var back: Button = app._button(self,"返回",Rect2(971,34,138,51),app._close_map)
	back.name = "Back"
	Ink.unboxed(back,20,false,28)
	var tasks: Button = app._button(self,"任务",Rect2(795,34,148,51),app.pages._map_journal)
	tasks.name = "Tasks"
	Ink.unboxed(tasks,20,false,28)
	global_button = app._button(self,"世界路线",Rect2(168,36,114,51),_show_global)
	region_button = app._button(self,"区域地图",Rect2(292,36,119,51),_return_here)
	for b in [global_button,region_button]:
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size",19)


	global_canvas = preload("res://src/chapter1/chapter_overworld_canvas.gd").new()
	global_canvas.name = "GlobalMapCanvas"
	detail_canvas = preload("res://src/chapter1/chapter_map_canvas.gd").new()
	detail_canvas.name = "MapCanvas"
	for view in [global_canvas,detail_canvas]:
		view.position = Vector2(-24,111)
		view.size = Vector2(796,475)
		add_child(view)
	global_canvas.region_selected.connect(_select_place)
	global_canvas.region_opened.connect(_show_region)
	detail_canvas.exit_selected.connect(_show_region)
	side.position = Vector2(812,174)
	side.size = Vector2(294,418)
	add_child(side)
	area_picker.position=Vector2(800,110)
	area_picker.size=Vector2(303,48)
	Ink.button(area_picker,false,"line")
	area_picker.add_theme_font_size_override("font_size",16)
	global_canvas.show_world(app.content,app.map_journal)
	# Early in a journey there is space to see the terrain at each junction.
	# Bound the number of live off-screen maps irrespective of save size.
	if global_canvas.regions.size() <= 4:
		for key in global_canvas.regions:
			var view := _terrain_view(key)
			global_canvas.landmark(key,view.surface.get_texture(),view.mask)
	var known: Dictionary = app.map_journal.data.regions
	var ordered: Array = known.keys()
	ordered.sort_custom(func(a,b): return int(known[a].order)<int(known[b].order) if known[a].order!=known[b].order else str(a)<str(b))
	for key in ordered:
		area_picker.add_item(global_canvas.places.label(key,app.map_journal))
		area_picker.set_item_metadata(area_picker.item_count-1,key)
	area_picker.item_selected.connect(func(index:int):
		var key := str(area_picker.get_item_metadata(index))
		if canvas==global_canvas:
			_select_place(key)
			global_canvas.focus_route()
			global_canvas.grab_focus()
		else: _show_region(key))
	add_child(area_picker)
	footer = Ink.label(self,"",Rect2(0,596,744,43),16,Ink.JADE)
	app._button(self,"−",Rect2(5,646,56,50),func(): canvas.zoom_by(1.0/1.2)).name = "ZoomOut"
	app._button(self,"＋",Rect2(79,646,56,50),func(): canvas.zoom_by(1.2)).name = "ZoomIn"
	app._button(self,"适应全图",Rect2(175,646,147,50),func(): canvas.fit_map()).name = "Fit"
	app._button(self,"我的位置",Rect2(333,646,152,50),_return_here).name = "Here"
	Ink.label(self,"只显示到访地点",Rect2(817,604,268,43),16,Ink.JADE)
	app._hint(self,Rect2(526,650,585,45),"Q / R 切地点   方向键平移   滚轮缩放   J 任务   M 返回","肩键切地点   方向键平移    A 切图    B 返回","拖动浏览    轻触地点打开区域")
	_show_global()


func _return_here() -> void:
	_show_region(app.map_journal.current_key)
	# Fit the whole connected room. A door on the southern edge should not
	# push the northern half of a small room above the viewing area.
	detail_canvas.fit_map()

func _select_place(key: String) -> void:
	selected_key = key
	global_canvas.select_region(key)
	_update_side(key)

func _set_tabs(global_view: bool) -> void:
	global_button.set_pressed_no_signal(global_view)
	region_button.set_pressed_no_signal(not global_view)


func _show_global() -> void:
	canvas = global_canvas
	global_canvas.show()
	detail_canvas.hide()
	subtitle.text = "%d 个地点 · %d 间室内" % [global_canvas.regions.size(),global_canvas.places.parent.size()]
	footer.text = "箭头表示通行方向    橙线为到达路线    圆点为当前位置"
	_set_tabs(true)
	if selected_key.is_empty(): selected_key=global_canvas.current_key
	_select_place(selected_key)
	global_canvas.grab_focus()
	render_ready = true

func _show_region(key: String) -> void:
	if not app.map_journal.data.regions.has(key): return
	selected_key = key
	canvas = detail_canvas
	global_canvas.hide()
	detail_canvas.show()
	subtitle.text = str(global_canvas.labels.get(key,app.map_journal.data.regions[key].title))
	footer.text = "箭头为你的位置    数字对应出口" if key==app.map_journal.current_key else "到访区域    暗处为区域外"
	_set_tabs(false)
	detail_canvas.grab_focus()
	_update_side(key)
	_build_map()

static func region_mask(map: Dictionary, at: Vector2i) -> Dictionary:
	return preload("res://src/chapter1/chapter_map_geometry.gd").region_mask(map,at)

func _side_label(list: VBoxContainer, text: String, font_size: int = 16, color := Ink.JADE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.custom_minimum_size = Vector2(216,0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(label)
	return label

func _side_button(list: VBoxContainer, text: String, action: Callable) -> Button:
	var button: Button = app._button(list,text,Rect2(0,0,216,42),action)
	button.custom_minimum_size = Vector2(236,46)
	Ink.button(button,false,"line")
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in Ink.STATES:
		button.get_theme_stylebox(state).content_margin_left = 10
	button.add_theme_font_size_override("font_size",17)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.tooltip_text = text
	return button

func _update_side(key:String) -> void:
	for index in area_picker.item_count:
		if str(area_picker.get_item_metadata(index))==key: area_picker.select(index); break
	for child in side.get_children(): child.queue_free(); side.remove_child(child)
	var scroll := ScrollContainer.new()
	scroll.name = "PlaceDetailsScroll"
	scroll.size = side.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "PlaceDetails"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",9)
	scroll.add_child(list)
	_side_label(list,app.map_journal.title_for(key),23,Ink.LIGHT)
	var places: RefCounted = global_canvas.places
	var here: String = app.map_journal.current_key
	var location := "当前位置" if key==here else "已探索区域"
	if key!=here and places.world_key(here)==key: location = "你在这里 · "+app.map_journal.title_for(here)
	_side_label(list,location,15)
	_side_button(list,"打开区域地图" if canvas==global_canvas else "返回世界路线",func():
		if canvas==global_canvas: _show_region(key)
		else: _show_global())
	if places.parent.has(key):
		var parent_key: String = places.parent[key]
		_side_button(list,"所属城镇 · "+app.map_journal.title_for(parent_key),func(): _show_region(parent_key))
	var rooms: Array = places.children.get(key,[])
	var exits: Array = app.map_journal.exits_from(key,true)
	var visible_exits: Array = exits
	_side_label(list,"已记录的出口",18,Ink.LIGHT)
	for edge_value in visible_exits:
		var edge: Dictionary = edge_value
		var direction: String = ["↑ 北口","→ 东口","↓ 南口","← 西口"][edge.direction] if edge.direction>=0 else "场景连接"
		if places.parent.get(key,"")==edge.to: direction = "出门"
		var number: int = exits.find(edge)+1
		var label: String = "%d  %s  %s" % [number,direction,app.map_journal.title_for(edge.to)]
		var button := _side_button(list,label,func(): _show_region(edge.to))
		button.disabled = not app.map_journal.data.regions.has(edge.to)
	if visible_exits.is_empty(): _side_label(list,"尚未记录出口。",15)
	var extra_rooms: Array = rooms.filter(func(room): return not exits.any(func(edge):return edge.to==room))
	if not extra_rooms.is_empty():
		_side_label(list,"已探索的房屋 · %d" % extra_rooms.size(),18,Ink.LIGHT)
		for room_value in extra_rooms:
			var room: String = room_value
			var room_title: String = places.title_for(room,app.map_journal)
			if room==here: room_title += " · 当前位置"
			var button := _side_button(list,room_title,func(): _show_region(room))
			button.set_meta("room_key",room)
	var route: Array = app.map_journal.route_to(key)
	if key==here or places.world_key(here)==key:
		_side_label(list,"选择已到访地点查看路线。",17,Ink.SPIRIT)
	elif route.is_empty():
		_side_label(list,"尚无可靠路线，请继续探索。",17,Ink.SPIRIT)
	else:
		_side_label(list,"从当前位置出发 · %d 次换区" % route.size(),18,Ink.LIGHT)
		_side_button(list,"在世界图上查看路线",func(): _show_global(); global_canvas.focus_route())
		for index in route.size():
			var step: Dictionary = route[index]
			var direction: String = ["北口","东口","南口","西口"][step.direction] if step.direction>=0 else "连接处"
			_side_label(list,"%d. %s → %s" % [index+1,direction,app.map_journal.title_for(step.to)],17)
		var has_unwalked := route.any(func(edge): return not bool(edge.get("observed",false)))
		if has_unwalked: _side_label(list,"包含尚未实际走过的地图连接。",16,Ink.JADE)

func _terrain_view(key: String) -> Dictionary:
	var record: Dictionary = app.map_journal.data.regions[key]
	var source: Dictionary = app.session.snapshot()
	source.world.map_id = record.map_id
	source.world.x = record.at[0]
	source.world.y = record.at[1]
	source.world.facing = record.facing
	source.source_runtime.script = record.script
	source.party = []
	var map: Dictionary = app.content.maps[source.world.map_id]
	var derived := ChapterSession.new(app.content)
	derived.state = source.duplicate(true)
	# Map artwork shows the terrain, never the locations of NPCs or rewards.
	derived.runtime().objects = {}
	derived.runtime().request = {}
	derived.runtime().combat = {}
	var at := Vector2i(int(source.world.x),int(source.world.y))
	var area := region_mask(map,at)
	var cells: PackedByteArray = area.cells

	var surface := SubViewport.new()
	surface.name = "TravelTerrain"
	surface.size = Vector2i(int(map.width)*32,int(map.height)*32)
	surface.disable_3d = true
	surface.gui_disable_input = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface)
	var world := ChapterWorld.new()
	world.pixel_scale = 1
	world.session = derived
	surface.add_child(world)
	world.set_process(false)
	world._process(0.0)
	var mask_image := Image.create(int(map.width),int(map.height),false,Image.FORMAT_R8)
	for index in cells.size():
		var entry: Dictionary = world._entry(map,map.cells[index])
		# The source sometimes marks roof or water artwork as walkable even
		# though its surrounding structure prevents access. Do not punch holes
		# in these exterior landmarks when filtering disconnected floor cells.
		if str(entry.get("asset","")) in ["temple_facade","water"]: cells[index] = 1
		mask_image.set_pixel(index % int(map.width),index / int(map.width),Color.WHITE if cells[index] != 0 else Color.BLACK)
	return {"surface":surface,"world":world,"cells":cells,"bounds":area.bounds,"at":at,"facing":int(source.world.facing),"mask":ImageTexture.create_from_image(mask_image)}


func _build_map() -> void:
	render_ready = false
	if is_instance_valid(capture):
		remove_child(capture)
		capture.queue_free()
	var view := _terrain_view(selected_key)
	capture = view.surface
	capture.name = "MapRender"
	map_world = view.world
	mask_cells = view.cells
	visible_bounds = view.bounds
	var exits:Array=[]
	for edge in app.map_journal.exits_from(selected_key,true):
		exits.append({"number":exits.size()+1,"target_key":str(edge.to) if app.map_journal.data.regions.has(edge.to) else "","at":Vector2(edge.trigger[0],edge.trigger[1])*32.0+Vector2(16,16),"direction":edge.direction,"title":app.map_journal.title_for(edge.to),"special":bool(edge.get("special",false))})
	canvas.exit_markers=exits
	canvas.show_map(capture.get_texture(),view.mask,visible_bounds,Vector2(view.at)*32.0+Vector2(16,16),view.facing,selected_key==app.map_journal.current_key)
	render_ready = true


func navigate(key: Key) -> bool:
	if area_picker.get_popup().visible:
		return false
	match key:
		KEY_M,KEY_ESCAPE: app._close_map()
		KEY_J: app.pages._map_journal()
		KEY_ENTER:
			if canvas == global_canvas:
				_show_region(selected_key)
			else:
				_show_global()
		KEY_Q,KEY_R,KEY_TAB:
			if not area_picker.item_count:
				return true
			var index := posmod(area_picker.selected+(-1 if key == KEY_Q else 1),area_picker.item_count)
			area_picker.select(index)
			area_picker.item_selected.emit(index)
		KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT:
			canvas.offset += {KEY_UP:Vector2.DOWN,KEY_DOWN:Vector2.UP,KEY_LEFT:Vector2.RIGHT,KEY_RIGHT:Vector2.LEFT}[key]*36.
			canvas._place()
		KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: canvas.zoom_by(1.2)
		KEY_MINUS,KEY_KP_SUBTRACT: canvas.zoom_by(1./1.2)
		KEY_HOME,KEY_0: canvas.fit_map()
		KEY_PAGEUP,KEY_PAGEDOWN:
			var scroll := side.get_child(0) as ScrollContainer
			scroll.scroll_vertical += 286 if key == KEY_PAGEDOWN else -286
		_: return false
	return true
