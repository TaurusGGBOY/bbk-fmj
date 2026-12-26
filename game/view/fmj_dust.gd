extends MeshInstance3D
## One bounded world-space batch, shared by all feet on this map.
var marks: Array[Dictionary] = []
var batch := ImmediateMesh.new()
var limit := 5 if OS.has_feature("web") else 16


func _init() -> void:
	mesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = mat


func land(p: Vector3, tone := Color("ebcb8f"), ink := false) -> void:
	if marks.size() == limit:
		marks.pop_front()
	marks.append({"foot": p, "age": 0., "tone": tone, "ink": ink})


func advance(delta: float, axes: Basis) -> void:
	if marks.is_empty():
		return
	batch.clear_surfaces()
	for i in range(marks.size() - 1, -1, -1):
		marks[i].age += delta / (.71 if marks[i].ink else .38)
		if marks[i].age >= 1.:
			marks.remove_at(i)
	if marks.is_empty():
		return
	batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for m in marks:
		var t: float = m.age
		for i in 32 if m.ink else (5 if limit == 5 else 10):
			var dir := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
			var p: Vector3 = m.foot + dir * (.09 + t * (.26 + .11 * (i % 4)))
			p.y += .03 + (t * (.16 + .07 * (i % 4)) if not m.ink else .12 * (i % 10) + t * .75)
			var size := (.021 + .006 * (i % 4)) * (1. - t * t)
			var x := axes.x * size
			var y := axes.y * size * (1.6 if m.ink else .69)
			batch.surface_set_color(Color(m.tone, (1. - t) * (.94 if m.ink else .54)))
			for vertex in [p + x, p + y, p - x, p - x, p - y, p + x]:
				batch.surface_add_vertex(vertex)
	batch.surface_end()
