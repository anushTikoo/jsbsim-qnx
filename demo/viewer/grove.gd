extends Node3D

const TREE_CLEARANCE := 12.0
const TRUNK_CENTER := Vector3(0, 0.30, 0)
const TRUNK_RADIUS := Vector3(0.057, 0.33, 0.057)
const CROWN_CENTER := Vector3(0, 0.69, 0)
const CROWN_RADIUS := Vector3(0.34, 0.25, 0.34)

var _trees: Array[Transform3D] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 237
	for side in [-1.0, 1.0]:
		for i in range(108):
			var z := 355.0 - i * 16.3 + rng.randf_range(-10.0, 10.0)
			var line := 158.0 + 31.0 * sin(z * 0.009) + 17.0 * cos(z * 0.029)
			var density := smoothstep(-0.30, 0.49, sin(z * 0.023 + side * 1.7))
			var distance: float = line + rng.randf_range(0.0, 32.0 + 46.0 * density) + 33.0 * (side + 1.0)
			_plant(Vector3(side * distance, -0.055, z), rng)
			if density > 0.68 and i % 2 == 0:
				_plant(Vector3(side * (distance + 9.0), -0.055, z - 5), rng)
	for i in range(185):
		var x := rng.randf_range(-1950.0, 1950.0)
		var z := rng.randf_range(-3000.0, 1400.0)
		if absf(x) < 290.0 and z > -1310.0 and z < 410.0:
			continue
		if absf(sin(x * 0.017 + z * 0.006)) > 0.38:
			_plant(Vector3(x, -0.055, z), rng)
	for z in [-27.0, -37.0, -43.0, -53.0, -72.0, -88.0]:
		_plant(Vector3(-61.0 + rng.randf_range(-9, 8), -0.055, z), rng)

	var bark := _material("res://textures/bark.jpg", Color("#716959"))
	var leaves := _material("res://textures/leaf-spray.png", Color("#eaf0db"))
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaves.alpha_scissor_threshold = 0.45
	leaves.backlight_enabled = true
	leaves.backlight = Color("#343a1b")
	leaves.vertex_color_use_as_albedo = true
	for variant in range(3):
		var parts := _tree_meshes(419 + 761 * variant)
		_batch(parts[0], bark, variant)
		_batch(parts[1], leaves, variant)


func impact(previous: Transform3D, current: Transform3D, points: Array) -> bool:
	var from := to_local(previous.origin)
	var to := to_local(current.origin)
	if minf(from.y, to.y) > 23.0:
		return false
	var low := from.min(to) - Vector3.ONE * TREE_CLEARANCE
	var high := from.max(to) + Vector3.ONE * TREE_CLEARANCE
	var local_space := global_transform.affine_inverse()
	for tree in _trees:
		var center := tree.origin
		if center.x < low.x or center.x > high.x or center.z < low.z or center.z > high.z:
			continue
		var inverse := tree.affine_inverse() * local_space
		var start := inverse * previous
		var finish := inverse * current
		for point: Vector3 in points:
			var a := start * point
			var b := finish * point
			if _intersects(a, b, TRUNK_CENTER, TRUNK_RADIUS) or _intersects(a, b, CROWN_CENTER, CROWN_RADIUS):
				return true
	return false


func _intersects(a: Vector3, b: Vector3, center: Vector3, radii: Vector3) -> bool:
	var start := (a - center) / radii
	var finish := (b - center) / radii
	return Geometry3D.get_closest_point_to_segment(Vector3.ZERO, start, finish).length_squared() <= 1.0


func _plant(at: Vector3, rng: RandomNumberGenerator) -> void:
	var height := rng.randf_range(5.8, 12.5)
	var width := height * rng.randf_range(0.74, 1.12)
	var pose := Basis(Vector3.UP, rng.randf_range(0, TAU)) * Basis.from_scale(Vector3(width, height, width))
	_trees.append(Transform3D(pose, at))


func _tree_meshes(seed_value: int) -> Array[ArrayMesh]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown := SurfaceTool.new()
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(0.014, 0.42, -0.029)
	var top := Vector3(-0.043, 0.88, 0.024)
	_branch(wood, Vector3.ZERO, fork, 0.048, 0.027)
	_branch(wood, fork, top, 0.029, 0.006)
	for i in range(10):
		var angle := i * 2.399 + rng.randf_range(-0.41, 0.41)
		var radial := Vector3(cos(angle), 0, sin(angle))
		var level := rng.randf_range(0.48, 0.83)
		var reach := (1.0 - (level - 0.48) * 0.97) * rng.randf_range(0.24, 0.43)
		var base := fork.lerp(top, inverse_lerp(0.48, 0.84, level) * 0.68)
		var tip := radial * reach + Vector3.UP * level
		var mid := base.lerp(tip, 0.64) + Vector3.DOWN * 0.04
		_branch(wood, base, mid, 0.018, 0.011)
		_branch(wood, mid, tip, 0.011, 0.003)
		for j in range(5):
			var twig := mid.lerp(tip, rng.randf_range(0.28, 1.04))
			twig += Vector3(rng.randf_range(-0.09, 0.09), rng.randf_range(0.0, 0.15), rng.randf_range(-0.09, 0.09))
			var yaw := angle + j * 1.63
			var width := rng.randf_range(0.25, 0.39)
			var right := Vector3(cos(yaw), rng.randf_range(-0.38, 0.38), sin(yaw)).normalized()
			var up := Vector3(sin(yaw) * 0.57, 0.82, -cos(yaw) * 0.57)
			var tone := Color("#81906a").lerp(Color("#e4e9bc"), rng.randf())
			_spray(crown, twig, right * width, up * width * 0.80, tone, Vector3.UP.lerp(radial, 0.68).normalized())
	wood.generate_normals()
	return [wood.commit(), crown.commit()]


func _branch(surface: SurfaceTool, start: Vector3, end: Vector3, root: float, tip: float) -> void:
	var frame := Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	for i in range(8):
		var a := i * TAU / 8.0
		var b := (i + 1) * TAU / 8.0
		var left := frame * Vector3(cos(a), 0, sin(a))
		var right := frame * Vector3(cos(b), 0, sin(b))
		var points := [start + left * root, start + right * root, end + left * tip, end + right * tip]
		var uv := [Vector2(i / 8.0, 0), Vector2((i + 1) / 8.0, 0),
			Vector2(i / 8.0, 2), Vector2((i + 1) / 8.0, 2)]
		for index in [0, 1, 2, 1, 3, 2]:
			surface.set_uv(uv[index])
			surface.add_vertex(points[index])


func _spray(surface: SurfaceTool, center: Vector3, right: Vector3, up: Vector3,
		tone: Color, normal: Vector3) -> void:
	var points := [center - right * 0.5 + up * 0.5, center + right * 0.5 + up * 0.5,
		center - right * 0.5 - up * 0.5, center + right * 0.5 - up * 0.5]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]
	for index in [0, 1, 2, 1, 3, 2]:
		surface.set_normal(normal)
		surface.set_uv(uv[index])
		surface.set_color(tone)
		surface.add_vertex(points[index])


func _batch(mesh: ArrayMesh, material: StandardMaterial3D, variant: int) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = (_trees.size() + 2 - variant) / 3
	for i in range(batch.instance_count):
		batch.set_instance_transform(i, _trees[i * 3 + variant])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _material(path: String, tint: Color) -> StandardMaterial3D:
	var image := Image.load_from_file(path)
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.albedo_color = tint
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.roughness = 0.92
	return material
