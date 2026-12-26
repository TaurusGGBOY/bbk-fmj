extends MeshInstance3D
## Effects follow the presentation clock and never sample combat RNG.
const Timing = preload("res://view/fmj_battle_timing.gd")
const Tracks = preload("res://view/fmj_battle_tracks.gd")
const GOLD := Color(1., .61, .16)
const TONES := {
	"blade": Color(.45, .92, 1.),
	"seal": GOLD,
	"fire": Color(1., .117, .012),
	"thunder": Color(.39, .55, 1.),
	"ice": Color(.15, .82, 1.),
	"wind": Color(.17, 1., .75),
	"water": Color(.08, .58, 1.),
	"stone": Color(.93, .42, .14),
	"heal": Color(.18, 1., .39),
	"poison": Color(.79, .13, .99),
	"dream": Color(.84, .45, 1.),
	"ward": Color(1., .75, .25),
	"spirit": Color(1., .19, .41),
	"dart": Color(1., .79, .42)
}
const STATUS := {"poison": "毒", "confusion": "乱", "seal": "封", "sleep": "眠"}
const AURA := {"poison": "poison", "confusion": "spirit", "seal": "seal", "sleep": "dream"}


# The source contains class, animation, target and effect masks but no formal
# element field. Keep the original attack spell indices explicit.
static func school(spell: Dictionary) -> String:
	var index := int(spell.index)
	match int(spell.type):
		2:
			return "wind" if index in [4, 5] else "ward"
		3:
			return "water" if index in [8, 10, 11, 12, 13, 14] else "heal"
		4:
			return "heal"
		5:
			return "dart"
		1:
			match index:
				1, 2, 3, 4, 5, 6, 7, 12, 13, 14, 16, 17, 18, 34, 35, 49, 50, 68, 81:
					return "blade"
				8, 9, 10, 43, 48, 57, 65, 69, 73, 74, 77, 78, 79:
					return "seal"
				11, 37, 38, 39, 44, 45, 47, 63, 64:
					return "poison"
				15, 19, 20, 21, 22, 23, 25, 41, 42, 52:
					return "fire"
				24, 26, 27, 28:
					return "thunder"
				29, 30, 33, 46, 54, 56, 80:
					return "stone"
				31, 32, 40, 60:
					return "wind"
				36, 55, 58, 59, 61, 62, 66, 67, 75, 76:
					return "spirit"
				51:
					return "ice"
				53:
					return "dart"
				70, 71, 72:
					return "dream"
	return ""


static func sound_style(action: Dictionary, data: ChapterContent) -> String:
	match action.command:
		"attack": return "slash"
		"defend": return "guard"
		"item": return "remedy"
		"flee": return "escape"
	return style(action,data)


static func style(action: Dictionary, data: ChapterContent) -> String:
	match action.get("command", ""):
		"coop":
			if not str(action.magic_id).is_empty():
				return school(data.magics[action.magic_id])
			return "thunder" if Timing.index(action,data) in [242,243] else "blade"
		"attack":
			return "blade"
		"magic":
			return school(data.magics[action.resource_id])
		"throw":
			return (
				{
					"6:8:8": "wind",
					"6:8:9": "thunder",
					"6:8:10": "ice",
					"6:8:11": "stone",
					"6:8:12": "fire"
				}
				. get(action.resource_id, "dart")
			)
		"item":
			return "heal"
		"defend":
			return "ward"
	return ""


var strokes := ImmediateMesh.new()
var glow := ShaderMaterial.new()
var steel := StandardMaterial3D.new()
var light := OmniLight3D.new()
var _eye := Basis.IDENTITY
var action_layers := 0
var _open := false
var flips := FMJFlipbookFx.new()


func _init() -> void:
	mesh = strokes
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.shader = preload("res://view/fmj_radiance.gdshader")
	glow.render_priority = 4
	steel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	steel.vertex_color_use_as_albedo = true
	steel.vertex_color_is_srgb = true
	steel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steel.render_priority = 5
	steel.no_depth_test = true
	light.omni_range = 3.6
	add_child(light)
	add_child(flips)


func begin(eye: Basis) -> void:
	_eye = eye
	action_layers = 0
	flips.begin()
	strokes.clear_surfaces()
	light.light_energy = 0.


func finish() -> void:
	if _open:
		strokes.surface_end()
	_open = false


