extends Node3D
## First playable prototype: one human-controlled home player against a simple AI team.
## This is a gameplay foundation, not a complete football ruleset or LAN match yet.

const FIELD_LENGTH := 115.0
const FIELD_WIDTH := 76.0
const FIELD_HALF_LENGTH := FIELD_LENGTH * 0.5
const FIELD_HALF_WIDTH := FIELD_WIDTH * 0.5
const LINE_THICKNESS := 0.12
const PLAYER_HEIGHT := 1.8
const PLAYER_RADIUS := 0.34

const TouchControlsScript = preload("res://scripts/touch_controls.gd")

var ball: RigidBody3D
var camera: Camera3D
var home_players: Array[MatchPlayer] = []
var away_players: Array[MatchPlayer] = []
var selected_player: MatchPlayer
var touch_controls: CanvasLayer
var joystick_input := Vector2.ZERO
var pass_requested := false
var shoot_requested := false
var switch_requested := false
var tackle_requested := false
var sprint_held := false
var ai_shot_cooldown := 0.0
var home_possession := false
var possession_known := false
var possession_hold_timer := 0.0
var press_held := false
var auto_switch_cooldown := 0.0
var auto_tackle_cooldown := 0.0
var hud_label: Label
var match_score := Vector2i.ZERO
var first_touch_cooldown := 0.0
var home_keeper_save_cooldown := 0.0
var away_keeper_save_cooldown := 0.0
var _separation_cache_frame: int = -1
var _separation_cache: Dictionary = {}
var _all_players: Array[MatchPlayer] = []
var home_tactic := "BALANCED"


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
	_update_team_ai(delta)
	_update_ai_ball_play(delta)
	_update_ball_interaction(delta)
	_update_goal_detection()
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
	_add_key_action("sprint", KEY_SHIFT)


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
	_create_ball_boundaries()


func _create_ball_boundaries() -> void:
	var wall_height := 3.5
	_add_boundary_wall("WestTouchlineBarrier", Vector3(-FIELD_HALF_WIDTH - 0.25, wall_height * 0.5, 0), Vector3(0.5, wall_height, FIELD_LENGTH + 1.0))
	_add_boundary_wall("EastTouchlineBarrier", Vector3(FIELD_HALF_WIDTH + 0.25, wall_height * 0.5, 0), Vector3(0.5, wall_height, FIELD_LENGTH + 1.0))
	var goal_half_width := 3.9
	var side_width := (FIELD_WIDTH - goal_half_width * 2.0) * 0.5
	for side in [-1.0, 1.0]:
		var z := float(side) * (FIELD_HALF_LENGTH + 0.15)
		_add_boundary_wall("GoalLineLeftBarrier", Vector3(-FIELD_HALF_WIDTH + side_width * 0.5, wall_height * 0.5, z), Vector3(side_width, wall_height, 0.5))
		_add_boundary_wall("GoalLineRightBarrier", Vector3(FIELD_HALF_WIDTH - side_width * 0.5, wall_height * 0.5, z), Vector3(side_width, wall_height, 0.5))
		_add_boundary_wall("GoalBackstop", Vector3(0, wall_height * 0.5, float(side) * (FIELD_HALF_LENGTH + 7.0)), Vector3(goal_half_width * 2.0, wall_height, 0.5))

