extends Node3D
## First playable prototype: one human-controlled home player against a simple AI team.
## This is a gameplay foundation, not a complete football ruleset or LAN match yet.

const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const FIELD_HALF_LENGTH := FIELD_LENGTH * 0.5
const FIELD_HALF_WIDTH := FIELD_WIDTH * 0.5
const LINE_THICKNESS := 0.12
const PLAYER_HEIGHT := 1.8
const PLAYER_RADIUS := 0.34

const MatchPlayerScript = preload("res://scripts/match_player.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")

var ball: RigidBody3D
var camera: Camera3D
var home_players: Array[CharacterBody3D] = []
var away_players: Array[CharacterBody3D] = []
var selected_player: CharacterBody3D
var touch_controls: CanvasLayer
var joystick_input := Vector2.ZERO
var pass_requested := false
var shoot_requested := false
var switch_requested := false
var hud_label: Label


func _ready() -> void:
	_create_input_actions()
	_create_world_environment()
	_create_pitch()
	_create_pitch_markings()
	_create_goals()
	_create_teams()
	_create_ball()
	_create_camera()
	_create_lighting()
	_create_touch_controls()
	_create_hud()
	_select_player(9)


func _physics_process(delta: float) -> void:
	_update_player_control()
	_update_team_ai()
	_update_ball_interaction()
	_update_camera(delta)


func _create_input_actions() -> void:
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_left", KEY_LEFT)
	_add_key_action("move_right", KEY_D)
	_add_key_action("move_right", KEY_RIGHT)
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_forward", KEY_UP)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_back", KEY_DOWN)
	_add_key_action("pass_ball", KEY_J)
	_add_key_action("shoot_ball", KEY_K)
	_add_key_action("switch_player", KEY_TAB)


func _add_key_action(action_name: String, key: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action_name, event)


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
		var segment := _make_box(self, "CenterCircleSegment", Vector3(segment_length, 0.012, LINE_THICKNESS), Vector3(center_circle_radius * cos(midpoint_angle), 0.014, center_circle_radius * sin(midpoint_angle)), white)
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
	var home_material := _make_material(Color(0.78, 0.13, 0.13))
	var away_material := _make_material(Color(0.12, 0.3, 0.82))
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
	_create_team("HomeTeam", home_positions, home_material, true)
	_create_team("AwayTeam", away_positions, away_material, false)


func _create_team(team_name: String, positions: Array[Vector2], material: Material, is_home: bool) -> void:
	var team := Node3D.new()
	team.name = team_name
	add_child(team)
	for index in range(positions.size()):
		var player := CharacterBody3D.new()
		player.name = "Player_%02d" % (index + 1)
		player.set_script(MatchPlayerScript)
		player.position = Vector3(positions[index].x, 0.0, positions[index].y)
		player.is_home_team = is_home
		player.is_goalkeeper = index == 0
		player.formation_position = player.position
		player.ball = ball
		var shape_node := CollisionShape3D.new()
		var capsule_shape := CapsuleShape3D.new()
		capsule_shape.radius = PLAYER_RADIUS
		capsule_shape.height = PLAYER_HEIGHT
		shape_node.shape = capsule_shape
		shape_node.position.y = PLAYER_HEIGHT * 0.5
		player.add_child(shape_node)
		var visual_mesh := CapsuleMesh.new()
		visual_mesh.radius = PLAYER_RADIUS
		visual_mesh.height = PLAYER_HEIGHT
		var visual := MeshInstance3D.new()
		visual.name = "Visual"
		visual.mesh = visual_mesh
		visual.material_override = material
		visual.position.y = PLAYER_HEIGHT * 0.5
		player.add_child(visual)
		team.add_child(player)
		if is_home:
			home_players.append(player)
		else:
			away_players.append(player)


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
	for player in home_players + away_players:
		player.ball = ball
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
	camera = Camera3D.new()
	camera.name = "BroadcastCamera"
	camera.position = Vector3(0, 72, 62)
	camera.fov = 48.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)


func _create_lighting() -> void:
	var sunlight := DirectionalLight3D.new()
	sunlight.name = "Sunlight"
	sunlight.rotation_degrees = Vector3(-55, -25, 0)
	sunlight.light_energy = 1.1
	sunlight.shadow_enabled = false
	add_child(sunlight)


func _create_touch_controls() -> void:
	touch_controls = TouchControlsScript.new()
	add_child(touch_controls)
	touch_controls.joystick_changed.connect(_on_joystick_changed)
	touch_controls.pass_pressed.connect(_on_pass_requested)
	touch_controls.shoot_pressed.connect(_on_shoot_requested)
	touch_controls.switch_pressed.connect(_on_switch_requested)


func _create_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "MatchHUD"
	add_child(hud)
	hud_label = Label.new()
	hud_label.text = "FLOODLIGHT  •  PLAYABLE PROTOTYPE\nMove: joystick / WASD     Pass: J     Shoot: K     Switch: Tab"
	hud_label.position = Vector2(18, 14)
	hud_label.add_theme_font_size_override("font_size", 18)
	hud_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	hud.add_child(hud_label)