func _vertex(p: Vector3, c: Color) -> void:
	if not _open:
		strokes.surface_begin(Mesh.PRIMITIVE_TRIANGLES,glow)
		_open = true
	strokes.surface_set_color(c)
	strokes.surface_add_vertex(p)


func _strip(a: Vector3, b: Vector3, w: Vector3, c: Color, outer: Color) -> void:
	_vertex(a, c)
	_vertex(b, c)
	_vertex(b + w, outer)
	_vertex(a, c)
	_vertex(b + w, outer)
	_vertex(a + w, outer)


func _ray(a: Vector3, b: Vector3, width: float, c: Color) -> void:
	var w := (b - a).cross(_eye.z).normalized() * width
	for side in [w, -w]:
		_strip(a, b, side, c, Color(c, 0.))
		_strip(a, b, side * .18, Color(1., .97, .83, c.a), Color(c, 0.))


func _loop(
	center: Vector3,
	x: Vector3,
	y: Vector3,
	r: float,
	c: Color,
	thickness: float,
	start := 0.,
	span := TAU,
	count := 44
) -> void:
	var prev := center + (x * cos(start) + y * sin(start)) * r
	for i in range(1, count + 1):
		var phi := start + span * i / count
		var normal := x * cos(phi) + y * sin(phi)
		var end := center + normal * r
		var w := normal * thickness * (1. if span >= TAU else sin(PI * (i - .5) / count))
		_strip(prev, end, w, c, Color(c, 0.))
		_strip(prev, end, -w * .31, Color(1., .97, .82, c.a), Color(c, 0.))
		prev = end


func select(p: Vector3, t: float) -> void:
	p.y = .038
	_loop(p, Vector3.RIGHT, Vector3.BACK, .72, GOLD, .08)
	_loop(p, Vector3.RIGHT, Vector3.BACK, .61, Color(GOLD, .74), .028)
	for i in 4:
		var a := t * .79 + i * PI * .5
		_loop(p, Vector3.RIGHT, Vector3.BACK, .8, GOLD, .06, a, .86, 12)
		var at := p + Vector3(cos(a), 0, sin(a)) * .75
		_ray(at, at + Vector3.UP * .13, .05, GOLD)


func aura(p: Vector3, kind: String, t: float, height: float) -> void:
	var top := p + _eye.y * (height + .09)
	match kind:
		"poison":
			for i in 9:
				var h := fposmod(i * .35 + t * .69, 1.)
				var at := p + Vector3(cos(i * 4. + t) * .45, .1 + h, .36)
				var c := Color(TONES.poison if i % 2 else TONES.heal, sin(h * PI) * .81)
				_loop(at, _eye.x, _eye.y, .023 + h * .038, c, .034, 0., TAU, 9)
		"confusion":
			for i in 3:
				var a := t * 3.4 + TAU * i / 3.
				var at := top + Vector3(.42 * cos(a), .05 * sin(a * 2.), .2 * sin(a))
				_ray(at - _eye.x * .089, at + _eye.x * .089, .047, GOLD)
				_ray(at - _eye.y * .11, at + _eye.y * .11, .048, GOLD)
		"sleep":
			for i in 3:
				var h := fposmod(i * .333 + t * .43, 1.)
				var at := top + _eye.x * (.25 + .12 * sin(4. * h)) + _eye.y * (h * .57 - .1)
				var c := Color(.56, .88, 1., sin(PI * h))
				var x := _eye.x * (.042 + h * .039)
				var y := _eye.y * (.045 + h * .039)
				_ray(at - x + y, at + x + y, .026, c)
				_ray(at + x + y, at - x - y, .026, c)
				_ray(at - x - y, at + x - y, .026, c)
		"seal":
			for i in 6:
				var a := t * 1.7 + i * PI / 3.
				var at := p + Vector3.UP * (.48 + sin(a * 2.) * .17)
				var r := Vector3(cos(a), 0., sin(a))
				_loop(at, Vector3.RIGHT, Vector3.BACK, .59, TONES.dream, .062, a, .83, 10)
				_loop(at + r * .59, r.cross(Vector3.UP), Vector3.UP, .108, GOLD, .046, 0., TAU, 4)


