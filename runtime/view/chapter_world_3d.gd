class_name ChapterWorld3D
extends Node3D
## Standalone MAP presentation. No changes to ChapterSession or its save data.
const Builder = preload("res://view/fmj_map_builder_3d.gd")
const Catalog = preload("res://view/fmj_map_catalog.gd")
# Ambient colour/energy, key colour/energy, haze, lamp energy, precipitation.
const PROFILES := {
	1: ["9cb8e0", .48, "ffe2b8", 1.98, "ccb69a", .82, false],
	2: ["98b8cc", .49, "ffe5c2", 1.88, "9eb8ad", .45, false],
	3: ["c89b79", .46, "ffd5a0", .76, "241614", 2.85, false],
	5: ["b48166", .42, "ffb57a", .60, "201318", 3.35, false],
	6: ["8ea2d6", .45, "ffe5a8", 1.02, "2f1f26", 3.10, false],
	7: ["e0bd9e", .50, "ffd996", .94, "271920", 2.65, false],
	8: ["5a84d1", .32, "76baff", .34, "0f1b33", 5.80, false],
	9: ["b8c6e6", .52, "ffe0b0", 1.95, "c2ad8e", .78, false],
	"grave": ["829eb5", .42, "94beeb", 1.12, "566b7d", 1.10, false],
	"night": ["6382c4", .32, "9ac0ff", .64, "0f1a30", 3.25, false],
	"rain": ["6b88c9", .34, "76a0f5", .52, "142342", 2.85, true],
	"coast": ["a8cff2", .56, "ffefc2", 2.02, "89bfd0", .75, false]
}
const SPECIAL := {"2:1:7": "grave", "2:1:32": "grave", "2:1:43": "rain", "2:1:45": "coast"}
var builder: Builder
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var rain: CPUParticles3D
var godrays: Node3D
var _beam_material: ShaderMaterial
var focus: Vector3
var profile: Array
var _lamps: Array[OmniLight3D] = []
var _phase := 0.
var _web := OS.has_feature("web")
var _lit_center := Vector3.INF


func _make_builder(catalog: Catalog) -> Builder:
	return Builder.new(catalog)


func build(catalog: Catalog, id: String, weather := "") -> bool:
	if builder or not catalog.maps.has(id):
		return false
	var map: Dictionary = catalog.maps[id]
	profile = (
		PROFILES[weather]
		if not weather.is_empty()
		else PROFILES[SPECIAL.get(id, int(map.tile_set))]
	)
	builder = _make_builder(catalog)
	if not builder.assemble(self, id, float(profile[6])):
		return false
	_lighting()
	_optics()
	var half := Vector3((map.width - 1) * .5, .7, (map.height - 1) * .5)
	track(half)
	return true


func _shafts(battle: bool) -> void:
	if int(builder.record.tile_set) not in [1, 2, 9]:
		return
	godrays = Node3D.new()
	godrays.name = "Godrays"
	add_child(godrays)
	_beam_material = ShaderMaterial.new()
	_beam_material.shader = preload("res://view/shaders/godrays.gdshader")
	_shaft_light(float(profile in [PROFILES.night, PROFILES.rain, PROFILES.grave, PROFILES.coast]))
	var plane := QuadMesh.new()
	plane.size = Vector2(6.8, 7.6)
	plane.material = _beam_material
	# Fixed world anchors keep shafts stationary as the camera follows the hero.
	var width := 16 if battle else int(builder.record.width)
	var depth := 8 if battle else int(builder.record.height)
	for z in range(3, depth, 9):
		for x in range(2, width, 10):
			var beam := MeshInstance3D.new()
			beam.mesh = plane
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.position = Vector3(x + 1.7 * sin(z + x), 3.72, z + 1.4 * cos(x * .74))
			if battle:
				beam.position = Vector3(x - 7., 3.72, -1.8)
			else:
				beam.position.y += builder.position_at(Vector2i(x, z)).y
			godrays.add_child(beam)


func _shaft_light(night: float) -> void:
	if not _beam_material:
		return
	_beam_material.set_shader_parameter("beam_color", Color("ffd78c").lerp(Color("bcf0ff"), night))
	_beam_material.set_shader_parameter("intensity", .014 if profile[6] else lerpf(.072, .043, night))