func _add_boundary_wall(wall_name: String, wall_position: Vector3, wall_size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.name = wall_name
	wall.position = wall_position
	wall.collision_layer = 2
	wall.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = wall_size
	collision.shape = shape
	wall.add_child(collision)
	add_child(wall)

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
	_all_players.assign(home_players)
	_all_players.append_array(away_players)


func _create_team(team_name: String, positions: Array[Vector2], material: Material, is_home: bool) -> void:
	var team := Node3D.new()
	team.name = team_name
	add_child(team)
	for index in range(positions.size()):
		var player := MatchPlayer.new()
		player.name = "Player_%02d" % (index + 1)
		player.collision_layer = 1
		player.collision_mask = 5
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
		player.build_humanoid(material)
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
	ball.collision_mask = 7
	var ball_physics := PhysicsMaterial.new()
	ball_physics.friction = 0.38
	ball_physics.bounce = 0.24
	ball.physics_material_override = ball_physics
	add_child(ball)
	for player in _all_players:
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
	touch_controls.tackle_pressed.connect(_on_tackle_requested)
	touch_controls.press_changed.connect(_on_press_changed)
	touch_controls.sprint_changed.connect(_on_sprint_changed)
	touch_controls.reset_pressed.connect(_on_reset_requested)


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


func _on_tackle_requested() -> void:
	tackle_requested = true


func _on_press_changed(held: bool) -> void:
	press_held = held


func _on_sprint_changed(held: bool) -> void:
	sprint_held = held


func _on_reset_requested() -> void:
	_reset_match()


func _update_player_control() -> void:
	if selected_player == null:
		return
	touch_controls.set_defending_state(possession_known and not home_possession)
	var keyboard := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction_2d := keyboard if keyboard.length_squared() > 0.01 else joystick_input
	var player_direction := Vector3(direction_2d.x, 0.0, direction_2d.y)
	if press_held and possession_known and not home_possession:
		var carrier := _closest_opponent_to_ball()
		if carrier != null:
			var ball_side := (ball.global_position - carrier.global_position).normalized()
			var press_target := carrier.global_position + ball_side * 0.95
			var press_direction := press_target - selected_player.global_position
			press_direction.y = 0.0
			player_direction = press_direction.normalized() if press_direction.length() > 0.65 else Vector3.ZERO
			if selected_player.global_position.distance_to(ball.global_position) < 1.45 and auto_tackle_cooldown <= 0.0:
				_attempt_press_tackle(carrier)
				auto_tackle_cooldown = 0.65
	player_direction += _get_player_separation(selected_player) * 2.2
	player_direction = _constrain_player_direction(selected_player, player_direction)
	selected_player.move_direction = player_direction
	selected_player.sprinting = (sprint_held or Input.is_action_pressed("sprint")) and player_direction.length_squared() > 0.01
	if Input.is_action_just_pressed("switch_player") or switch_requested:
		_switch_player()
		switch_requested = false
	if Input.is_action_just_pressed("pass_ball"):
		pass_requested = true
	if Input.is_action_just_pressed("shoot_ball"):
		shoot_requested = true


func _update_team_ai(delta: float) -> void:
	var closest_away := _closest_outfield_player(away_players)
	var closest_home := _closest_outfield_player(home_players)
	var owner := _closest_player_to_ball()
	var owner_has_control := false
	auto_switch_cooldown = maxf(0.0, auto_switch_cooldown - delta)
	auto_tackle_cooldown = maxf(0.0, auto_tackle_cooldown - delta)
	if owner != null:
		var owner_distance := owner.global_position.distance_to(ball.global_position)
		owner_has_control = owner_distance < 1.65 and ball.linear_velocity.length() < 4.2
		if owner_has_control:
			if not possession_known or owner.is_home_team == home_possession or (owner_distance < 0.82 and ball.linear_velocity.length() < 2.2):
				home_possession = owner.is_home_team
				possession_known = true
				possession_hold_timer = 1.0
	if possession_known and not owner_has_control:
		possession_hold_timer = maxf(0.0, possession_hold_timer - delta)
		if possession_hold_timer <= 0.0:
			possession_known = false
	if possession_known and not home_possession and auto_switch_cooldown <= 0.0:
		_auto_switch_to_defender()
		auto_switch_cooldown = 0.55
	for index in range(away_players.size()):
		var player: MatchPlayer = away_players[index]
		var target := player.formation_position
		if player.is_goalkeeper:
			target = _goalkeeper_target(player, false)
		elif player == closest_away:
			target = ball.global_position
		else:
			var ball_shift := clampf((ball.global_position.z - player.formation_position.z) * 0.30, -10.0, 10.0)
			target.z = player.formation_position.z - ball_shift
			if index % 3 == 0:
				target.x += clampf(ball.global_position.x * 0.18, -5.0, 5.0)
			if player.global_position.distance_to(ball.global_position) < 12.0:
				target = player.formation_position.lerp(ball.global_position, 0.28)
		_set_ai_movement(player, target, 5.4 if player == closest_away else 4.5)
	for index in range(home_players.size()):
		var player: MatchPlayer = home_players[index]
		if player == selected_player:
			continue
		if player.is_goalkeeper:
			_set_ai_movement(player, _goalkeeper_target(player, true), 4.0)
		elif player == closest_home and selected_player.global_position.distance_to(ball.global_position) > 5.0:
			var chase_speed := 4.8 if home_tactic != "DEFENSIVE" else 4.35
			_set_ai_movement(player, ball.global_position, chase_speed)
		else:
			_set_ai_movement(player, _home_support_target(player, index), 4.2)
	_update_goalkeeper_save(away_players[0], false, delta)
	_update_goalkeeper_save(home_players[0], true, delta)


func _home_support_target(player: MatchPlayer, index: int) -> Vector3:
	var target := player.formation_position
	var ball_progress := ball.global_position.z
	var attacking_shift := clampf(ball_progress * 0.12, -5.0, 7.0)
	var width_scale := 1.0
	match home_tactic:
		"ATTACKING":
			attacking_shift += 5.5
			width_scale = 1.18
		"DEFENSIVE":
			attacking_shift -= 6.0
			width_scale = 0.78
	target.z += attacking_shift
	if index % 3 == 0:
		target.x = player.formation_position.x * width_scale + clampf(ball.global_position.x * 0.12, -3.5, 3.5)
	return target


func _closest_player_to_ball() -> MatchPlayer:
	var closest: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in _all_players:
		var distance := player.global_position.distance_squared_to(ball.global_position)
		if distance < best_distance:
			best_distance = distance
			closest = player
	return closest

func _closest_opponent_to_selected() -> MatchPlayer:
	var opponents := away_players if selected_player.is_home_team else home_players
	var closest: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in opponents:
		if player.is_goalkeeper:
			continue
		var distance := player.global_position.distance_squared_to(selected_player.global_position)
		if distance < best_distance:
			best_distance = distance
			closest = player
	return closest

func _update_ai_ball_play(delta: float) -> void:
	ai_shot_cooldown = maxf(0.0, ai_shot_cooldown - delta)
	var owner := _closest_player_to_ball()
	if owner == null or owner.global_position.distance_to(ball.global_position) > 1.75:
		return
	if not owner.is_home_team:
		var goal_distance := absf(ball.global_position.z + FIELD_HALF_LENGTH)
		if goal_distance < 29.0 and ai_shot_cooldown <= 0.0:
			owner.play_action("shoot", 0.48)
			var shot_target := Vector3(clampf(-ball.global_position.x * 0.15, -2.5, 2.5), 1.15, -FIELD_HALF_LENGTH - 2.0)
			var shot_direction := (shot_target - ball.global_position).normalized()
			ball.apply_central_impulse(shot_direction * 12.5 + Vector3.UP * 1.4)
			ball.apply_torque_impulse(Vector3(0.0, 1.6, 0.0))
			ai_shot_cooldown = 1.25
		else:
			var carry_direction := (Vector3(0.0, 0.0, -1.0) + Vector3(-owner.global_position.x * 0.012, 0.0, 0.0)).normalized()
			ball.apply_central_force(carry_direction * 7.0)
	elif owner != selected_player:
		ball.apply_central_force(Vector3(0.0, 0.0, 4.0))


func _closest_opponent_to_ball() -> MatchPlayer:
	var closest: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in away_players:
		if player.is_goalkeeper:
			continue
		var distance := player.global_position.distance_squared_to(ball.global_position)
		if distance < best_distance:
			best_distance = distance
			closest = player
	return closest


func _auto_switch_to_defender() -> void:
	var candidate := _closest_outfield_player(home_players)
	if candidate == null or selected_player == null or candidate == selected_player:
		return
	var candidate_distance := candidate.global_position.distance_to(ball.global_position)
	var selected_distance := selected_player.global_position.distance_to(ball.global_position)
	if selected_distance > candidate_distance + 4.0:
		_select_player(home_players.find(candidate))


func _attempt_press_tackle(carrier: MatchPlayer) -> void:
	var to_ball := ball.global_position - selected_player.global_position
	to_ball.y = 0.0
	if to_ball.length() > 2.0:
		return
	selected_player.play_action("tackle", 0.52)
	if carrier != null and is_instance_valid(carrier):
		var knock_direction := (carrier.global_position - selected_player.global_position).normalized()
		carrier.start_ragdoll(knock_direction * 3.0 + Vector3.UP * 1.2, 1.0)
	_claim_ball_for_selected(carrier)


func _constrain_player_direction(player: MatchPlayer, direction: Vector3) -> Vector3:
	var result := direction
	var limit_x := FIELD_HALF_WIDTH - 1.0
	var limit_z := FIELD_HALF_LENGTH - 1.0
	if player.global_position.x <= -limit_x and result.x < 0.0:
		result.x = 0.0
	if player.global_position.x >= limit_x and result.x > 0.0:
		result.x = 0.0
	if player.global_position.z <= -limit_z and result.z < 0.0:
		result.z = 0.0
	if player.global_position.z >= limit_z and result.z > 0.0:
		result.z = 0.0
	return result.normalized() if result.length_squared() > 1.0 else result


func _refresh_player_separation_cache() -> void:
	var physics_frame := Engine.get_physics_frames()
	if _separation_cache_frame == physics_frame:
		return
	_separation_cache_frame = physics_frame
	_separation_cache.clear()
	var players: Array[MatchPlayer] = _all_players
	for player in players:
		_separation_cache[player.get_instance_id()] = Vector3.ZERO
	# Each pair is evaluated once, then contributes equal and opposite forces.
	for i in range(players.size()):
		for j in range(i + 1, players.size()):
			var offset := players[i].global_position - players[j].global_position
			offset.y = 0.0
			var distance_squared := offset.length_squared()
			if distance_squared <= 0.000001 or distance_squared >= 1.8225:
				continue
			var distance := sqrt(distance_squared)
			var contribution := offset / distance * ((1.35 - distance) / 1.35)
			var first_id := players[i].get_instance_id()
			var second_id := players[j].get_instance_id()
			_separation_cache[first_id] += contribution
			_separation_cache[second_id] -= contribution


func _get_player_separation(player: MatchPlayer) -> Vector3:
	_refresh_player_separation_cache()
	return _separation_cache.get(player.get_instance_id(), Vector3.ZERO)


func _closest_outfield_player(team: Array[MatchPlayer]) -> MatchPlayer:
	var closest: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in team:
		if player.is_goalkeeper:
			continue
		var distance := player.global_position.distance_squared_to(ball.global_position)
		if distance < best_distance:
			best_distance = distance
			closest = player
	return closest


func _set_ai_movement(player: MatchPlayer, target: Vector3, speed: float) -> void:
	var direction := target - player.global_position
	direction.y = 0.0
	direction += _get_player_separation(player) * 2.8
	direction = _constrain_player_direction(player, direction)
	player.move_direction = direction.normalized() if direction.length() > 0.85 else Vector3.ZERO
	player.move_speed = speed


func _goalkeeper_target(keeper: MatchPlayer, is_home: bool) -> Vector3:
	var target := keeper.formation_position
	target.x = clampf(ball.global_position.x * 0.48, -3.3, 3.3)
	var goal_z := -FIELD_HALF_LENGTH + 2.0 if is_home else FIELD_HALF_LENGTH - 2.0
	target.z = goal_z
	if absf(ball.global_position.z - goal_z) < 18.0:
		target.z = lerpf(goal_z, ball.global_position.z, 0.16)
	return target


func _update_goalkeeper_save(keeper: MatchPlayer, is_home: bool, delta: float) -> void:
	if is_home:
		home_keeper_save_cooldown = maxf(0.0, home_keeper_save_cooldown - delta)
	else:
		away_keeper_save_cooldown = maxf(0.0, away_keeper_save_cooldown - delta)
	var cooldown := home_keeper_save_cooldown if is_home else away_keeper_save_cooldown
	if cooldown > 0.0:
		return
	if keeper.global_position.distance_to(ball.global_position) > 1.65:
		return
	var dive_direction := Vector3(ball.global_position.x - keeper.global_position.x, 0.0, 0.0)
	keeper.play_dive(dive_direction)
	var clear_direction := Vector3(0.0, 0.22, 1.0 if is_home else -1.0)
	clear_direction.x = signf(ball.global_position.x - keeper.global_position.x) * 0.7
	ball.apply_central_impulse(clear_direction.normalized() * 6.8)
	ball.apply_torque_impulse(Vector3(0.0, 1.8, 0.0))
	if is_home:
		home_keeper_save_cooldown = 0.9
	else:
		away_keeper_save_cooldown = 0.9


func _update_ball_interaction(delta: float) -> void:
	first_touch_cooldown = maxf(0.0, first_touch_cooldown - delta)
	var closest_player: MatchPlayer
	var closest_distance := INF
	for player: MatchPlayer in _all_players:
		var distance := player.global_position.distance_to(ball.global_position)
		if distance < closest_distance:
			closest_distance = distance
			closest_player = player
	if closest_player != null and closest_distance < 1.05 and first_touch_cooldown <= 0.0:
		var incoming := ball.linear_velocity
		if incoming.length() > 1.2:
			var cushion := -incoming.normalized() * minf(incoming.length() * 0.22, 1.8)
			ball.apply_central_impulse(cushion)
			first_touch_cooldown = 0.22
	if selected_player == null:
		return
	var distance_to_ball := selected_player.global_position.distance_to(ball.global_position)
	_update_dribble_control(distance_to_ball)

	if pass_requested:
		pass_requested = false
		if distance_to_ball < 2.4:
			_pass_ball()
	if shoot_requested:
		shoot_requested = false
		if distance_to_ball < 2.8:
			_shoot_ball()
	if tackle_requested:
		tackle_requested = false
		var opponent := _closest_opponent_to_selected()
		if opponent != null and opponent.global_position.distance_to(selected_player.global_position) < 2.0:
			var tackle_direction := (ball.global_position - opponent.global_position).normalized()
			ball.apply_central_impulse(tackle_direction * 5.5 + Vector3.UP * 0.35)
			opponent.move_direction = tackle_direction * 0.5


func _update_dribble_control(distance_to_ball: float) -> void:
	if selected_player == null or distance_to_ball > 1.85 or ball.global_position.y > 1.35:
		return
	if possession_known and home_possession != selected_player.is_home_team:
		return
	if ball.linear_velocity.length() > 9.0:
		return
	var carry_direction := selected_player.move_direction
	carry_direction.y = 0.0
	if carry_direction.length_squared() < 0.01:
		carry_direction = -selected_player.global_transform.basis.z
		carry_direction.y = 0.0
	carry_direction = carry_direction.normalized()
	var target := selected_player.global_position + carry_direction * 0.82 + Vector3.UP * 0.28
	var error := target - ball.global_position
	var desired_velocity := error * 7.0
	var steering_force := (desired_velocity - ball.linear_velocity) * 4.5
	steering_force.y = clampf(steering_force.y, -3.0, 3.0)
	ball.apply_central_force(steering_force.limit_length(22.0))
	ball.apply_torque(Vector3(-carry_direction.z, 0.0, carry_direction.x) * 0.08)


func _claim_ball_for_selected(carrier: MatchPlayer) -> void:
	if selected_player == null:
		return
	var carry_direction := selected_player.move_direction
	carry_direction.y = 0.0
	if carry_direction.length_squared() < 0.01:
		carry_direction = -selected_player.global_transform.basis.z
		carry_direction.y = 0.0
	carry_direction = carry_direction.normalized()
	ball.global_position = selected_player.global_position + carry_direction * 0.82 + Vector3.UP * 0.28
	ball.linear_velocity = selected_player.velocity * 0.35
	ball.angular_velocity = Vector3.ZERO
	home_possession = selected_player.is_home_team
	possession_known = true
	possession_hold_timer = 1.8
	if carrier != null and is_instance_valid(carrier):
		var recoil := carrier.global_position - selected_player.global_position
		recoil.y = 0.0
		carrier.move_direction = recoil.normalized() * 0.35 if recoil.length_squared() > 0.01 else Vector3.ZERO
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  %s POSSESSION" % ("RED" if selected_player.is_home_team else "BLUE")


func _pass_ball() -> void:
	var receiver: MatchPlayer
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
	ball.apply_torque_impulse(Vector3(0.0, 1.1, 0.0))


func _shoot_ball() -> void:
	var target := Vector3(0.0, 1.0, FIELD_HALF_LENGTH + 4.0)
	var direction := (target - ball.global_position).normalized()
	ball.apply_central_impulse(direction * 17.0 + Vector3.UP * 1.2)
	ball.apply_torque_impulse(Vector3(0.0, 2.8, 0.0))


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
		selected_player.sprinting = false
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


func _update_goal_detection() -> void:
	if absf(ball.global_position.x) > 4.0 or ball.global_position.y > 3.0:
		return
	if ball.global_position.z < -FIELD_HALF_LENGTH - 0.8:
		match_score.y += 1
		_reset_after_goal()
	elif ball.global_position.z > FIELD_HALF_LENGTH + 0.8:
		match_score.x += 1
		_reset_after_goal()


func _reset_after_goal() -> void:
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  RED %d - %d BLUE\nGoal! Press RESET to restart the match." % [match_score.x, match_score.y]
	_reset_positions()


func _reset_positions() -> void:
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.global_position = Vector3(0, 0.45, 0)
	for player: MatchPlayer in _all_players:
		player.velocity = Vector3.ZERO
		player.move_direction = Vector3.ZERO
		player.global_position = player.formation_position
	home_possession = false
	possession_known = false
	possession_hold_timer = 0.0
	press_held = false


func _reset_match() -> void:
	match_score = Vector2i.ZERO
	_reset_positions()
	_select_player(9)
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  RED 0 - 0 BLUE\nMatch restarted. Good luck!"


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