func boss(p: Vector3, t: float) -> void:
	for i in 3:
		_loop(
			p + Vector3.UP * .04,
			Vector3.RIGHT,
			Vector3.BACK,
			.86,
			Color(1., .28, .08, .45),
			.12,
			t * .6 + TAU * i / 3.,
			1.91,
			20
		)


func _facet(a: Vector3, b: Vector3, tip: Vector3, tint: Color) -> void:
	_vertex(a, tint)
	_vertex(b, Color(tint, tint.a * .35))
	_vertex(tip, tint)


func _sword(p: Vector3, angle: float, length: float, c: Color, facing: float) -> void:
	var d := (_eye.x * (facing * cos(angle)) + _eye.y * sin(angle)) * length
	var w := d.cross(_eye.z) * facing
	var h := p - d * .24
	var tip := p + d * .58
	var gold := Color(GOLD, c.a)
	for side in [-1., 1.]:
		var edge: Vector3 = h + w * (.062 * side)
		_facet(h, edge, tip, c)
		_ray(edge, tip, .023 * length, c)
		var guard: Vector3 = h + w * (.14 * side) + d * .045
		_ray(h, guard, .047 * length, gold)
	_ray(h, tip, .073 * length, Color(c,c.a*.6))
	_ray(h, h - d * .2, .034 * length, gold)
	_ray(h - d * .2, h - d * .3 + w * .06, .028 * length, Color(1.,.09,.02,c.a))


# The original turns through nine records, then keeps one raised sword
# while successive volleys fly. Use the actual half-pixel displacements,
# in camera space. The entire stage is flipped once, independent of caster.
static func flying_swords(t: float) -> Array[Vector3]:
	var frame := Timing.display(Timing.FLYING_SWORD,t)
	var swords: Array[Vector3] = []
	for j in range(frame.size()-1,0,-1):
		var i: int = frame[j]
		var p := Vector3(-.73,.73,-PI*.5)
		if i < 9:
			p.z += i * PI*.25
		else:
			var d: Array = Timing.SWORD_TRAVEL[i-9]
			p += Vector3(d[0]*.031,d[1]*.031,PI*.25)
		swords.append(p)
	return swords


func sword_hit(foot: Vector3, facing: float, age: float) -> void:
	# A brief local cut on damage only. Misses and spell preparation stay clean.
	if age < 0. or age >= .12:
		return
	var p := foot + _eye.y*.88 + _eye.z*.77
	var cut := (_eye.x*facing-_eye.y).normalized()
	var crosscut := (_eye.x*facing+_eye.y).normalized()
	var fade := 1.-age/.12
	_ray(p-cut*.69,p+cut*(1.28-.54*fade),.155*fade,Color(TONES.blade,fade))
	_ray(p-crosscut*.34,p+crosscut*.34,.085*fade,Color(GOLD,fade))
	light.position = p
	light.light_color = TONES.blade
	light.light_energy = 1.35*fade*fade


## Top-to-bottom melee crescent chop arc (sweeps from +82° overhead clockwise to -58° ground-right).
func melee_chop(foot: Vector3, u: float) -> void:
	if u < 0.0 or u > 1.0:
		return
	var fade := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.68, 1.0, u))
	if fade <= 0.01:
		return
	var center := foot - _eye.x * 0.25 + _eye.y * 0.92 + _eye.z * 0.78
	var top_ang := deg_to_rad(82.0)
	var bot_ang := deg_to_rad(-58.0)
	var head_ang := lerpf(top_ang, bot_ang, smoothstep(0.0, 0.85, u))
	var tail_ang := lerpf(top_ang, head_ang, smoothstep(0.35, 1.0, u))
	var span := head_ang - tail_ang
	if absf(span) < 0.04:
		return
	var outer_c := Color(0.70, 0.94, 1.0, 0.88 * fade)
	var core_c := Color(1.0, 0.98, 0.90, 0.96 * fade)
	_loop(center, _eye.x, _eye.y, 1.12, outer_c, 0.17 * fade, tail_ang, span, 14)
	_loop(center, _eye.x, _eye.y, 1.14, core_c, 0.06 * fade, tail_ang, span, 14)


# Solid steel and a brass guard keep adjacent blades distinct, even against
# light terrain. The additive shader for other effects would erase the edges.
func _blade_triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_vertex(a,color)
	_vertex(b,color)
	_vertex(c,color)


