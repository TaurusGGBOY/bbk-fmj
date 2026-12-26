extends RefCounted
## Two opaque surfaces per exterior, independent of the MAP's support meshes.
## All dimensions are in tiles. Coordinates are local to the field root.
var ledges := SurfaceTool.new()
var skirt := SurfaceTool.new()


func _init() -> void:
	ledges.begin(Mesh.PRIMITIVE_TRIANGLES)
	skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	ledges.set_smooth_group(-1)
	skirt.set_smooth_group(-1)


func finish(parent: Node3D, has_skirt: bool) -> void:
	var pigment := StandardMaterial3D.new()
	pigment.vertex_color_use_as_albedo = true
	pigment.cull_mode = BaseMaterial3D.CULL_DISABLED
	pigment.roughness = .96
	for surface in [ledges, skirt]:
		if surface == skirt and not has_skirt:
			continue
		surface.generate_normals()
		var node := MeshInstance3D.new()
		node.name = "SteppedRelief" if surface == ledges else "RoadSkirt"
		node.mesh = surface.commit()
		node.material_override = pigment
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	ledges.set_color(tint)
	for vertex in [a, c, b, a, d, c]:
		ledges.add_vertex(vertex)


# Two adjacent shelves with exposed risers. The nearest point is the MAP boundary.
func terrace(origin: Vector3, outward: Vector3, high: bool, shade: float) -> void:
	var along := outward.cross(Vector3.UP) * .5
	var face := Color("49483e").lerp(Color("78654d"), shade).srgb_to_linear()
	var cap := Color("475939").lerp(Color("879052"), shade).srgb_to_linear()
	var rise := .15 + floorf(shade * 3.) * .055
	for tier in 2:
		var top: Vector3 = origin + Vector3.UP * rise * (tier + 1 if high else .48 - tier * .56)
		var a := top - along
		var b := top + along
		var width := outward * (.47 if tier == 0 else .68)
		var bottom := Vector3.DOWN * (rise * (tier + 1) + .66)
		_quad(a, b, b + width, a + width, cap.lightened(.035 * tier))
		_quad(a, a + bottom, b + bottom, b, face)
		_quad(b, b + bottom, b + width + bottom, b + width, face)
		_quad(b + width, b + width + bottom, a + width + bottom, a + width, face)
		_quad(a + width, a + width + bottom, a + bottom, a, face)
		origin += width


# Each cluster stays within 0.13 of a centre at most 0.36 from its solid tile centre.
func border(p: Vector3, direction: Vector3, seed_value: float, wall: bool) -> void:
	var tangent := direction.cross(Vector3.UP)
	var base := p + direction * .36 + tangent * (.42 * seed_value - .21)
	var moss := Color("526137").lerp(Color("7a863f"), seed_value).srgb_to_linear()
	var pebble := Color("756653").lerp(Color("a19980"), seed_value).srgb_to_linear()
	_rosette(base, .102, .014, moss)
	_rosette(base + tangent * .12, .041 + .024 * seed_value, .052, pebble)
	_rosette(base + tangent * .19, .029, .024, pebble.darkened(.21))
	var root := base - tangent * .046
	for i in 4:
		var lean := (float(i) - 1.5) * .039
		var tip := root + tangent * lean + Vector3.UP * (.09 + .082 * absf(sin(seed_value*11. + i)))
		skirt.set_color(moss.lightened(.04 * i))
		skirt.add_vertex(root - tangent * .018)
		skirt.add_vertex(tip + direction * (.013 * i))
		skirt.add_vertex(root + tangent * .018)
	if not wall or seed_value > .54:
		var leaf := base - tangent * .175 + Vector3.UP * .012
		var vein := tangent.rotated(Vector3.UP, seed_value * 4.) * .061
		var across := vein.cross(Vector3.UP) * .46
		skirt.set_color(Color("d89a3c").srgb_to_linear())
		for vertex in [leaf - vein, leaf - across, leaf + vein, leaf + vein, leaf + across, leaf - vein]:
			skirt.add_vertex(vertex)


func _rosette(p: Vector3, radius: float, height: float, tint: Color) -> void:
	var last := Vector3.RIGHT * radius
	for i in range(1, 7):
		var next := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / 6.) * radius
		next.z *= .71
		skirt.set_color(tint.darkened(.06 * (i % 3)))
		skirt.add_vertex(p + Vector3.UP * height)
		skirt.add_vertex(p + last)
		skirt.add_vertex(p + next)
		last = next
