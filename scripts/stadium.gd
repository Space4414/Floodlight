extends Node3D
## Stadium built from simple shapes, light enough for old phones.
## The camera-side touchline stays low so it never blocks the view.


func _ready() -> void:
	_box(Vector3(500, 0.2, 500), Vector3(0, -0.7, 0), Color(0.24, 0.26, 0.29))
	_stand(Vector3(43, 0, 0), 144.0, PI / 2.0)
	_stand(Vector3(0, 0, 67), 84.0, 0.0)
	_stand(Vector3(0, 0, -67), 84.0, PI)
	var colors := [Color(0.8, 0.1, 0.15), Color(0.1, 0.3, 0.75), Color(0.9, 0.75, 0.1), Color(0.9, 0.9, 0.9)]
	for i in 16:
		_box(Vector3(0.3, 0.9, 6.0), Vector3(41.0, 0.45, -52.0 + i * 6.9), colors[i % 4])
	for x in [-60.0, 63.0]:
		for z in [-78.0, 78.0]:
			_box(Vector3(0.8, 26, 0.8), Vector3(x, 13, z), Color(0.6, 0.62, 0.66))
			_box(Vector3(6, 3, 1.0), Vector3(x, 27, z), Color(1.0, 0.98, 0.85), true)


# A stand faces the pitch; +Z of the holder points away from it.
func _stand(origin: Vector3, length: float, turn: float) -> void:
	var holder := Node3D.new()
	holder.position = origin
	holder.rotation.y = turn
	add_child(holder)
	var seats := MultiMesh.new()
	seats.transform_format = MultiMesh.TRANSFORM_3D
	seats.use_colors = true
	var head := BoxMesh.new()
	head.size = Vector3(0.7, 0.9, 0.5)
	seats.mesh = head
	var per_row := int(length / 1.2)
	seats.instance_count = per_row * 10
	var colors := [Color(0.85, 0.15, 0.15), Color(0.15, 0.35, 0.85), Color(0.95, 0.95, 0.95), Color(0.95, 0.8, 0.2), Color(0.2, 0.2, 0.22)]
	var random := RandomNumberGenerator.new()
	random.seed = int(length + turn * 100.0)
	for row in 10:
		_box(Vector3(length, 1.0 + row, 1.6), Vector3(0, row * 0.5, row * 1.6), Color(0.42, 0.44, 0.48), false, holder)
		for i in per_row:
			var at := Vector3(-length * 0.5 + 0.6 + i * 1.2, row + 1.45, row * 1.6)
			seats.set_instance_transform(row * per_row + i, Transform3D(Basis(), at))
			seats.set_instance_color(row * per_row + i, colors[random.randi() % colors.size()])
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = seats
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	crowd.material_override = material
	holder.add_child(crowd)
	_box(Vector3(length, 6.0, 0.6), Vector3(0, 11.0, 16.5), Color(0.14, 0.17, 0.24), false, holder)


func _box(size: Vector3, at: Vector3, color: Color, glow := false, parent: Node3D = self) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