func _blade_bar(a: Vector3, b: Vector3, w: Vector3, c: Color) -> void:
	_blade_triangle(a-w,b-w,b+w,c)
	_blade_triangle(a-w,a+w,b+w,c)


func _flying_sword(foot: Vector3, t: float) -> void:
	finish()
	_open = true
	strokes.surface_begin(Mesh.PRIMITIVE_TRIANGLES,steel)
	var center := foot + _eye.y*.91 + _eye.z*.72
	var blades := flying_swords(t)
	action_layers = blades.size()
	for k in range(blades.size()-1,-1,-1):
		var pose := blades[k]
		var p := center + _eye.x*pose.x + _eye.y*pose.y
		var d := _eye.x*cos(pose.z) + _eye.y*sin(pose.z)
		var w := d.cross(_eye.z)
		var h := p-d*.30
		var tip := p+d*.67
		if pose.x > -.72 or pose.y < .72:
			# A tapered trail on the moving blade, behind the solid steel.
			_blade_triangle(h+w*.052,h-w*.052,h-d*.92,Color(.44,.86,1.,.38))
		var edge := Color("17273b")
		_blade_bar(h,tip-d*.13,w*.068,edge)
		_blade_triangle(tip-d*.14+w*.068,tip-d*.14-w*.068,tip,edge)
		for side in [-1.,1.]:
			var n: Vector3 = w*side
			var facet := Color("fffbea") if side>0. else Color("89bad2")
			var end := tip-d*.16
			_blade_triangle(h,h+n*.050,end+n*.042,facet)
			_blade_triangle(h,end+n*.042,tip-d*.045,facet)
			_blade_bar(h,h+n*.155+d*.052,d*.041,edge)
			_blade_bar(h,h+n*.14+d*.049,d*.025,Color("e5b054"))
			_blade_triangle(h,h+n*.135+d*.071,h+n*.08+d*.047,Color("fff2bc"))
		_blade_bar(h-d*.055,h-d*.282,w*.038,edge)
		_blade_bar(h-d*.061,h-d*.24,w*.021,Color("b54429"))
		_blade_bar(h-d*.25,h-d*.294,w*.049,Color("ffc463"))
	finish()


func action(kind: String, _origin: Vector3, targets: Array, t: float, cmd: String, n: int, spell := "") -> void:
	if targets.is_empty() or not Timing.TIMING.has(n):
		return
	var sample := Timing.sample(n,t)
	if sample.y == 0 and not FMJFlipbookFx.has(n):
		return
	var tint: Color = TONES[kind]
	var middle := Vector3.ZERO
	for foot: Vector3 in targets:
		middle += foot
	light.position = middle / targets.size() + Vector3.UP + _eye.z * .6
	light.light_color = tint
	light.light_energy = .45 * sin(PI * t)
	# These HD tracks were authored from the right-hand enemy position.
	# Both GAM callers translate identical strokes, including shared magic.
	var facing := -1. if n in [6,8,9,15,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,55,56,57,242,243] else 1.
	# Remastered flipbook sheets (tools/fmj_anim_*.py) replace the procedural strokes.
	if flips.play(n, _origin, targets, t, _eye, cmd, tint):
		action_layers += 1
		return
	if n == Timing.FLYING_SWORD:
		_flying_sword(targets[0],t)
		return
	if cmd!="item" and Tracks.ROWS.has(n):
		_tracked(n, t, facing, targets, middle / targets.size(), tint, spell)
		return
	# A record stays on its assigned lane for its entire lifetime. Additional
	# targets never manufacture extra copies of a single active record.
	var frame := Timing.display(n,t)
	for j in sample.y:
		var i: int = frame[-1-j]
		var u := float(i) / maxf(sample.z - 1, 1.)
		var foot: Vector3 = targets[posmod(i,targets.size())]
		if n == 245:
			foot = middle / targets.size()
		if n == 34:
			u = float(i%9) / 8.
		elif n == 48:
			# Three notes recur in the same three lanes, even on one target.
			var lane := i % 3
			foot = targets[lane % targets.size()]
			if targets.size() < 3:
				foot += _eye.x * facing * [0.,.62,-.62][lane]
			if lane == 2:
				foot += _eye.y * .12
		elif n in [8,39]:
			# Seven pairs of parallel claw strokes, 50 source pixels apart.
			u = floori(i / 2.) / 6.
			var lane := u * (targets.size()-1)
			var start := floori(lane)
			foot = targets[start].lerp(targets[mini(start+1,targets.size()-1)],lane-start)
			var spread := .48 if n == 39 else -.48
			foot += _eye.x * facing * (spread if i%2 == 0 else -spread)
		var center := foot + _eye.y * .75 + _eye.z * .58
		var strength := .72 if j < targets.size() else .29 * (1. - float(j)/sample.y)
		_frame(n,center,facing,u,i,Color(tint,strength),cmd,spell)
		action_layers += 1


