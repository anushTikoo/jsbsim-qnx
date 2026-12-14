extends SceneTree

const Aircraft := preload("res://aircraft.gd")


func _initialize() -> void:
	_export.call_deferred()


func _export() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Provide an absolute output path ending in .glb after --.")
		quit(2)
		return

	var aircraft := Aircraft.new()
	aircraft.name = "C172_N208QX"
	root.add_child(aircraft)
	for child in aircraft.get_children():
		if child is Label3D:
			var lettering := TextMesh.new()
			lettering.font = ThemeDB.fallback_font
			lettering.font_size = child.font_size
			lettering.pixel_size = child.pixel_size
			lettering.text = child.text
			var id := MeshInstance3D.new()
			id.mesh = lettering
			var ink := StandardMaterial3D.new()
			ink.albedo_color = child.modulate
			id.material_override = ink
			id.transform = child.transform
			aircraft.add_child(id)
			child.free()
		elif child is MeshInstance3D and child.material_override is ShaderMaterial:
			if child.mesh is QuadMesh:
				child.free()
			else:
				_bake_paint(child, aircraft)

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_scene(aircraft, state)
	if result == OK:
		result = document.write_to_filesystem(state, args[0])
	if result != OK:
		printerr("GLB export failed with Godot error ", result)
	quit(0 if result == OK else 1)


func _bake_paint(body: MeshInstance3D, aircraft: Node3D) -> void:
	var paint := Image.create_empty(1024, 256, false, Image.FORMAT_RGB8)
	var ivory := Color(0.73, 0.71, 0.64).linear_to_srgb()
	var teal := Color(0.06, 0.24, 0.27).linear_to_srgb()
	var gold := Color(0.61, 0.40, 0.16).linear_to_srgb()
	for x in paint.get_width():
		var z := lerpf(-3.24, 3.88, float(x) / 1023.0)
		var section: Vector4 = aircraft._body_section(z)
		var sweep := 0.04 + 0.10 * smoothstep(0.2, 3.7, z) - 0.14 * smoothstep(-2.85, -0.80, z)
		for pixel_y in paint.get_height():
			var y := lerpf(1.02, -0.48, float(pixel_y) / 255.0)
			var offset := y - sweep
			var band := smoothstep(-0.136, -0.124, offset) * (1.0 - smoothstep(-0.006, 0.006, offset))
			var stripe := 1.0 - smoothstep(0.008, 0.013, absf(offset + 0.158))
			var cowling := smoothstep(-0.018, 0.018, y - 0.16) * (1.0 - smoothstep(-1.48, -1.25, z))
			var cross_section := clampf(inverse_lerp(section.z, section.w, y), 0.0, 1.0)
			var side := section.y * sqrt(1.0 - pow(2.0 * cross_section - 1.0, 2.0))
			var vent := smoothstep(0.20, 0.26, side) * smoothstep(-0.22, -0.17, y)
			vent *= (1.0 - smoothstep(-0.13, -0.08, y)) * smoothstep(-2.16, -1.97, z)
			vent *= (1.0 - smoothstep(-1.66, -1.52, z)) * (1.0 - smoothstep(0.22, 0.5, fposmod((z + 2.1) * 21.0, 1.0)))
			paint.set_pixel(x, pixel_y, ivory.lerp(teal, maxf(band, cowling)).lerp(gold, stripe).darkened(vent * 0.38))

	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv := PackedVector2Array()
	for point in points:
		uv.append(Vector2(inverse_lerp(-3.24, 3.88, point.z), inverse_lerp(1.02, -0.48, point.y)))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	body.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(paint)
	material.roughness = 0.37
	body.material_override = material
