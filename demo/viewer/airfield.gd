extends Node3D

const COURSE := deg_to_rad(200.0)
const GRASS_HEIGHT := -0.065
const RUNWAY_HEIGHT := 0.025
const GROVE := preload("res://grove.gd")

var _runway := Node3D.new()
var grove := GROVE.new()

var _asphalt := _material("#62676a")
var _apron := _material("#92918a")
var _taxi_paint := _material("#d9ad43")
var _metal := _material("#c2c5bd")
var _hangar := _siding("#aaa899")
var _door := _material("#475d67")
var _hangar_door := _siding("#566b74")
var _roof := _material("#657f86")
var _amber := _material("#d48240")


func _ready() -> void:
	_make_sky()
	add_child(_runway)
	_runway.rotation.y = -COURSE
	_make_ground(_runway)
	_make_runway(_runway)
	_make_taxiway(_runway)
	_make_hangars(_runway)
	_make_windsock(_runway)
	_make_verges(_runway)
	_runway.add_child(grove)


func ground_height(point: Vector3) -> float:
	var local := _runway.to_local(point)
	if absf(local.x) <= 15.5 and local.z >= -1080.0 and local.z <= 40.0:
		return RUNWAY_HEIGHT
	return GRASS_HEIGHT


func _make_sky() -> void:
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = _texture("res://sky.png")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c7d9e8")
	environment.ambient_light_energy = 0.43
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a3b8c3")
	environment.fog_density = 0.00038
	environment.fog_sky_affect = 0.10
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-31.0, 14.0, 0.0)
	sun.light_color = Color("#fff0d8")
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _make_ground(runway: Node3D) -> void:
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://grass.gdshader")
	grass.set_shader_parameter("grass_detail", _texture("res://textures/grass.jpg"))
	grass.set_shader_parameter("terrain_detail", _texture("res://textures/terrain.jpg"))
	_plane(runway, Vector3(0, GRASS_HEIGHT, 0), Vector2(12000, 12000), grass)


func _make_runway(runway: Node3D) -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://runway.gdshader")
	asphalt.set_shader_parameter("aggregate", _texture("res://textures/asphalt.jpg"))
	_plane(runway, Vector3(0, RUNWAY_HEIGHT, -520), Vector2(31, 1120), asphalt)
	_runway_number(runway, "20", 13.0, 0.0)
	_runway_number(runway, "02", -1053.0, PI)

	var lamp_body := CylinderMesh.new()
	lamp_body.top_radius = 0.115
	lamp_body.bottom_radius = 0.14
	lamp_body.height = 0.24
	lamp_body.radial_segments = 8
	var lights: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i in range(25):
		var z := 30.0 - i * 46.0
		for side in [-1.0, 1.0]:
			lights.append(Transform3D(Basis.IDENTITY, Vector3(side * 15.87, 0.13, z)))
			colors.append(Color("#e5e4d3") if i < 20 else Color("#e2b16c"))
	_instances(runway, lamp_body, _metal, lights, colors)


func _runway_number(parent: Node3D, number: String, z: float, heading: float) -> void:
	var label := _label(parent, number, Vector3(0, 0.034, z), 0.068, Color("#e8e7db"))
	label.rotation = Vector3(-PI / 2.0, heading, 0.0)