func _sigil(p: Vector3, x: Vector3, y: Vector3, i: int, c: Color) -> void:
	_loop(p,x,y,.19,c,.048,TAU*i/3.,TAU,4)
	_ray(p-y*.15,p+y*.15,.049,c)


func _flame(p: Vector3, x: Vector3, y: Vector3, a: float, c: Color) -> void:
	for j in range(-2,3):
		var start := p+x*j*.106
		var end := start+y*(.67-.13*absf(j))+x*.1*sin(j+a*3.)
		_facet(start-x*.116,start+x*.116,end,c)
		_ray(start,end,.1,c)


# Both records in a pair describe one slash, then its afterimage.
# A straight ray through all six positions looked like a single beam.
func _sabre(p: Vector3, x: Vector3, y: Vector3, tint: Color, echo: bool) -> void:
	var along := (-x + y*.8).normalized()
	var normal := (x*.8 + y).normalized()
	var tail := p - along*.59
	var color := Color(tint,tint.a*(.48 if echo else 1.))
	for j in range(1,9):
		var t := j/8.
		var curve := sin(t*PI)
		var tip := p + along*(1.18*t-.59) + normal*(curve*.11)
		var thickness := (.09 if echo else .16)*(.15+sin((t-.0625)*PI))
		_ray(tail,tip,thickness,color)
		tail = tip


