extends Node3D

const FlightPanel := preload("res://cockpit_panel.gd")
const FlightStream := preload("res://flight_stream.gd")
const LAYER := 4
const EYE := Vector3(-0.28, 0.84, 0.36)
const VIEW_PITCH := deg_to_rad(-8.0)
const DASH_DROP := 0.15
const PANEL_FRAME_MS := 50

var _display := SubViewport.new()
var _panel := FlightPanel.new()
var _yoke := Node3D.new()
var _propeller_blur: ShaderMaterial
var _next_panel_frame := 0


func _ready() -> void:
	position = EYE
	_make_windshield()
	_make_dashboard()
	_make_yoke()


func activate(active: bool) -> void:
	visible = active
	if active:
		_refresh_panel()
	else:
		_display.render_target_update_mode = SubViewport.UPDATE_DISABLED


func update_flight(flight: FlightStream) -> void:
	_panel.read_flight(flight)
	if visible:
		_propeller_blur.set_shader_parameter("rpm", flight.propeller_rpm)
	if visible and (flight.packet_count == 0 or Time.get_ticks_msec() >= _next_panel_frame):
		_refresh_panel()


func update_controls(elevator: float, aileron: float) -> void:
	_yoke.position.z = -0.66 - elevator * 0.10
	_yoke.rotation.z = -aileron * 1.6


func _refresh_panel() -> void:
	_next_panel_frame = Time.get_ticks_msec() + PANEL_FRAME_MS
	_panel.queue_redraw()
	_display.render_target_update_mode = SubViewport.UPDATE_ONCE


func _make_windshield() -> void:
	var trim := _material("#454a44", 0.78)
	var liner := _material("#9b8e78", 0.89)
	var rubber := _material("#242c2b", 0.90)

	var sill_left := Vector3(-0.67, -0.18 - DASH_DROP, -1.03)
	var sill_right := Vector3(0.90, -0.18 - DASH_DROP, -1.03)
	var roof_left := Vector3(-0.56, 0.24, -0.61)
	var roof_right := Vector3(0.68, 0.24, -0.61)
	for side in [[sill_left, roof_left], [sill_right, roof_right]]:
		_round_beam(side[0], side[1], Vector2(0.084, 0.098), liner)
		_round_beam(side[0] + Vector3(0, 0, -0.048), side[1] + Vector3(0, 0, -0.048),
			Vector2(0.109, 0.039), trim)
		_round_beam(side[0] + Vector3(0.027, -0.005, 0.024), side[1] + Vector3(0.027, -0.005, 0.024),
			Vector2(0.019, 0.020), rubber)
	_beam(roof_left, roof_right, Vector2(0.076, 0.14), trim)
	_box(Vector3(0.18, 0.305, -0.41), Vector3(1.68, 0.13, 0.56), liner)
	_beam(sill_left, sill_right, Vector2(0.062, 0.076), rubber)

	_make_cowling()
	_propeller_blur = ShaderMaterial.new()
	_propeller_blur.shader = preload("res://propeller.gdshader")
	_propeller_blur.set_shader_parameter("opacity", 0.28)
	var disk := QuadMesh.new()
	disk.size = Vector2(1.98, 1.98)
	_mount(disk, Vector3(0.28, -0.25 - DASH_DROP, -3.28), _propeller_blur)


func _make_cowling() -> void:
	var sections := [
		Vector4(-1.04, 0.51, -0.19, 0.095),
		Vector4(-1.56, 0.47, -0.20, 0.13),
		Vector4(-2.48, 0.38, -0.23, 0.10),
		Vector4(-3.09, 0.24, -0.27, 0.065),
		Vector4(-3.26, 0.16, -0.29, 0.025),
	]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sections.size() - 1):
		for j in range(32):
			var a := _cowling_vertex(sections[i], j)
			var b := _cowling_vertex(sections[i], j + 1)
			var c := _cowling_vertex(sections[i + 1], j)
			var d := _cowling_vertex(sections[i + 1], j + 1)
			var paint := Color("#345560") if j >= 13 and j < 19 else Color("#aa9f8b")
			for vertex in [a, c, b, b, c, d]:
				surface.set_color(paint)
				surface.add_vertex(vertex)
	surface.generate_normals()
	var material := _material("#ffffff", 0.49)
	material.vertex_color_use_as_albedo = true
	_mount(surface.commit(), Vector3(0.28, -DASH_DROP - 0.03, 0), material)
	var seams := _material("#716e64", 0.67)
	for index in [10, 22]:
		for i in range(sections.size() - 1):
			var a := _cowling_vertex(sections[i], index) + Vector3(0.28, -DASH_DROP - 0.029, 0)
			var b := _cowling_vertex(sections[i + 1], index) + Vector3(0.28, -DASH_DROP - 0.029, 0)
			_round_beam(a, b, Vector2(0.007, 0.007), seams)