func _make_taxiway(runway: Node3D) -> void:
	var taxi := Curve2D.new()
	taxi.add_point(Vector2(15, -57), Vector2.ZERO, Vector2(26, 0))
	taxi.add_point(Vector2(71, -57), Vector2(-17, 0), Vector2(18, 0))
	taxi.add_point(Vector2(99, -85), Vector2(0, 17), Vector2(0, -28))
	taxi.add_point(Vector2(99, -741), Vector2(0, 28), Vector2(0, -22))
	taxi.add_point(Vector2(72, -770), Vector2(17, 0), Vector2(-18, 0))
	taxi.add_point(Vector2(15, -770), Vector2(25, 0))
	var points := taxi.get_baked_points()
	_ribbon(runway, points, 6.2, -0.005, _asphalt)
	_ribbon(runway, points, 0.17, 0.035, _taxi_paint)

	var blue := _material("#426e9a")
	for z in [-104.0, -165.0, -225.0, -287.0, -349.0, -411.0, -473.0, -535.0, -597.0, -659.0, -721.0]:
		_box(runway, Vector3(91.8, 0.13, z), Vector3(0.21, 0.26, 0.21), blue)
		_box(runway, Vector3(106.25, 0.13, z), Vector3(0.21, 0.26, 0.21), blue)
	for x in [32.0, 32.52, 33.04, 33.56]:
		var dashed: bool = x < 33.0
		if dashed:
			for z in range(-62, -51, 2):
				_plane(runway, Vector3(x, 0.035, z), Vector2(0.15, 1.1), _taxi_paint)
		else:
			_plane(runway, Vector3(x, 0.035, -57), Vector2(0.15, 11.2), _taxi_paint)

	var sign_at := Vector3(34, 0.56, -64.2)
	var red := _material("#7d2925")
	_box(runway, sign_at, Vector3(2.55, 0.89, 0.18), red)
	_box(runway, sign_at + Vector3(1.77, 0.0, 0), Vector3(0.94, 0.89, 0.18), _door)
	_label(runway, "20–02", sign_at + Vector3(0, 0, 0.104), 0.0049, Color("#f1eee2"))
	_label(runway, "A", sign_at + Vector3(1.77, 0, 0.104), 0.0049, Color("#f4c55a"))


func _ribbon(parent: Node3D, points: PackedVector2Array, half_width: float, height: float,
		material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(points.size()):
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 1, points.size() - 1)]
		var tangent := (after - before).normalized()
		var cross := Vector2(-tangent.y, tangent.x) * half_width
		var left := points[i] + cross
		var right := points[i] - cross
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(left.x, height, left.y))
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(right.x, height, right.y))
	_part(parent, surface.commit(), Vector3.ZERO, material)


func _make_hangars(runway: Node3D) -> void:
	_plane(runway, Vector3(130, -0.035, -151), Vector2(64, 159), _apron)
	_plane(runway, Vector3(140, -0.045, -234), Vector2(74, 9.5), _asphalt)
	var buildings := [
		Vector4(147, -102, 21, 26),
		Vector4(145, -137, 25, 27),
		Vector4(148, -175, 22, 28),
		Vector4(148, -212, 19, 21),
	]
	for i in range(buildings.size()):
		var b: Vector4 = buildings[i]
		_hangar_building(runway, Vector3(b.x, 0, b.y), Vector2(b.z, b.w), i)

	_box(runway, Vector3(113, 1.45, -80), Vector3(12, 2.9, 7.2), _hangar)
	_box(runway, Vector3(113, 3.0, -80), Vector3(12.8, 0.28, 7.9), _roof)
	_box(runway, Vector3(113, 2.12, -76.36), Vector3(7.2, 1.11, 0.09), _door)
	_label(runway, "FLIGHT OFFICE", Vector3(113, 2.94, -76.30), 0.006, Color("#e8e7db"))

	for x in [111.0, 121.0, 131.0]:
		_plane(runway, Vector3(x, 0.010, -121), Vector2(0.13, 11.0), _taxi_paint)
		_plane(runway, Vector3(x, 0.010, -123), Vector2(6.6, 0.13), _taxi_paint)
	_plane(runway, Vector3(123, -0.035, -402), Vector2(51, 59), _apron)
	_hangar_building(runway, Vector3(141, 0, -416), Vector2(19, 24), buildings.size())