# The row order identifies a blade or lane, not how long it survives.
# In particular the long afterimages of 24 outlive several newer strokes.
func _tracked(n: int, t: float, facing: float, targets: Array, middle: Vector3, tint: Color, spell: String) -> void:
	var frame := Timing.display(n,t)
	var rows: Array = Tracks.ROWS[n]
	var x := _eye.x * facing
	var y := _eye.y
	var scale_ := .017
	if n in [13,202,203,204]:
		scale_ = .012
	elif n in [10,17,18,21,23,24]:
		scale_ = .027
	for j in range(frame.size()-1,0,-1):
		var i: int = frame[j]
		var row: Vector4i = rows[i]
		var lane := i
		var dx := float(row.z)
		var dy := float(row.w)
		var column := false
		if n in [26,28,29,47]:
			var first := 4 if n == 28 else 5 if n == 29 else 0
			if i >= first:
				# The last few flames can all belong to the same column.
				lane = 0 if absf(dx)<40 else 1 if dx>0 else 2
				column = true
		elif n in [11,45,49]:
			lane = i%3
			column = true
		elif n == 54:
			lane = floori(i/8.)
			column = true
		var foot: Vector3 = targets[posmod(lane,targets.size())]
		if column and targets.size() >= 2:
			if n==45:
				dx -= [-40.,40.,-8.][lane]
			else:
				dx = 0.
		if n == 31:
			foot = targets[(i%2)%targets.size()]
			if targets.size()==3:
				foot = middle
		if n == 24:
			# The six diagonal strokes share one LCD-sized formation.
			# Re-centre each contiguous group on a real occupied lane in
			# bottom-to-top order. Do not duplicate strokes or add hits.
			var group := floori(float(i)*targets.size()/12.)
			foot = targets[targets.size()-1-group]
			var center := 60.-(group+.5)*120./targets.size()
			dx -= center
			dy += center*.8
		elif n==50 or (n in [202,203,204] and i < [8,7,4][n-202]):
			foot = middle
		var p := foot + y*.75 + _eye.z*.58 + (x*dx + y*dy)*scale_
		var c := Color(tint, .78 if action_layers < targets.size() else .32)
		action_layers += 1
		match n:
			4,14:
				_frame(n,p,facing,float(i)/(rows.size()-1),i,c,"magic",spell)
			15:
				if i<7:
					_sigil(p,x,y,i,c)
				else:
					_sword(p,-PI*.25,1.13,c,facing)
			30,31:
				var tip := p+y*(.62 if n!=30 else .37)+x*.1
				_facet(p-x*.18,p+x*.16,tip,c)
				_ray(p-x*.18,tip,.036,c)
			1,5,9,11,49,54:
				# Contractions and expansions restart on each pulse.
				var diameter: float
				if n==1:
					diameter = [32,26,21,32,15,26,32,21,26,15,21,15][i]
				elif n in [5,11]:
					diameter = [33,28,20,9,40,32,28,20,9][floori(i/3.) if n==11 else i]
				else:
					diameter = [24,30,36,40][(floori(i/3.) if n==49 else i)%4]
				if n in [1,5,9] and targets.size()>1:
					# The single-centre pulse is applied to each affected ally or enemy.
					for target: Vector3 in targets:
						_loop(p+(target-foot),x,y,diameter*.022,c,.063)
				else:
					_loop(p,x,y,diameter*.022,c,.063)
			50:
				_loop(p,x,y,.21,c,.055,PI*.125,TAU,8)
				_ray(p-x*.14,p+x*.14,.05,c)
			10:
				_loop(p-x*.55,x,y,.94,c,.18,-1.26,2.52)
			12:
				_sword(p,-PI*.5+[0.,-.38,.38][i%3],1.27,c,facing)
			13,17,18,21:
				_sword(p,PI*.25,1.32,c,facing)
				if n==21:
					_sword(p,PI*.75,1.32,c,facing)
			23:
				_loop(p,x,y,.79,c,.16,-2.07,2.6)
			24:
				_sabre(p,x,y,c,i%2==1)
			7,26,28,29:
				if (n==28 and i<4) or (n==29 and i<5):
					_ray(p-y*.34,p+y*.34,.09,c)
					_ray(p-x*.34,p+x*.34,.09,c)
				else:
					_flame(p,x,y,t*TAU,c)
			44:
				var tip := p+y*.62+x*.1
				_facet(p-x*.4,p+y*.22,tip,c)
				_facet(p+x*.4,p+y*.22,tip,c)
				_facet(p-x*.18,p+x*.16,tip,c)
				_ray(p-x*.18,tip,.036,c)
			45:
				_loop(p,x,y,.17,c,.071)
				_ray(p,p-x*.48+y*.29,.082,c)
			47:
				_loop(p,x,y,.54,c,.081,0.,PI)
				_loop(p-y*.44,x,y*.23,.73,c,.082)
				for sign_ in [-1.,1.]:
					_ray(p+x*.54*sign_,p-y*.44+x*.73*sign_,.07,c)
			202,203,204:
				# Opening attack and falling sparks are different phases.
				if n==202 and i<8:
					_sword(p,PI*.5,2.38 if i<5 else 2.38*(85.-20.*(i-4))/85.,c,facing)
				elif n==203:
					if i==0:
						_ray(p-x*.81,p+x*.81,.11,c)
					elif i<7:
						_sigil(p,x,y,i,c)
					else:
						_sword(p,-PI*.5,1.08,c,facing)
				elif n==204:
					if i<4:
						_flame(p,x,y,t*TAU,c)
					else:
						var d := (x*.56-y).normalized()
						_ray(p-d*.42,p+d*.42,.052,c)
						_facet(p-x*.11,p+x*.11,p+d*.42,c)
				else:
					_loop(p,x,y*.72,.19,c,.088,t*TAU,TAU,7)
					_ray(p-x*.14,p+x*.14,.09,c)


