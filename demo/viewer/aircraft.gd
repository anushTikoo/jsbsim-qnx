extends Node3D

const LAYER := 2
const FlightStream := preload("res://flight_stream.gd")
const Airfield := preload("res://airfield.gd")
const WHEEL_RESTS := [Vector3(0, -1.145, -2.39), Vector3(-1.20, -1.113, 0.48),
	Vector3(1.20, -1.113, 0.48)]
const WHEEL_RADII := [0.171, 0.207, 0.207]
const AIRFRAME_CONTACTS := [Vector3(0, -0.42, -3.27), Vector3(0, -0.45, -0.52),
	Vector3(0, 0.07, 3.80), Vector3(-5.45, 1.04, -0.45), Vector3(5.45, 1.04, -0.45)]
const TREE_CONTACTS := [Vector3(0, 0.14, -3.35), Vector3(0, 0.18, -0.45),
	Vector3(-2.63, 1.01, -0.42), Vector3(2.63, 1.01, -0.42),
	Vector3(-5.45, 1.04, -0.45), Vector3(5.45, 1.04, -0.45), Vector3(0, 0.32, 3.6),
	Vector3(0, 1.70, 3.42)]

const BODY := [
	Vector4(-3.22, 0.17, -0.08, 0.28),
	Vector4(-3.07, 0.33, -0.29, 0.40),
	Vector4(-2.70, 0.42, -0.40, 0.46),
	Vector4(-1.86, 0.48, -0.46, 0.48),
	Vector4(-1.49, 0.52, -0.46, 0.53),
	Vector4(-1.03, 0.56, -0.45, 0.88),
	Vector4(-0.59, 0.58, -0.42, 1.00),
	Vector4(0.15, 0.57, -0.39, 0.99),
	Vector4(0.66, 0.52, -0.35, 0.85),
	Vector4(1.13, 0.45, -0.29, 0.63),
	Vector4(1.60, 0.37, -0.24, 0.46),
	Vector4(2.45, 0.27, -0.14, 0.34),
	Vector4(3.26, 0.15, -0.05, 0.27),
	Vector4(3.70, 0.075, 0.03, 0.21),
	Vector4(3.86, 0.016, 0.09, 0.15),
]
const WING := [
	Vector4(-5.48, -1.04, 0.91, 1.07),
	Vector4(-5.37, -1.19, 1.04, 1.07),
	Vector4(-3.75, -1.34, 1.33, 1.04),
	Vector4(-1.10, -1.47, 1.61, 0.98),
	Vector4(1.10, -1.47, 1.61, 0.98),
	Vector4(3.75, -1.34, 1.33, 1.04),
	Vector4(5.37, -1.19, 1.04, 1.07),
	Vector4(5.48, -1.04, 0.91, 1.07),
]
const STABILIZER := [
	Vector4(-1.65, 2.99, 0.54, 0.27),
	Vector4(-1.53, 2.78, 0.78, 0.27),
	Vector4(0.0, 2.55, 1.20, 0.25),
	Vector4(1.53, 2.78, 0.78, 0.27),
	Vector4(1.65, 2.99, 0.54, 0.27),
]
const FIN := [
	Vector4(0.15, 1.83, 2.04, 0.0),
	Vector4(0.47, 2.18, 1.71, 0.0),
	Vector4(1.13, 2.67, 1.16, 0.0),
	Vector4(1.71, 3.06, 0.70, 0.0),
	Vector4(1.79, 3.24, 0.46, 0.0),
]

var _propeller := Node3D.new()
var _blur: ShaderMaterial
var _propeller_rpm := -1.0
var _wheels: Array[Node3D] = []
var _aileron: Array[Node3D] = []
var _flap: Array[Node3D] = []
var _elevator := Node3D.new()
var _rudder := Node3D.new()

var _ivory := _material("#cbc9b9", 0.43)
var _teal := _material("#37636b", 0.51)
var _gold := _material("#c4934b", 0.48)
var _glass := _material("#394e58", 0.24)
var _rubber := _material("#212625", 0.91)
var _alloy := _material("#a6aaa5", 0.38, 0.28)
var _seam := _material("#354045", 0.69)


func _ready() -> void:
	_make_fuselage()
	_make_wings()
	_make_gear()
	_make_propeller()


func update_surfaces(flight: FlightStream, airfield: Airfield) -> void:
	_aileron[0].rotation.x = -0.31 * flight.ailerons.x
	_aileron[1].rotation.x = -0.31 * flight.ailerons.y
	_flap[0].rotation.x = -0.52 * flight.flaps.x
	_flap[1].rotation.x = -0.52 * flight.flaps.y
	_elevator.rotation.x = -0.41 * flight.elevator
	_rudder.rotation.y = -0.45 * flight.rudder
	for i in range(_wheels.size()):
		var rest: Vector3 = WHEEL_RESTS[i]
		var center := to_global(rest)
		var clearance: float = airfield.ground_height(center) + WHEEL_RADII[i] - center.y
		if (flight.wheels_on_ground & (1 << i)) != 0:
			rest += global_basis.inverse() * (Vector3.UP * clampf(clearance, -0.20, 0.38))
		_wheels[i].position = rest