func _on_joystick_changed(direction: Vector2) -> void:
	joystick_input = direction


func _on_pass_requested() -> void:
	pass_requested = true


func _on_shoot_requested() -> void:
	shoot_requested = true


func _on_switch_requested() -> void:
	switch_requested = true


func _update_player_control() -> void:
	if selected_player == null:
		return
	var keyboard := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction_2d := keyboard if keyboard.length_squared() > 0.01 else joystick_input
	selected_player.move_direction = Vector3(direction_2d.x, 0.0, direction_2d.y)
	if Input.is_action_just_pressed("switch_player") or switch_requested:
		_switch_player()
		switch_requested = false
	if Input.is_action_just_pressed("pass_ball"):
		pass_requested = true
	if Input.is_action_just_pressed("shoot_ball"):
		shoot_requested = true


func _update_team_ai() -> void:
	for index in range(away_players.size()):
		var player := away_players[index]
		var target := player.formation_position
		if player.is_goalkeeper:
			target.x = clampf(ball.global_position.x * 0.35, -3.2, 3.2)
		else:
			var distance_to_ball := player.global_position.distance_to(ball.global_position)
			if distance_to_ball < 27.0:
				var support_offset := Vector3(float((index % 3) - 1) * 2.8, 0.0, float((index % 2) * 2 - 1) * 2.0)
				target = ball.global_position + support_offset
		var direction := target - player.global_position
		direction.y = 0.0
		player.move_direction = direction.normalized() if direction.length() > 0.8 else Vector3.ZERO
		player.move_speed = 5.0 if not player.is_goalkeeper else 4.0
	for player in home_players:
		if player != selected_player:
			player.move_direction = Vector3.ZERO


func _update_ball_interaction() -> void:
	if selected_player == null:
		return
	var distance_to_ball := selected_player.global_position.distance_to(ball.global_position)
	if distance_to_ball < 1.35 and selected_player.move_direction.length_squared() > 0.01:
		var nudge := selected_player.move_direction.normalized()
		ball.apply_central_force(Vector3(nudge.x, 0.0, nudge.z) * 2.2)

	if pass_requested:
		pass_requested = false
		if distance_to_ball < 2.4:
			_pass_ball()
	if shoot_requested:
		shoot_requested = false
		if distance_to_ball < 2.8:
			_shoot_ball()


func _pass_ball() -> void:
	var receiver: CharacterBody3D
	var best_distance := INF
	for teammate in home_players:
		if teammate == selected_player:
			continue
		var toward_goal := teammate.global_position.z - selected_player.global_position.z
		if toward_goal <= -0.5:
			continue
		var distance := selected_player.global_position.distance_to(teammate.global_position)
		if distance < best_distance:
			best_distance = distance
			receiver = teammate
	var direction := Vector3.FORWARD
	if receiver != null:
		direction = (receiver.global_position + Vector3(0, 0.3, 0) - ball.global_position).normalized()
	else:
		direction = Vector3(0.0, 0.08, 1.0).normalized()
	ball.apply_central_impulse(direction * 7.5)


func _shoot_ball() -> void:
	var target := Vector3(0.0, 1.0, FIELD_HALF_LENGTH + 4.0)
	var direction := (target - ball.global_position).normalized()
	ball.apply_central_impulse(direction * 17.0 + Vector3.UP * 1.2)


func _switch_player() -> void:
	if home_players.is_empty():
		return
	var current_index := home_players.find(selected_player)
	for offset in range(1, home_players.size() + 1):
		var next_index := (current_index + offset) % home_players.size()
		if next_index != 0:
			_select_player(next_index)
			return


func _select_player(index: int) -> void:
	if index < 0 or index >= home_players.size():
		return
	if selected_player != null:
		selected_player.is_user_controlled = false
		var old_visual := selected_player.get_node_or_null("Visual") as MeshInstance3D
		if old_visual:
			old_visual.scale = Vector3.ONE
	selected_player = home_players[index]
	selected_player.is_user_controlled = true
	var selected_visual := selected_player.get_node_or_null("Visual") as MeshInstance3D
	if selected_visual:
		selected_visual.scale = Vector3(1.18, 1.04, 1.18)
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  RED TEAM  •  PLAYER %02d\nMove: joystick / WASD     Pass: J     Shoot: K     Switch: Tab" % (index + 1)


func _update_camera(delta: float) -> void:
	if camera == null or ball == null:
		return
	var focus := ball.global_position.lerp(selected_player.global_position if selected_player else ball.global_position, 0.28)
	var desired_position := focus + Vector3(0.0, 67.0, 58.0)
	camera.global_position = camera.global_position.lerp(desired_position, clampf(delta * 2.2, 0.0, 1.0))
	camera.look_at(focus, Vector3.UP)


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


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