func _frame(n: int, p: Vector3, facing: float, u: float, i: int, c: Color, cmd: String, spell: String) -> void:
	var x := _eye.x * facing
	var y := _eye.y
	var a := TAU * u
	var v := 2. * u - 1.
	var radial := x * cos(a) + y * sin(a)
	# Only apply the observed motion to the identified spell. Other actions
	# can share its effect index, including consumables and enemy actions.
	match spell:
		"4:1:8":
			if u < .5:
				_loop(p,x*.44,y,.78,c,.066,PI*.25,TAU,4)
				_ray(p-y*.37,p+y*.37,.049,c)
				_ray(p-x*.18+y*.13,p+x*.18+y*.13,.04,c)
			else:
				_loop(p,x,y,.22+(u-.5)*1.53,c,.073)
			return
		"4:1:77":
			# Small sparks around the target's head, above the torso.
			var spin := a * 3.
			var at := p + x * (.49 * cos(spin)) + y * (.53 + .19 * sin(spin))
			_ray(at-x*.11,at+x*.11,.048,c)
			_ray(at-y*.13,at+y*.13,.048,c)
			return
		"4:1:65":
			p += y*.57 + x*.39
			_loop(p,x,y,.24,c,.055,a,4.8)
			_loop(p,x,y,.10,c,.072)
			return
		"4:1:80":
			var spin := a*3.
			p -= y*.54
			_loop(p,x,y*.46,.74,c,.095,spin,2.58)
			_loop(p,x,y*.46,.74,c,.095,spin+PI,2.58)
			return
		"4:2:6","4:3:2","4:4:2":
			var at := p + x*cos(a*3.)*.58 + y*(sin(a*3.)*.48-v*.42)
			_ray(at-y*.17,at+y*.17,.058,c)
			_ray(at-x*.14,at+x*.14,.058,c)
			return
		"4:1:66":
			# Six positions in each lane. Reflect X for the left-hand party.
			var beat := floori(i/3.)
			p += x*([-10.,1.,10.,10.,-9.,0.][beat]*.029)
			p += y*([-12.,-2.,8.,13.,8.,-2.][beat]*.029)
			_loop(p,x,y*.74,.14,c,.077)
			_ray(p+x*.12,p+x*.12+y*.47,.044,c)
			_ray(p+x*.12+y*.47,p+x*.32+y*.37,.04,c)
			return
	match n:
		3:
			# A short local effect. The same index also belongs to two remedies.
			var at := p + x * (.27 * cos(a)) + y * (.43 * sin(a))
			if cmd=="item":
				_ray(at-y*.31,at+y*.31,.073,c)
				_ray(at-x*.19,at+x*.19,.069,c)
			else:
				_sword(at, PI*.5 + i*TAU/3., .67,c,facing)
		1,4,5,9,11,14,16,49,52:
			var corners := 4 if n in [4,52] else 8 if n in [1,5,16] else 32
			var at := p + y * (v * .49 if cmd == "item" or n == 11 else .12 * sin(a))
			if n == 52:
				at -= y*v
			var radius := .33 + .46 * (1. - u if n in [9,49,52] else u)
			_loop(at,x,y,radius,c,.068,a,TAU,corners)
			if n == 14:
				for sign_ in [-1.,1.]:
					_loop(at+radial*radius*.5*sign_,x,y,radius*.5,c,.052,a,sign_*PI)
			elif n in [1,4,11,16,52]:
				_ray(at-y*radius,at+y*radius,.043,c)
				_ray(at-x*radius*.62,at+x*radius*.62,.043,c)
		201:
			var angle := i * 2.4
			p -= (x*cos(angle)+y*sin(angle)) * (1.32 * (1. - fposmod(u*4.,1.)))
			_sword(p,angle,1.3,c,facing)
		22:
			# 独孤刀: both actual callers use the same 1.3 trajectory,
			# (+25,-10) in screen pixels. Mirror the battlefield just once.
			var left := -_eye.x
			p += (left+y*.4) * v * .82
			_loop(p,left,y,.71,c,.19,-1.3,2.62)
		55,56:
			var normal := x - y*.78
			p += normal * v * .82
			_loop(p, x, y, 1.04 if n==56 else .71,c,.19,-1.3,2.62)
		6,8,38,39,46:
			var reach := y if n==46 else (x-y*.55)
			for finger in range(-2,3):
				var at := p + reach*v + (x if n==46 else y)*finger*.135
				var end := at + reach*(.45-.04*absf(finger))
				_ray(at,end,.073,c)
				_ray(end,end+(x if n==46 else -y)*.16,.044,c)
		19,25,27,40:
			p += radial * (1.04 if n==25 else .62) if n!=27 else -y*.49
			_flame(p,x,y,a,c)
		20:
			# 妙手空空 alternates two poses at the victim.
			var wrist := p-y*.41-x*.21
			var palm := wrist+y*.49+x*.21
			_loop(palm,x,y,.23,c,.062,.3,4.7)
			for finger in range(-2,3):
				var at := palm + x*finger*.083
				var curl := y*(.36-.037*absf(finger)-.16*(i%2))
				_ray(at,at+curl,.044,c)
				_ray(at+curl,at+curl-x*(.04+.068*(i%2)),.043,c)
		53,57:
			# Tiny motes are local to the affected unit, including cures.
			var angle := a*3. * (-1. if n==57 else 1.)
			var at := p+x*cos(angle)*.84+y*(.48*sin(angle)-v*.57)
			_ray(at-y*.114,at+y*.114,.045,c)
			_ray(at-x*.103,at+x*.103,.048,c)
		240,241:
			# Each lane crosses the target from lower left to upper right.
			var k := i if n == 240 else floori(i/3.)
			var tip: Vector3 = p + x*[-.87,-.42,.03,.28,.49][k] + y*[-.64,-.33,0.,.34,.57][k]
			var tail := tip-x*.99-y*.62
			_facet(tip+x*.12,tip+y*.15,tail,c)
			_ray(tip,tail,.077,Color(GOLD,c.a))
		244,245:
			var offset_: float = [-1.,-.75,-.25,.25,1.][i]
			var radius := .49 if n==244 else 1.41
			var at := p + (x+y*.8)*offset_
			_loop(at,x,y,radius,c,.19,-.56,2.61)
			_loop(at,x,y,radius+.09,Color(GOLD,c.a),.04,-.56,2.61)
		242,243:
			var at := p+y*2.54
			var offset := .0 if n==242 else .64 * sin(i*2.4)
			at += x * offset
			for j in 8:
				# The bolt may fork above the actor but ends on the chosen slot.
				var drift := offset*(7-j)/8. + .12*sin(j+i)+(-.17 if j%2 else .17)
				var end := p+y*(2.54-.39*(j+1)) + x*drift
				_ray(at,end,.104,c)
				if j==3:
					_ray(at,at-x*.47-y*.64,.056,c)
				at=end
		32,33:
			for j in 7:
				var at := p+y*(j*.23-.67)+x*.16*sin(a+j*.55)
				_loop(at,x,y*.3,(.27+.083*j)*(1.29 if n==33 else 1.),c,.097,a+j,4.97)
		34:
			# 魔音 repeats the same three clusters twice around one target.
			var beat := floori(i/3.) % 3
			p += x*(([9.,-12.,1.][i%3]+[0.,-4.,6.][beat])*.031)
			p += y*(([9.,-1.,-9.][i%3]+[0.,6.,10.][beat])*.031)
			_loop(p,x*.7,y,.32+u*.71,c,.09,a,TAU)
			_loop(p,x,y*.76,.14,c,.08)
			_ray(p+x*.13,p+x*.13+y*.46,.05,c)
		48:
			_loop(p,x,y*.74,.14,c,.077)
			_ray(p+x*.12,p+x*.12+y*.47,.044,c)
		37:
			# Fixed anchor, long hold then short strike.
			var last := p-x*.79
			for j in range(1,19):
				var q := j/18.
				var at := p+x*(q*1.58-.79)+y*(.21*sin(q*TAU*1.7)+q*q*(.72-.46*i))
				_ray(last,at,.088,c)
				last = at
			_facet(last+y*.11,last-y*.09,last+x*.19,c)
			_ray(last+x*.15,last+x*(.19+i*.16)-y*.06,.03,c)
		42:
			var wing := y*(.38 if i==0 else -.23)
			for sign_ in [-1.,1.]:
				var tip: Vector3 = p+x*sign_*.54
				_facet(p,tip,tip+wing,c)
				_ray(p,tip+wing,.053,c)
			_ray(p-y*.26,p+y*.29,.111,c)
		35,36,41,205:
			for j in (4 if n==205 else 3):
				var phi := a*3. + j*2.4
				var at := p+x*sin(phi)*.71+y*cos(phi*.65)*.62
				_loop(at,x,y,.062 if n in [41,205] else .14,c,.061,phi,TAU,9)
				_ray(at,at+radial*.22,.047,c)
		43:
			var at := p+x*sin(i*2.4)*.55+y*(v*.65+.12)
			for sign_ in [-1.,1.]:
				_facet(at+y*.33,at+x*.135*sign_,at-y*.55,c)
			_ray(at+y*.36,at-y*.55,.06,c)
		51:
			var axis := y
			for j in range(-3,4):
				_loop(p+axis*(j*.27),x,y,.16,c,.052,a,TAU,8)