func update_propeller(rpm: float, delta: float) -> void:
	if not is_equal_approx(_propeller_rpm, rpm):
		_propeller_rpm = rpm
		_propeller.visible = rpm < 850.0
		_blur.set_shader_parameter("rpm", rpm)
	_propeller.rotate_z(deg_to_rad(6.0 * rpm) * delta)


func _make_fuselage() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://aircraft_paint.gdshader")
	var surface := _surface()
	for i in range(BODY.size() - 1):
		for j in range(40):
			var a := TAU * j / 40.0
			var b := TAU * (j + 1) / 40.0
			_quad(surface, _body_point(BODY[i], a), _body_point(BODY[i], b),
				_body_point(BODY[i + 1], a), _body_point(BODY[i + 1], b))
	_finish(surface, paint)
	for side in [-1.0, 1.0]:
		var windshield_angle := Vector2(36, 87) if side > 0 else Vector2(93, 144)
		_window(-1.49, -0.67, windshield_angle)
		var door_angle := Vector2(10, 47) if side > 0 else Vector2(133, 170)
		_window(-0.57, 0.30, door_angle)
		var rear_angle := Vector2(12, 44) if side > 0 else Vector2(136, 168)
		_window(0.38, 0.96, rear_angle)
		_box(Vector3(side * 0.573, 0.31, 0.14), Vector3(0.022, 0.03, 0.13), _alloy)
		_ellipsoid(Vector3(side * 0.159, 0.166, -3.219), Vector3(0.204, 0.116, 0.056), _rubber)
		_beam(Vector3(side * 0.49, -0.21, 0.12), Vector3(side * 2.88, 0.98, -0.54),
			Vector2(0.089, 0.13), _ivory)
		_ellipsoid(Vector3(side * 0.49, -0.21, 0.12), Vector3(0.17, 0.14, 0.28), _ivory)
		_door_detail(side)
	_beam(Vector3(0.11, 0.96, 0.31), Vector3(0.14, 1.30, 0.49),
		Vector2(0.018, 0.019), _alloy)
	_beam(Vector3(-0.22, 0.95, 0.48), Vector3(-0.28, 1.02, 1.29),
		Vector2(0.013, 0.014), _seam)


func _door_detail(side: float) -> void:
	var seam := _surface()
	for z in [-0.61, 0.34]:
		var a := deg_to_rad(-41.0 if side > 0 else 126.0)
		var b := deg_to_rad(54.0 if side > 0 else 221.0)
		for i in range(18):
			var start := lerpf(a, b, i / 18.0)
			var finish := lerpf(a, b, (i + 1) / 18.0)
			_quad(seam, _body_point(_body_section(z - 0.006), start, 0.013),
				_body_point(_body_section(z - 0.006), finish, 0.013),
				_body_point(_body_section(z + 0.006), start, 0.013),
				_body_point(_body_section(z + 0.006), finish, 0.013))
	var trim := _seam.duplicate() as StandardMaterial3D
	trim.cull_mode = BaseMaterial3D.CULL_DISABLED
	_finish(seam, trim)
	var id := Label3D.new()
	id.text = "N208QX"
	id.font_size = 72
	id.outline_size = 0
	id.pixel_size = 0.004
	id.modulate = Color("#274650")
	id.position = Vector3(side * 0.355, 0.24, 1.60)
	id.rotation.y = side * (PI / 2.0 - 0.11)
	id.layers = LAYER
	add_child(id)


func _window(from: float, to: float, angles: Vector2) -> void:
	var surface := _surface()
	for i in range(12):
		var z1 := lerpf(from, to, i / 12.0)
		var z2 := lerpf(from, to, (i + 1) / 12.0)
		var first := _body_section(z1)
		var second := _body_section(z2)
		for j in range(10):
			var a := deg_to_rad(lerpf(angles.x, angles.y, j / 10.0))
			var b := deg_to_rad(lerpf(angles.x, angles.y, (j + 1) / 10.0))
			_quad(surface, _body_point(first, a, 0.010), _body_point(first, b, 0.010),
				_body_point(second, a, 0.010), _body_point(second, b, 0.010))
	_finish(surface, _glass)


func _body_section(z: float) -> Vector4:
	for i in range(1, BODY.size()):
		var next: Vector4 = BODY[i]
		if next.x >= z:
			var previous: Vector4 = BODY[i - 1]
			return previous.lerp(next, inverse_lerp(previous.x, next.x, z))
	return BODY.back()


