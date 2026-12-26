extends Node3D
## Model-local units are native texels, +Y up. The pivot is the sole of the support foot.
var relief := MeshInstance3D.new()
var ink := ShaderMaterial.new()
var breath := 0.
var weight := 0.
var reach := 0.


func _init() -> void:
	ink.shader = preload("res://view/fmj_ink.gdshader")
	relief.material_override = ink
	relief.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(relief)


func sculpt(mesh: Mesh, sprite: Sprite3D, box: Rect2i, rest: Texture2D, blend: float) -> void:
	relief.mesh = mesh
	basis = sprite.basis
	var unit := sprite.pixel_size
	var frame := sprite.texture
	var size := frame.get_size()
	var pivot := Vector2(size.x*.5-sprite.offset.x, size.y-box.end.y)
	relief.position = Vector3(-pivot.x,-pivot.y,0.)*unit
	relief.scale = Vector3.ONE*unit
	ink.set_shader_parameter("frame",frame)
	ink.set_shader_parameter("rest",rest if rest else frame)
	ink.set_shader_parameter("walking", rest != null)
	ink.set_shader_parameter("mix_rest",blend)
	ink.set_shader_parameter("anchor",Vector3(pivot.x,pivot.y,box.size.y))


func walk(angle: float, swing: float, pulse: float, nod: float) -> void:
	breath = pulse*.005*(1.-absf(swing))
	weight = .002*swing*swing
	reach = swing
	ink.set_shader_parameter("pivot_turn",angle)
	ink.set_shader_parameter("chest",breath-weight-.024*nod)


func battle(jump: float, escape: bool, alpha: float) -> void:
	position.y = jump+.014
	ink.set_shader_parameter("flip",escape)
	ink.set_shader_parameter("opacity",alpha)
