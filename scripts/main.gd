extends Node3D
## First playable-world foundation: a regulation-sized pitch, two placeholder teams,
## a physics-driven ball, and an elevated broadcast-style camera.
## Player movement and match rules will be added in later milestones.

const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const FIELD_HALF_LENGTH := FIELD_LENGTH * 0.5
const FIELD_HALF_WIDTH := FIELD_WIDTH * 0.5
const LINE_THICKNESS := 0.12
const PLAYER_HEIGHT := 1.8
const PLAYER_RADIUS := 0.34

var ball: RigidBody3D


func _ready() -> void:
	_create_world_environment()
	_create_pitch()
	_create_pitch_markings()
	_create_goals()
	_create_teams()
	_create_ball()
	_create_camera()
	_create_lighting()


func _create_world_environment() -> void:
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.055, 0.045)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.78, 0.72)
	environment.ambient_light_energy = 0.8
	world_environment.environment = environment
	add_child(world_environment)


func _create_pitch() -> void:
	var grass_material := _make_material(Color(0.12, 0.36, 0.16))
	var ground := StaticBody3D.new()
	ground.name = "Pitch"
	add_child(ground)

	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(FIELD_WIDTH, 0.5, FIELD_LENGTH)
	var ground_visual := MeshInstance3D.new()
	ground_visual.name = "Grass"
	ground_visual.mesh = ground_mesh
	ground_visual.material_override = grass_material
	ground_visual.position.y = -0.25
	ground.add_child(ground_visual)

	var ground_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = ground_mesh.size
	ground_shape.shape = box_shape
	ground_shape.position.y = -0.25
	ground.add_child(ground_shape)


func _create_pitch_markings() -> void:
	var white := _make_material(Color(0.9, 0.94, 0.88))
	_add_line("TouchlineNorth", Vector3(0, 0.012, -FIELD_HALF_LENGTH), Vector3(FIELD_WIDTH, 0.012, LINE_THICKNESS), white)
	_add_line("TouchlineSouth", Vector3(0, 0.012, FIELD_HALF_LENGTH), Vector3(FIELD_WIDTH, 0.012, LINE_THICKNESS), white)
	_add_line("GoalLineWest", Vector3(-FIELD_HALF_WIDTH, 0.012, 0), Vector3(LINE_THICKNESS, 0.012, FIELD_LENGTH), white)
	_add_line("GoalLineEast", Vector3(FIELD_HALF_WIDTH, 0.012, 0), Vector3(LINE_THICKNESS, 0.012, FIELD_LENGTH), white)
	_add_line("HalfwayLine", Vector3(0, 0.014, 0), Vector3(FIELD_WIDTH, 0.012, LINE_THICKNESS), white)

	var center_circle_radius := 9.15
	var segment_count := 48
	for index in range(segment_count):
		var angle := TAU * float(index) / float(segment_count)
		var next_angle := TAU * float(index + 1) / float(segment_count)
		var midpoint_angle := (angle + next_angle) * 0.5
		var segment_length := 2.0 * center_circle_radius * sin(PI / float(segment_count))
		var segment := _make_box(
			self,
			"CenterCircleSegment",
			Vector3(segment_length, 0.012, LINE_THICKNESS),
			Vector3(center_circle_radius * cos(midpoint_angle), 0.014, center_circle_radius * sin(midpoint_angle)),
			white
		)
		segment.rotation.y = -midpoint_angle - PI / 2.0


func _create_goals() -> void:
	var goal_material := _make_material(Color(0.88, 0.9, 0.88))
	var goal_width := 7.32
	var goal_height := 2.44
	var post_size := 0.18
	for side in [-1.0, 1.0]:
		var z_position: float = float(side) * (FIELD_HALF_LENGTH + 0.12)
		_make_box(self, "GoalLeftPost", Vector3(post_size, goal_height, post_size), Vector3(-goal_width * 0.5, goal_height * 0.5, z_position), goal_material)
		_make_box(self, "GoalRightPost", Vector3(post_size, goal_height, post_size), Vector3(goal_width * 0.5, goal_height * 0.5, z_position), goal_material)
		_make_box(self, "GoalCrossbar", Vector3(goal_width + post_size, post_size, post_size), Vector3(0, goal_height, z_position), goal_material)


func _create_teams() -> void:
	var home_material := _make_material(Color(0.72, 0.12, 0.12))
	var away_material := _make_material(Color(0.12, 0.28, 0.78))

	var home_positions: Array[Vector2] = [
		Vector2(0, -49),
		Vector2(-25, -34), Vector2(-9, -36), Vector2(9, -36), Vector2(25, -34),
		Vector2(-19, -15), Vector2(0, -19), Vector2(19, -15),
		Vector2(-20, -4), Vector2(0, -7), Vector2(20, -4)
	]
	var away_positions: Array[Vector2] = [
		Vector2(0, 49),
		Vector2(-25, 34), Vector2(-9, 36), Vector2(9, 36), Vector2(25, 34),
		Vector2(-19, 15), Vector2(0, 19), Vector2(19, 15),
		Vector2(-20, 4), Vector2(0, 7), Vector2(20, 4)
	]

	_create_team("HomeTeam", home_positions, home_material)
	_create_team("AwayTeam", away_positions, away_material)


func _create_team(team_name: String, positions: Array[Vector2], material: Material) -> void:
	var team := Node3D.new()
	team.name = team_name
	add_child(team)

	for index in range(positions.size()):
		var player := _make_capsule(
			team,
			"Player_%02d" % (index + 1),
			PLAYER_RADIUS,
			PLAYER_HEIGHT,
			Vector3(positions[index].x, PLAYER_HEIGHT * 0.5, positions[index].y),
			material
		)
		player.set_meta("shirt_number", index + 1)
		player.set_meta("role", "goalkeeper" if index == 0 else "outfield")


func _create_ball() -> void:
	ball = RigidBody3D.new()
	ball.name = "MatchBall"
	ball.mass = 0.43
	ball.position = Vector3(0, 0.45, 0)
	ball.linear_damp = 0.12
	ball.angular_damp = 0.08
	ball.continuous_cd = true
	var ball_physics := PhysicsMaterial.new()
	ball_physics.friction = 0.38
	ball_physics.bounce = 0.24
	ball.physics_material_override = ball_physics
	add_child(ball)

	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.11
	ball_mesh.height = 0.22
	var ball_visual := MeshInstance3D.new()
	ball_visual.name = "Visual"
	ball_visual.mesh = ball_mesh
	ball_visual.material_override = _make_material(Color(0.92, 0.92, 0.86))
	ball.add_child(ball_visual)

	var ball_shape := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.11
	ball_shape.shape = sphere_shape
	ball.add_child(ball_shape)


func _create_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "BroadcastCamera"
	camera.position = Vector3(0, 72, 62)
	camera.fov = 48.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)


func _create_lighting() -> void:
	var sunlight := DirectionalLight3D.new()
	sunlight.name = "Sunlight"
	sunlight.rotation_degrees = Vector3(-55, -25, 0)
	sunlight.light_energy = 1.1
	sunlight.shadow_enabled = false
	add_child(sunlight)


func _add_line(line_name: String, position: Vector3, size: Vector3, material: Material) -> void:
	_make_box(self, line_name, size, position, material)


func _make_box(parent: Node3D, node_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance


func _make_capsule(parent: Node3D, node_name: String, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