func _body_point(section: Vector4, angle: float, offset := 0.0) -> Vector3:
	var height := (section.w - section.z) * 0.5
	return Vector3(cos(angle) * (section.y + offset),
		section.z + height + sin(angle) * (height + offset), section.x)


func _make_wings() -> void:
	_split_foil(WING, 0.09, false, [_teal, _ivory, _ivory, _ivory, _ivory, _ivory, _teal],
		[Vector2(-5.34, -2.98), Vector2(-2.93, -0.69), Vector2(0.69, 2.93), Vector2(2.98, 5.34)],
		[_new_hinge(_aileron), _new_hinge(_flap), _new_hinge(_flap), _new_hinge(_aileron)], 0.77)
	_split_foil(STABILIZER, 0.081, false, [_teal, _ivory, _ivory, _teal],
		[Vector2(-1.56, 1.56)], [_elevator], 0.64)
	_split_foil(FIN, 0.081, true, [_ivory, _ivory, _teal, _teal],
		[Vector2(0.33, 1.70)], [_rudder], 0.65)
	for side in [-1.0, 1.0]:
		for x in [0.95, 2.83, 5.28]:
			var z := lerpf(-0.15, -0.37, inverse_lerp(0.95, 5.28, x))
			_beam(Vector3(side * x, 1.005, z), Vector3(side * x, 0.989, z + 0.21),
				Vector2(0.012, 0.014), _seam)
		var lamp := _material("#ac382c" if side < 0.0 else "#3f8758", 0.35)
		_ellipsoid(Vector3(side * 5.41, 1.08, -1.0), Vector3(0.17, 0.077, 0.22), lamp)
	_ellipsoid(Vector3(0.0, 1.76, 3.54), Vector3(0.087, 0.10, 0.11),
		_material("#bb493e", 0.37))
	_ellipsoid(Vector3(0.0, 0.19, 3.87), Vector3(0.061, 0.07, 0.066), _ivory)


func _new_hinge(parts: Array[Node3D]) -> Node3D:
	var hinge := Node3D.new()
	parts.append(hinge)
	return hinge


func _split_foil(sections: Array, thickness: float, vertical: bool, paints: Array,
		spans: Array, hinges: Array, fraction: float) -> void:
	var front: Array[Vector4] = []
	for section: Vector4 in sections:
		front.append(Vector4(section.x, section.y, section.z * fraction, section.w))
	_airfoil(front, thickness / fraction, vertical, paints)
	for i in range(spans.size()):
		var span: Vector2 = spans[i]
		var start := _foil_section(sections, span.x)
		var end := _foil_section(sections, span.y)
		var hinge: Node3D = hinges[i]
		add_child(hinge)
		var z := ((start.y + end.y) + (start.z + end.z) * fraction) * 0.5
		hinge.position = Vector3(0, (start.w + end.w) * 0.5, z)
		if vertical:
			hinge.position.y = (start.x + end.x) * 0.5
		var panel: Array[Vector4] = []
		for section: Vector4 in [start, _foil_section(sections, (span.x + span.y) * 0.5), end]:
			panel.append(Vector4(section.x, section.y + section.z * fraction + 0.014,
				section.z * (1.0 - fraction) - 0.014, section.w))
		_airfoil(panel, 0.075, vertical, [_ivory, _ivory], hinge)


func _foil_section(sections: Array, at: float) -> Vector4:
	for i in range(1, sections.size()):
		var start: Vector4 = sections[i - 1]
		var finish: Vector4 = sections[i]
		if at <= finish.x:
			return start.lerp(finish, inverse_lerp(start.x, finish.x, at))
	return sections.back()


func _airfoil(sections: Array, thickness: float, vertical: bool, paints: Array,
		hinge: Node3D = null) -> void:
	var palette := [_ivory, _teal]
	for paint in palette:
		if not paints.has(paint):
			continue
		var surface := _surface()
		for i in range(sections.size() - 1):
			if paints[i] != paint:
				continue
			for j in range(24):
				var angle := TAU * j / 24.0
				var next := TAU * (j + 1) / 24.0
				var a := _foil_point(sections[i], angle, thickness, vertical)
				var b := _foil_point(sections[i], next, thickness, vertical)
				var c := _foil_point(sections[i + 1], angle, thickness, vertical)
				var d := _foil_point(sections[i + 1], next, thickness, vertical)
				if vertical:
					_quad(surface, b, a, d, c)
				else:
					_quad(surface, a, b, c, d)
				if i == 0:
					_foil_cap(surface, sections[i], a, b, vertical, true)
				if i == sections.size() - 2:
					_foil_cap(surface, sections[i + 1], c, d, vertical, false)
		var part := _finish(surface, paint)
		if hinge:
			part.reparent(hinge, false)
			part.position = -hinge.position


