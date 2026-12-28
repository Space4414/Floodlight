extends Node3D
## Stadium built for old phones: everything is unlit, and each crowd is one
## textured slope instead of thousands of seat boxes.
## The camera-side touchline stays low so it never blocks the view.

var _crowd: StandardMaterial3D


func _ready() -> void:
	_crowd = _make_crowd()
	_box(Vector3(260, 0.2, 260), Vector3(0, -0.7, 0), Color(0.19, 0.21, 0.23))
	_stand(Vector3(43, 0, 0), 144.0, PI / 2.0)
	_stand(Vector3(0, 0, 67), 84.0, 0.0)
	_stand(Vector3(0, 0, -67), 84.0, PI)
	var colors := [Color(0.7, 0.1, 0.14), Color(0.1, 0.27, 0.65), Color(0.8, 0.66, 0.1), Color(0.8, 0.8, 0.8)]
	for i in 16:
		_box(Vector3(0.3, 0.9, 6.0), Vector3(41.0, 0.45, -52.0 + i * 6.9), colors[i % 4])
	for x in [-60.0, 63.0]:
		for z in [-78.0, 78.0]:
			_box(Vector3(0.8, 26, 0.8), Vector3(x, 13, z), Color(0.45, 0.47, 0.5))
			_box(Vector3(6, 3, 1.0), Vector3(x, 27, z), Color(1.0, 0.98, 0.85))


# A small generated picture of seated fans, shared by all stands.
func _make_crowd() -> StandardMaterial3D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	image.fill(Color(0.3, 0.32, 0.36))
	var colors := [Color(0.72, 0.13, 0.13), Color(0.13, 0.3, 0.7), Color(0.8, 0.8, 0.8), Color(0.8, 0.67, 0.17), Color(0.16, 0.16, 0.18)]
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for row in 10:
		for seat in 25:
			image.fill_rect(Rect2i(seat * 5 + 1, row * 12 + 2, 3, 7), colors[random.randi() % colors.size()])
	image.generate_mipmaps()
	var material := _flat_material(Color.WHITE)
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


# A stand faces the pitch; +Z of the holder points away from it.
func _stand(origin: Vector3, length: float, turn: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var repeat := length / 30.0
	var corners := [Vector3(-length * 0.5, 0.8, 0), Vector3(length * 0.5, 0.8, 0), Vector3(length * 0.5, 10.5, 16), Vector3(-length * 0.5, 10.5, 16)]
	var uvs := [Vector2(0, 1), Vector2(repeat, 1), Vector2(repeat, 0), Vector2(0, 0)]
	for i in [0, 2, 1, 0, 3, 2]:
		st.set_uv(uvs[i])
		st.add_vertex(corners[i])
	var slope := MeshInstance3D.new()
	slope.mesh = st.commit()
	slope.material_override = _crowd
	slope.position = origin
	slope.rotation.y = turn
	add_child(slope)
	var away := Basis(Vector3.UP, turn)
	_box(Vector3(length, 6.0, 0.6), origin + away * Vector3(0, 12.0, 16.5), Color(0.11, 0.13, 0.19), turn)


func _box(size: Vector3, at: Vector3, color: Color, turn := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _flat_material(color)
	instance.position = at
	instance.rotation.y = turn
	add_child(instance)