func _lighting() -> void:
	_shafts(builder.entries.is_empty())
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(profile[4])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(profile[0])
	env.ambient_light_energy = profile[1]
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 3.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 25.5
	env.fog_depth_end = 42.5
	env.fog_depth_curve = 1.45
	env.fog_light_color = Color(profile[4])
	builder.set_mist(env.fog_light_color)
	env.fog_density = .88
	env.glow_enabled = not _web
	env.glow_intensity = .36
	env.glow_strength = .72
	env.glow_hdr_threshold = 1.15
	env.glow_bloom = .055
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = .95
		env.ssao_intensity = 1.65
		env.ssao_power = 1.25
	camera.environment = env
	sun.rotation_degrees = Vector3(-48, -36, 0)
	sun.light_energy = profile[3]
	sun.light_color = Color(profile[2])
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 38. if _web else 39.
	if _web:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	else:
		# The play plane stays at 27 m. Use filtered shadows without a penumbra search.
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.shadow_blur = 1.42
	sun.shadow_bias = .042
	sun.shadow_normal_bias = .66
	sun.light_angular_distance = 0.
	add_child(sun)
	for point in builder.lights:
		var light := OmniLight3D.new()
		light.position = point
		light.light_color = Color("ff9d4d")
		light.light_energy = profile[5] * (.57 if builder.record.id == "2:1:43" else 1.)
		light.omni_range = 5.3
		light.omni_attenuation = 1.18
		light.distance_fade_enabled = true
		light.distance_fade_begin = 34.
		light.distance_fade_length = 8.
		add_child(light)
		_lamps.append(light)
	if profile[6]:
		rain = CPUParticles3D.new()
		rain.amount = 360 if _web else 1640
		rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rain.emission_box_extents = Vector3(11, .15, 10)
		rain.lifetime = .91
		rain.preprocess = .88
		rain.direction = Vector3(-.16, -1, 0)
		rain.spread = 3
		rain.initial_velocity_min = 9.8
		rain.initial_velocity_max = 12.
		rain.particle_flag_align_y = true
		var drop := BoxMesh.new()
		drop.size = Vector3(.011, .29, .011)
		var film := StandardMaterial3D.new()
		film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		film.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		film.albedo_color = Color(.64, .83, 1., .39)
		drop.material = film
		rain.mesh = drop
		rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rain)


func _process(delta: float) -> void:
	_phase += delta
	if not profile.is_empty() and int(builder.record.tile_set) == 8:
		for i in _lamps.size():
			_lamps[i].light_energy = (
				profile[5] * (1. + .067 * sin(_phase * 8. + i) + .045 * cos(_phase * 21. + i * 4))
			)


func _optics() -> void:
	camera.fov = 18.
	camera.near = .2
	camera.far = 48. if _web else 80.
	camera.current = true
	add_child(camera)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		var lens := CameraAttributesPractical.new()
		lens.dof_blur_far_enabled = true
		lens.dof_blur_far_distance = 35.5
		lens.dof_blur_far_transition = 12.0
		lens.dof_blur_near_enabled = true
		lens.dof_blur_near_distance = 24.5
		lens.dof_blur_near_transition = 6.2
		lens.dof_blur_amount = .068
		camera.attributes = lens
	else:
		var plane := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		plane.mesh = quad
		plane.position.z = -1.
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var optics := ShaderMaterial.new()
		optics.shader = preload("res://view/focus.gdshader")
		optics.set_shader_parameter("lightweight", _web)
		optics.render_priority = -127
		plane.material_override = optics
		camera.add_child(plane)
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/lens.gdshader")
	mat.set_shader_parameter(
		"fallback", RenderingServer.get_current_rendering_method() != "forward_plus"
	)
	rect.material = mat
	layer.add_child(rect)


func track(target: Vector3, tilt := 33., yaw := 0.) -> void:
	focus = target
	if _web and _lamps.size() > 3 and _lit_center.distance_squared_to(target) > 1.:
		_lit_center = target
		# Sort a copy to keep flicker phases tied to their original lamps.
		var ranked := _lamps.duplicate()
		ranked.sort_custom(
			func(a, b):
				return (
					a.position.distance_squared_to(target) < b.position.distance_squared_to(target)
				)
		)
		for i in ranked.size():
			ranked[i].visible = i < 3
	var offset := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(tilt)).rotated(
		Vector3.UP, deg_to_rad(yaw)
	)
	camera.position = focus + offset * 26.65
	camera.basis = Basis.looking_at(-offset, Vector3.UP)
	if rain:
		rain.position = focus + Vector3(0, 7, 1)


func place_actor(resource: String, cell: Vector2i, pose := "south_0") -> Node3D:
	var frame := builder.catalog.actor_frame(resource, pose)
	if not frame:
		return null
	var actor := preload("res://view/fmj_puppet.gd").new()
	add_child(actor)
	actor.position = builder.position_at(cell)
	var unit := .0275 * (32. / maxf(32., float(frame.get_width())))
	actor.set_frame(frame, camera.basis, unit)
	if not profile.is_empty():
		var is_dark := int(builder.record.tile_set) in [3, 5, 6, 7, 8] or bool(profile[6])
		var amb := Color(profile[0]).lerp(Color(profile[2]), 0.35)
		actor.body.modulate = Color.WHITE.lerp(amb, 0.34 if is_dark else 0.14)
	return actor


func place_chest(object: Dictionary) -> MeshInstance3D:
	if object.get("hidden", false) or object.get("resource") not in ["3:4:9", "3:4:15"]:
		return null
	var chest := MeshInstance3D.new()
	chest.mesh = builder.catalog.meshes.Chest
	chest.position = builder.position_at(Vector2i(object.x, object.y))
	chest.scale = Vector3.ONE * (.81 if object.resource == "3:4:9" else 1.16)
	add_child(chest)
	return chest