func _foil_cap(surface: SurfaceTool, section: Vector4, a: Vector3, b: Vector3,
		vertical: bool, first_side: bool) -> void:
	var center := (a + b) * 0.5
	center.z = section.y + section.z * 0.5
	if vertical:
		center.x = 0.0
	else:
		center.y = section.w
	surface.add_vertex(center)
	if first_side != vertical:
		surface.add_vertex(a)
		surface.add_vertex(b)
	else:
		surface.add_vertex(b)
		surface.add_vertex(a)


func _foil_point(section: Vector4, angle: float, thickness: float, vertical: bool) -> Vector3:
	var chord := (1.0 - cos(angle)) * 0.5
	var y := sin(angle) * section.z * thickness * (1.0 - chord * 0.65)
	var z := section.y + chord * section.z
	return Vector3(y, section.x, z) if vertical else Vector3(section.x, section.w + y, z)


func _make_gear() -> void:
	var nose_wheel: Vector3 = WHEEL_RESTS[0]
	_beam(Vector3(0, -0.36, -2.27), Vector3(0, -0.85, -2.40), Vector2(0.085, 0.095), _ivory)
	_beam(Vector3(0, -0.81, -2.40), nose_wheel, Vector2(0.051, 0.051), _alloy)
	_wheel(nose_wheel, WHEEL_RADII[0], 0.128)
	for side in [-1.0, 1.0]:
		var wheel: Vector3 = WHEEL_RESTS[1] if side < 0.0 else WHEEL_RESTS[2]
		_beam(Vector3(side * 0.29, -0.35, 0.31), wheel,
			Vector2(0.105, 0.15), _ivory)
		_wheel(wheel, WHEEL_RADII[1], 0.151)


func _wheel(at: Vector3, radius: float, width: float) -> void:
	var wheel := Node3D.new()
	add_child(wheel)
	wheel.position = at
	_wheels.append(wheel)
	var tire := TorusMesh.new()
	tire.inner_radius = radius - width * 0.77
	tire.outer_radius = radius
	tire.rings = 32
	tire.ring_segments = 14
	var tread := _mesh(tire, Vector3.ZERO, _rubber)
	tread.reparent(wheel, false)
	tread.rotate_z(PI / 2.0)
	for side in [-1.0, 1.0]:
		var rim := _cylinder(Vector3(side * width * 0.35, 0, 0), radius * 0.61, radius * 0.61,
			width * 0.74, _alloy)
		rim.reparent(wheel, false)
		rim.rotate_z(PI / 2.0)
		var hub := _cylinder(Vector3(side * width * 0.65, 0, 0), radius * 0.31, radius * 0.31, 0.025, _seam)
		hub.reparent(wheel, false)
		hub.rotate_z(PI / 2.0)


func _make_propeller() -> void:
	var center := Vector3(0, 0.13, -3.285)
	add_child(_propeller)
	_propeller.position = center
	for side in [-1.0, 1.0]:
		_ellipsoid(Vector3(0.025 * side, 0.52 * side, 0), Vector3(0.127, 1.02, 0.039),
			_rubber).reparent(_propeller, false)
		_ellipsoid(Vector3(0.025 * side, 0.963 * side, 0), Vector3(0.095, 0.16, 0.040),
			_gold).reparent(_propeller, false)
	_cylinder(center + Vector3(0, 0, -0.087), 0.046, 0.16, 0.27, _alloy).rotation.x = -PI / 2.0
	_blur = ShaderMaterial.new()
	_blur.shader = preload("res://propeller.gdshader")
	var disk := QuadMesh.new()
	disk.size = Vector2(2.08, 2.08)
	_mesh(disk, center + Vector3(0, 0, 0.024), _blur).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, c, b, b, c, d]:
		surface.add_vertex(vertex)


func _finish(surface: SurfaceTool, material: Material) -> MeshInstance3D:
	surface.generate_normals()
	return _mesh(surface.commit(), Vector3.ZERO, material)


func _cylinder(at: Vector3, top: float, bottom: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 20
	return _mesh(mesh, at, material)


func _beam(from: Vector3, to: Vector3, section: Vector2, material: Material) -> void:
	var direction := to - from
	var beam := _box((to + from) * 0.5, Vector3(section.x, direction.length(), section.y), material)
	beam.quaternion = Quaternion(Vector3.UP, direction.normalized())


func _ellipsoid(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 18
	mesh.rings = 8
	var part := _mesh(mesh, at, material)
	part.scale = size
	return part


func _box(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(mesh, at, material)


func _mesh(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.layers = LAYER
	instance.position = at
	instance.material_override = material
	add_child(instance)
	return instance


func _material(hex: String, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = Color(hex)
	result.roughness = roughness
	result.metallic = metallic
	return result
