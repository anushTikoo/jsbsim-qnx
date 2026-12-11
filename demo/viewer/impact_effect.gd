extends Node3D

const DURATION := 3.4

var _light := OmniLight3D.new()
var _elapsed := 0.0


func _ready() -> void:
	var image := Image.load_from_file("res://textures/smoke.png")
	image.generate_mipmaps()
	var smoke := ImageTexture.create_from_image(image)
	_burst(22, 0.81, 1.62, Vector2(1.4, 5.8), Vector3.UP, Vector3.UP * 1.5, smoke,
		[Color("#ffdc83"), Color("#f08a31"), Color("#8f3816"), Color(0.48, 0.14, 0.04, 0)])
	_burst(12, 0.47, 1.65, Vector2(1.4, 7.4), Vector3.UP, Vector3.UP, smoke,
		[Color("#fff6cf"), Color("#fcb858"), Color(0.68, 0.21, 0.035, 0)], true)
	_burst(42, 2.85, 1.21, Vector2(1, 4.1), Vector3(0.08, 1, 0.05), Vector3(0.65, 1.9, -0.15), smoke,
		[Color(0.39, 0.34, 0.29, 0.68), Color(0.30, 0.29, 0.28, 0.58),
			Color(0.41, 0.39, 0.36, 0.32), Color(0.47, 0.43, 0.39, 0)])
	_burst(31, 0.94, 0.046, Vector2(5, 16), Vector3.UP, Vector3.DOWN * 10, null,
		[Color("#fff1ae"), Color("#f29335"), Color(0.79, 0.20, 0.055, 0)], true)
	_burst(18, 1.28, 0.12, Vector2(3, 11), Vector3.UP, Vector3.DOWN * 8, null,
		[Color("#9a9991"), Color("#53514b"), Color(0.14, 0.13, 0.12, 0)])
	_light.light_color = Color("#ffb569")
	_light.light_energy = 3.4
	_light.omni_range = 21.0
	add_child(_light)


func _process(delta: float) -> void:
	_elapsed += delta
	_light.light_energy = 3.4 * exp(-8.0 * _elapsed)


func _burst(count: int, lifetime: float, size: float, speed: Vector2, direction: Vector3,
		gravity: Vector3, texture: Texture2D, colors: Array, additive := false) -> void:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.amount = count
	particles.lifetime = lifetime
	particles.explosiveness = 0.97 if lifetime < 1.0 else 0.88
	particles.lifetime_randomness = 0.26
	particles.direction = direction
	particles.spread = 77.0 if additive else 54.0
	particles.gravity = gravity
	particles.initial_velocity_min = speed.x
	particles.initial_velocity_max = speed.y
	particles.angle_min = -180.0
	particles.angle_max = 180.0
	particles.angular_velocity_min = -50.0
	particles.angular_velocity_max = 50.0
	particles.scale_amount_min = 0.47
	particles.scale_amount_max = 1.38
	var growth := Curve.new()
	growth.max_value = 2.5
	growth.add_point(Vector2(0, 0.73))
	growth.add_point(Vector2(0.4, 1.45))
	growth.add_point(Vector2(1, 2.1 if texture else 0.34))
	particles.scale_amount_curve = growth
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray(colors)
	var offsets := PackedFloat32Array()
	for i in range(colors.size()):
		offsets.append(float(i) / (colors.size() - 1))
	ramp.offsets = offsets
	particles.color_ramp = ramp

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	particles.mesh = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
