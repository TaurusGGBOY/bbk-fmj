extends RefCounted
## Typography, paper, cloth, focus and measurements shared by the live UI.
const SERIF = preload("res://assets/fonts/NotoSerifCJKsc-Regular.otf")
const BRUSH = preload("res://fonts/WenKai.ttf")
const BODY = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
const SHADER = preload("res://view/fmj_ui_panel.gdshader")
const INK := Color("232539")
const INDIGO := Color("293450")
const PLUM := Color("302837")
const FAINT := Color("66615e")
const PAPER := Color("f5efdf")
const LIGHT := Color("fff9ec")
const BLUE := Color("205677")
const MOSS := Color("176057")
const RUST := Color("a03524")
const PERSIMMON := Color("ed734b")
const GOLD := Color("ffcf9f")
const JADE := Color("c2cfdb")
const VITAL := Color("ea7658")
const SPIRIT := Color("7fcbd5")
const STATES := ["normal","hover","pressed","focus","disabled","hover_pressed"]
const FULL := Rect2(-960,-640,3040,2000)
const PAGE := Rect2(0,0,1120,720)


static func box(bg: Color, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if edge.a > 0:
		style.set_border_width_all(1)
		style.border_color = edge
	style.set_content_margin_all(2)
	return style


static func button_style(state: String, light := false, role := "") -> StyleBoxFlat:
	var selected := state in ["pressed","hover_pressed"]
	var focused := state == "focus"
	var edition := role == "primary"
	var danger := role == "danger"
	var base := Color.TRANSPARENT
	var mark := RUST if light else GOLD
	if selected:
		base = Color("235272") if light else Color("344463")
	elif edition:
		base = BLUE if light else Color("234767")
	elif danger:
		base = Color("a4392518") if light else Color("af413a38")
	if state == "hover":
		base = (Color("14506a20") if light else Color("e5eff32a")) if not edition else Color("316981")
	if state == "disabled":
		base = Color("7d747516")
	if focused:
		base = Color("1640661c") if light else Color("edebff22")
		if danger:
			base = RUST
		mark = PERSIMMON if light else Color("ee744a")
	var style := box(base)
	style.set_content_margin_all(1)
	if focused:
		style.border_color = mark
		style.border_width_left = 3
		style.skew = Vector2(-.055,0.) if role == "line" else Vector2.ZERO
	elif selected:
		style.border_color = PERSIMMON
		style.border_width_bottom = 3
	elif role == "line":
		style.border_width_bottom = 1
		style.border_color = Color("17274020") if light else Color("fef7e328")
	return style


static func button(b: Button, light := false, role := "") -> Button:
	var normal := INK if light else LIGHT
	if role == "primary":
		normal = LIGHT
	if role == "danger":
		normal = RUST if light else Color("ffb495")
	for state in STATES:
		b.add_theme_stylebox_override(state, button_style(state,light,role))
	b.add_theme_font_override("font", BODY if b.size.y < 45 else SERIF)
	b.add_theme_font_size_override("font_size", 17 if b.size.y < 45 else 20)
	b.add_theme_color_override("font_color",normal)
	b.add_theme_color_override("font_focus_color",LIGHT if role in ["danger","primary"] or not light else BLUE)
	b.add_theme_color_override("font_hover_color",normal)
	b.add_theme_color_override("font_pressed_color",LIGHT)
	b.add_theme_color_override("font_hover_pressed_color",LIGHT)
	b.add_theme_color_override("font_disabled_color",FAINT if light else Color("aeb2c0"))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func danger(b: Button, light := false) -> void:
	button(b, light, "danger")


static func styles(theme: Theme) -> void:
	for kind in ["Button", "OptionButton","CheckButton","CheckBox"]:
		for state in STATES:
			theme.set_stylebox(state,kind,button_style(state))
		theme.set_color("font_color",kind,LIGHT)
		theme.set_color("font_focus_color",kind,LIGHT)
		theme.set_color("font_pressed_color",kind,LIGHT)
		theme.set_color("font_disabled_color",kind,JADE)
	theme.set_stylebox("panel","PopupMenu",box(INDIGO))
	theme.set_stylebox("hover","PopupMenu",button_style("pressed"))
	theme.set_color("font_color","PopupMenu",LIGHT)
	theme.set_constant("v_separation","PopupMenu",11)
	theme.set_font("font","PopupMenu",BODY)
	theme.set_font_size("font_size","PopupMenu",18)
	theme.set_stylebox("panel","TooltipPanel",box(INK))
	theme.set_color("font_color","TooltipLabel",LIGHT)
	theme.set_font_size("font_size","TooltipLabel",16)
	for kind in ["VScrollBar","HScrollBar"]:
		theme.set_stylebox("scroll",kind,box(Color("75768926")))
		for key in ["grabber","grabber_highlight","grabber_pressed"]:
			var style := box(Color("9d8b77") if key == "grabber" else PERSIMMON)
			style.set_content_margin_all(5)
			theme.set_stylebox(key,kind,style)
	var track := box(Color("928b8170"))
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	theme.set_stylebox("slider","HSlider",track)
	for key in ["grabber_area","grabber_area_highlight"]:
		theme.set_stylebox(key,"HSlider",box(BLUE))
	var slider_focus := box(Color("1c445815"))
	slider_focus.border_width_bottom = 2
	slider_focus.border_color = RUST
	theme.set_stylebox("focus","HSlider",slider_focus)


static func frame(panel: Panel) -> void:
	# Small transient windows. Full pages supply their own silhouette.
	panel.add_theme_stylebox_override("panel",box(INDIGO))


static func clear(panel: Panel) -> void:
	panel.add_theme_stylebox_override("panel",box(Color.TRANSPARENT))


static func rect(parent: Control, area: Rect2, color: Color) -> ColorRect:
	var layer := ColorRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.position = area.position
	layer.size = area.size
	layer.color = color
	parent.add_child(layer, false, Node.INTERNAL_MODE_FRONT)
	return layer


static func sheet(parent: Control, bright := PAPER, shade := Color("e7d7bd"), edge := 0., tilt := -.078, right := false, area := FULL, horizontal := false) -> ColorRect:
	var paper := rect(parent,area,Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("pigment",bright)
	mat.set_shader_parameter("shadow_tone",shade)
	mat.set_shader_parameter("origin",area.position)
	mat.set_shader_parameter("extent",area.size)
	mat.set_shader_parameter("edge",edge)
	mat.set_shader_parameter("tilt",tilt)
	mat.set_shader_parameter("cut",0 if is_zero_approx(edge) else 2 if horizontal else 1)
	mat.set_shader_parameter("reverse",right)
	mat.set_shader_parameter("layer",int(bright.v < .6))
	paper.material = mat
	return paper


static func spread(p: Panel, split: float, reverse := false, tilt := -.075) -> void:
	clear(p)
	sheet(p, Color("394763"),Color("1b1e33"))
	sheet(p, Color("1a1c33a1"), Color("101427d0"),split + (-8. if reverse else 8.), tilt, reverse)
	sheet(p,Color("fff9e9"),Color("e9d8bb"),split,tilt,reverse)


static func label(p: Control, value: String, area: Rect2, px := 18, color := INK, face: Font = BODY,
		align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var line := Label.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.horizontal_alignment = align
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_override("font",face)
	line.add_theme_font_size_override("font_size",px)
	line.add_theme_color_override("font_color",color)
	if wrap:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.language = "zh"
		line.add_theme_constant_override("line_spacing",3)
	line.position = area.position
	line.size = area.size
	line.text = value
	p.add_child(line)
	return line


static func number(p: Control, value: String, area: Rect2, px := 20, color := INK) -> Label:
	var line := label(p,value,area,px,color,BODY,HORIZONTAL_ALIGNMENT_RIGHT)
	var face := FontVariation.new()
	face.base_font = BODY
	face.opentype_features = {"tnum":1}
	line.add_theme_font_override("font",face)
	return line


static func picture(parent: Control, image: Texture2D, area: Rect2, bg := false) -> TextureRect:
	var art := TextureRect.new()
	art.texture = image
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = area.position
	art.size = area.size
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art,false,Node.INTERNAL_MODE_FRONT if bg else Node.INTERNAL_MODE_DISABLED)
	return art


static func fitted(line: Label, width: float, floor_size := 14) -> void:
	var px := line.get_theme_font_size("font_size")
	var face := line.get_theme_font("font")
	while px > floor_size and face.get_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > width:
		px -= 1
	line.add_theme_font_size_override("font_size",px)


static func note(p: Control, at: Vector2, width: float, caption: String, light := false) -> Label:
	rect(p,Rect2(at.x,at.y+5,3,17),RUST if light else GOLD)
	return label(p,caption,Rect2(at.x+14,at.y,width-14,26),16,FAINT if light else JADE)


static func reveal(p: Control, delay := 0.) -> void:
	# Reserved for results and growth totals, never move a live button.
	p.modulate.a = .32
	p.create_tween().tween_property(p,"modulate:a",1.,.13).set_delay(delay)


class Motif:
	extends Control
	var pigment: Color
	var subject: String

	func poly(points: Array, c: Color) -> void:
		draw_colored_polygon(PackedVector2Array(points),c)

	func roof(y: float, span: float) -> void:
		# Double-eaved gate. The return at the tips is also the focus mark.
		for side in [-1.,1.]:
			var ridge := Vector2(0,y)
			var brim := Vector2(span*side,y+38)
			poly([ridge,ridge+Vector2(side*span*.61,-3),ridge+Vector2(side*span*.66,-8),
				ridge+Vector2(side*span*.67,2),brim+Vector2(-side*9,-2),brim+Vector2(4*side,-10),
				brim+Vector2(1,3),brim+Vector2(-14*side,11),ridge+Vector2(0,15+38)],pigment)
			for i in 9:
				var u := (i + 1.) / 10.
				draw_line(ridge+Vector2(side*span*.62*u,1),ridge+Vector2(side*span*.96*u,39),Color(1.,1.,1.,pigment.a*.23),1.,true)
			draw_line(ridge+Vector2(0,43),brim+Vector2(0,2),Color(1.,1.,1.,pigment.a*.4),1.,true)

	func _draw() -> void:
		match subject:
			"gate":
				draw_set_transform(size * Vector2(.5,.04),0.,size / Vector2(320,211))
				roof(10,110)
				draw_rect(Rect2(-80,62,160,22),pigment)
				roof(86,149)
				for i in [-107,-68,64,103]:
					draw_rect(Rect2(i,134,8,63),pigment)
					draw_rect(Rect2(i-4,192,16,7),pigment)
				for i in 3:
					draw_line(Vector2(-126-i*8,198+i*5),Vector2(126+i*8,198+i*5),pigment,2.)
			"sword":
				draw_set_transform(size * Vector2(.5,.5),.59,Vector2.ONE * size.y / 440.)
				draw_rect(Rect2(-5,-197,10,82),pigment)
				draw_rect(Rect2(-9,-204,18,10),pigment)
				poly([Vector2(-37,-106),Vector2(-14,-118),Vector2(0,-115),Vector2(14,-118),Vector2(37,-106),Vector2(34,-101),Vector2(0,-106),Vector2(-34,-101)],pigment)
				poly([Vector2(-9,-103),Vector2(-1,-103),Vector2(-1,220),Vector2(-8,183)],pigment)
				poly([Vector2(1,-103),Vector2(9,-103),Vector2(8,183),Vector2(1,220)],Color(pigment,pigment.a*.57))
				draw_polyline(PackedVector2Array([Vector2(-5,-200),Vector2(-18,-173),Vector2(-12,-154),Vector2(-25,-139),Vector2(-60,-153),Vector2(-98,-143)]),pigment,3.,true)
			"crest":
				var a := size.x
				var b := size.y
				poly([Vector2(0,b*.12),Vector2(a,b*.5),Vector2(0,b*.9),Vector2(a*.29,b*.5)],pigment)
			"trail":
				for point in [Vector2(.18,.72),Vector2(.48,.38),Vector2(.82,.55)]:
					draw_circle(size*point,5,pigment,true,-1,true)
				draw_polyline(PackedVector2Array([size*Vector2(.18,.72),size*Vector2(.29,.57),size*Vector2(.4,.59),size*Vector2(.48,.38),size*Vector2(.77,.36),size*Vector2(.82,.55)]),pigment,2.,true)


static func motif(p: Control, subject: String, area: Rect2, color: Color) -> Control:
	var mark := Motif.new()
	mark.subject = subject
	mark.pigment = color
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = area.position
	mark.size = area.size
	p.add_child(mark,false,Node.INTERNAL_MODE_FRONT)
	return mark


static func crest(parent: Control, area: Rect2) -> void:
	motif(parent,"crest",area,PERSIMMON)


static func halo(parent: Control, area: Rect2) -> void:
	var sun := rect(parent,area,Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("layer",2)
	mat.set_shader_parameter("pigment",Color("f7d6a037"))
	mat.set_shader_parameter("shadow_tone",Color("f7d6a000"))
	sun.material = mat


static func landscape(parent: Control, _opacity := 1.) -> void:
	sheet(parent,INDIGO,PLUM)


static func feather(parent: Control, at: Vector2) -> Control:
	return motif(parent,"crest",Rect2(at-Vector2(6,7),Vector2(14,16)),PERSIMMON)


class Drain:
	var tracks := {}

	func sample(key: String, ratio: float) -> void:
		if not tracks.has(key) or ratio > tracks[key].target:
			tracks[key] = {"target": ratio, "rim": ratio, "hold": 0.}
		elif ratio < tracks[key].target:
			tracks[key].target = ratio
			tracks[key].hold = .16

	func advance(delta: float) -> bool:
		var changed := false
		for t in tracks.values():
			if t.rim > t.target:
				if t.hold > 0.:
					t.hold -= delta
				else:
					t.rim = move_toward(t.rim, t.target, delta * (.4 + 3.3 * (t.rim - t.target)))
					changed = true
		return changed

	func bar(canvas: CanvasItem, box: Rect2, key: String, ratio: float, tint: Color) -> void:
		canvas.draw_rect(box, Color("06141b"))
		var width := box.size.x
		box.size.x = width * clampf(tracks.get(key, {}).get("rim", ratio), 0., 1.)
		canvas.draw_rect(box, Color("ffe8b6"))
		box.size.x = width * clampf(ratio, 0., 1.)
		canvas.draw_rect(box, tint)
		box.size.y = 1.
		canvas.draw_rect(box, tint.lightened(.43))


static func shade(p: Control, colors: Array, vertical := false, region := Rect2(-80,0,1280,720)) -> TextureRect:
	# Match the full viewport even when a window is taller or wider than 16:9.
	var full := FULL
	if p.is_inside_tree():
		var inv := p.get_global_transform_with_canvas().affine_inverse()
		full = (inv * p.get_viewport_rect()).grow(2)
	var area := Rect2(Vector2(full.position.x,region.position.y),Vector2(full.size.x,region.size.y)) if vertical else Rect2(Vector2(region.position.x,full.position.y),Vector2(region.size.x,full.size.y))
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray(colors)
	var stops := PackedFloat32Array()
	for i in colors.size():
		stops.append(float(i) / (colors.size()-1))
	ramp.gradient.offsets = stops
	ramp.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	ramp.width = 2 if vertical else 512
	ramp.height = 512 if vertical else 2
	var art := picture(p,ramp,area,true)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.stretch_mode = TextureRect.STRETCH_SCALE
	var begin := area.position.y if vertical else area.position.x
	var finish := area.end.y if vertical else area.end.x
	if vertical:
		if full.position.y < begin:
			rect(p,Rect2(full.position.x,full.position.y,full.size.x,begin-full.position.y),colors[0])
		if full.end.y > finish:
			rect(p,Rect2(full.position.x,finish,full.size.x,full.end.y-finish),colors.back())
	else:
		if full.position.x < begin:
			rect(p,Rect2(full.position.x,full.position.y,begin-full.position.x,full.size.y),colors[0])
		if full.end.x > finish:
			rect(p,Rect2(finish,full.position.y,full.end.x-finish,full.size.y),colors.back())
	return art


class Needle:
	extends Control
	var tint: Color

	func _draw() -> void:
		var y := size.y * .5
		draw_colored_polygon(PackedVector2Array([Vector2(2,y-2),Vector2(size.x*.65,y-2.5),
			Vector2(size.x,y),Vector2(size.x*.65,y+2.5),Vector2(2,y+2)]),tint)
		draw_line(Vector2(9,y-5),Vector2(9,y+5),tint,1.7,true)
		draw_line(Vector2(11,y),Vector2(size.x-4,y),Color("5a5666"),.8,true)


static func unboxed(b: Button, px := 24, light := false, inset := 38, danger_action := false) -> Button:
	var tint := RUST if light else Color("ffb197")
	var focus := (BLUE if light else LIGHT) if not danger_action else tint
	var normal := FAINT if light else Color("d6dbe2")
	if danger_action:
		normal = tint
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font",SERIF)
	b.add_theme_font_size_override("font_size",px)
	b.add_theme_color_override("font_color",normal)
	b.add_theme_color_override("font_focus_color",focus)
	b.add_theme_color_override("font_hover_color",focus)
	for key in STATES:
		var style := StyleBoxEmpty.new()
		style.content_margin_left = inset
		b.add_theme_stylebox_override(key,style)
	var tip := Needle.new()
	tip.tint = tint if danger_action else RUST if light else GOLD
	tip.size = Vector2(inset-11,b.size.y)
	tip.position.x = 0
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.visible = b.has_focus()
	b.add_child(tip,false,Node.INTERNAL_MODE_FRONT)
	b.focus_entered.connect(func():
		tip.show()
		tip.position.x = -6
		tip.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(tip,"position:x",0.,.1)
		b.add_theme_font_size_override("font_size",px+2)
	)
	b.focus_exited.connect(func():
		tip.hide()
		b.add_theme_font_size_override("font_size",px)
	)
	return b


static func row(p: Control, value: String, area: Rect2, px := 18, color := LIGHT) -> Label:
	var line := label(p,value,area,px,color,SERIF)
	line.add_theme_color_override("font_shadow_color",Color("080d1899"))
	line.add_theme_constant_override("shadow_offset_y",1)
	return line