func _hangar_building(parent: Node3D, at: Vector3, size: Vector2, index: int) -> void:
	var walls := 4.9 + 0.3 * (index % 2)
	var slope := deg_to_rad(12.0)
	_box(parent, at + Vector3(0, walls * 0.5, 0), Vector3(size.x, walls, size.y), _hangar)
	var gable := _surface()
	var corners := [
		Vector3(-size.x / 2, walls, -size.y / 2),
		Vector3(size.x / 2, walls, -size.y / 2),
		Vector3(0, walls + tan(slope) * size.x / 2, -size.y / 2),
		Vector3(-size.x / 2, walls, size.y / 2),
		Vector3(size.x / 2, walls, size.y / 2),
		Vector3(0, walls + tan(slope) * size.x / 2, size.y / 2),
	]
	for i in [0, 1, 2, 3, 5, 4]:
		gable.add_vertex(corners[i])
	gable.generate_normals()
	_part(parent, gable.commit(), at, _hangar)

	for side in [-1.0, 1.0]:
		var roof := _box(parent, at + Vector3(side * size.x / 4, walls + tan(slope) * size.x / 4, 0),
			Vector3(size.x / (2.0 * cos(slope)) + 0.81, 0.23, size.y + 0.82), _roof)
		roof.rotation.z = -side * slope
	var front := at - Vector3(size.x * 0.5 + 0.05, 0, 0)
	_box(parent, front + Vector3(0, 2.15, 0), Vector3(0.12, 4.3, size.y - 4.1), _hangar_door)
	for offset in [-0.34, -0.17, 0.0, 0.17, 0.34]:
		_box(parent, front + Vector3(-0.07, 2.15, offset * (size.y - 4.0)),
			Vector3(0.08, 4.3, 0.07), _metal)
	var number := _label(parent, str(index + 1), front + Vector3(-0.13, 4.43, 0), 0.008, Color("#e8e7db"))
	number.rotation.y = -PI / 2.0


func _make_windsock(runway: Node3D) -> void:
	var base := Vector3(-34, 0, -83)
	_box(runway, base + Vector3(0, 0.06, 0), Vector3(0.78, 0.12, 0.78), _apron)
	_cylinder(runway, base + Vector3(0, 2.25, 0), 0.048, 0.055, 4.5, _metal)
	var origin := base + Vector3(0, 4.3, 0)
	var axis := Vector3(-0.24, -0.41, -0.87).normalized()
	for i in range(5):
		var wide := lerpf(0.34, 0.12, i / 5.0)
		var narrow := lerpf(0.34, 0.12, (i + 1) / 5.0)
		_cylinder(runway, origin + axis * (0.39 * i + 0.20), narrow, wide, 0.394,
			_amber if i % 2 == 0 else _metal).quaternion = Quaternion(Vector3.UP, axis)


func _instances(parent: Node3D, mesh: Mesh, material: StandardMaterial3D,
		transforms: Array[Transform3D], colors: Array[Color]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in range(transforms.size()):
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_color(i, colors[i])
	var instance := MultiMeshInstance3D.new()
	material.vertex_color_use_as_albedo = true
	instance.material_override = material
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _make_verges(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 323
	var surface := _surface()
	for i in range(8):
		var angle := i * 2.399
		var direction := Vector3(cos(angle), 0, sin(angle))
		var width := direction.cross(Vector3.UP) * rng.randf_range(0.012, 0.023)
		var root := direction * rng.randf_range(0.04, 0.30)
		var tip := root + direction * rng.randf_range(0.06, 0.23) + Vector3.UP * rng.randf_range(0.13, 0.30)
		for point in [root - width, tip, root + width]:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(point)
	var mesh := surface.commit()
	var material := _material("#ffffff")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for block in range(5):
		var poses: Array[Transform3D] = []
		var colors: Array[Color] = []
		for side in [-1.0, 1.0]:
			for i in range(430):
				var z := 39.0 - block * 224.0 - rng.randf_range(0.0, 224.0)
				var x: float = side * rng.randf_range(15.58, 22.2)
				if side > 0 and (absf(z + 57.0) < 7.4 or absf(z + 770.0) < 7.4):
					continue
				var pose := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.45, 1.15))
				poses.append(Transform3D(pose, Vector3(x, GRASS_HEIGHT, z)))
				colors.append(Color("#4a592f").lerp(Color("#897e4a"), rng.randf_range(0, 0.80)))
		_instances(parent, mesh, material, poses, colors)


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _label(parent: Node3D, text: String, at: Vector3, pixel: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 112
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = color
	label.position = at
	parent.add_child(label)
	return label


func _plane(parent: Node3D, at: Vector3, size: Vector2, material: Material) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	_part(parent, mesh, at, material).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, material)


func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float,
		material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	return _part(parent, mesh, at, material)


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


func _material(hex: String) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = Color(hex)
	result.roughness = 0.83
	return result


func _texture(path: String) -> ImageTexture:
	var pixels := Image.load_from_file(path)
	pixels.generate_mipmaps()
	return ImageTexture.create_from_image(pixels)


func _siding(hex: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://metal_siding.gdshader")
	material.set_shader_parameter("tint", Color(hex))
	return material