func _cowling_vertex(section: Vector4, index: int) -> Vector3:
	var angle := lerpf(-PI / 2.0, PI / 2.0, index / 32.0)
	return Vector3(sin(angle) * section.y, section.z + cos(angle) * section.w, section.x)


func _make_dashboard() -> void:
	var vinyl := _material("#353a39", 0.77)
	var body := _material("#383c39", 0.87)
	_make_glare_pad(vinyl)
	_box(Vector3(0.07, -0.350 - DASH_DROP, -0.936), Vector3(2.45, 0.40, 0.05), body)

	_display.size = FlightPanel.RESOLUTION
	_display.disable_3d = true
	_display.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_display)
	_display.add_child(_panel)
	var face := QuadMesh.new()
	face.size = Vector2(1.72, 0.316)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_texture = _display.get_texture()
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_mount(face, Vector3(0.07, -0.314 - DASH_DROP, -0.907), paint)


func _make_glare_pad(material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(22):
		var x := lerpf(-0.83, 1.02, i / 22.0)
		var next := lerpf(-0.83, 1.02, (i + 1) / 22.0)
		for j in range(14):
			var a := TAU * j / 14.0
			var b := TAU * (j + 1) / 14.0
			for vertex in [_pad_point(x, a), _pad_point(x, b), _pad_point(next, a),
					_pad_point(x, b), _pad_point(next, b), _pad_point(next, a)]:
				surface.add_vertex(vertex)
	surface.generate_normals()
	_mount(surface.commit(), Vector3.ZERO, material)


func _pad_point(x: float, angle: float) -> Vector3:
	var edge := smoothstep(0.68, 0.91, absf(x - 0.08))
	var y := -0.133 - DASH_DROP - 0.027 * edge
	var z := -0.958 - 0.064 * edge
	return Vector3(x, y + sin(angle) * 0.024, z + cos(angle) * 0.089)


func _make_yoke() -> void:
	var dark := _material("#222629", 0.87)
	var cap := _material("#535756", 0.76)
	add_child(_yoke)
	_yoke.position = Vector3(-0.25, -0.505, -0.66)
	_box(Vector3(0, 0.005, -0.025), Vector3(0.121, 0.071, 0.064), dark, _yoke)
	_box(Vector3(0, 0.008, 0.009), Vector3(0.075, 0.035, 0.008), cap, _yoke)
	for side in [-1.0, 1.0]:
		_round_beam(Vector3(side * 0.04, 0.00, -0.029), Vector3(side * 0.107, 0.017, -0.017),
			Vector2(0.038, 0.037), dark, _yoke)
		_round_beam(Vector3(side * 0.107, 0.015, -0.017), Vector3(side * 0.121, 0.069, -0.023),
			Vector2(0.039, 0.039), dark, _yoke)


func _beam(from: Vector3, to: Vector3, section: Vector2, material: Material) -> void:
	var direction := to - from
	var beam := _box((from + to) * 0.5, Vector3(section.x, direction.length(), section.y), material)
	beam.quaternion = Quaternion(Vector3.UP, direction.normalized())


func _round_beam(from: Vector3, to: Vector3, section: Vector2, material: Material,
		parent: Node3D = null) -> void:
	var direction := to - from
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = direction.length()
	mesh.radial_segments = 12
	var beam := _mount(mesh, (from + to) * 0.5, material, parent)
	beam.quaternion = Quaternion(Vector3.UP, direction.normalized())
	beam.scale = Vector3(section.x, 1.0, section.y)


func _box(at: Vector3, dimensions: Vector3, material: Material,
		parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	return _mount(mesh, at, material, parent)


func _mount(mesh: Mesh, at: Vector3, material: Material,
		parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.layers = LAYER
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override = material
	if parent:
		parent.add_child(part)
	else:
		add_child(part)
	return part


func _material(hex: String, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(hex)
	material.roughness = roughness
	return material
