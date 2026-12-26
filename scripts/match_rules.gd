extends "res://scripts/main.gd"
## Match polish layered over main.gd: restarts, aiming and a sideline camera.

const APRON := 8.0
const CAMERA_OFFSET := Vector3(-34.0, 29.0, 0.0)

var restart_kind := ""
var restart_home := true
var restart_taker: MatchPlayer
var restart_timer := 0.0
var last_touch_home := true
var kick_cooldown := 0.0
var aim := Vector3(0, 0, 1)
var aim_marker: MeshInstance3D


func _ready() -> void:
	super()
	aim_marker = _make_box(self, "AimMarker", Vector3(0.22, 0.04, 2.2), Vector3.ZERO, _make_material(Color(1.0, 0.85, 0.1)))
	_face_forward()


func _add_key_action(action_name: String, key: Key) -> void:
	# Movement keys get their own names so the parent never reads them unrotated.
	var names := {"move_left": "cam_left", "move_right": "cam_right", "move_forward": "cam_up", "move_back": "cam_down"}
	if names.has(action_name):
		if not InputMap.has_action(names[action_name]):
			InputMap.add_action(names[action_name])
		super(names[action_name], key)
	else:
		super(action_name, key)


func _physics_process(delta: float) -> void:
	kick_cooldown = maxf(0.0, kick_cooldown - delta)
	_update_aim()
	if restart_kind != "":
		_update_restart(delta)
	else:
		_track_last_touch()
		super(delta)
		return
	_update_camera(delta)


func _screen_input() -> Vector3:
	var keys := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	var stick := keys if keys.length_squared() > 0.01 else joystick_input
	# Camera is on the west touchline: screen right is +Z, screen up is +X.
	return Vector3(-stick.y, 0.0, stick.x)


func _update_aim() -> void:
	if selected_player == null:
		return
	var wanted := _screen_input()
	if wanted.length() > 0.2:
		aim = wanted.normalized()
	elif restart_kind == "":
		var facing := -selected_player.global_transform.basis.z
		aim = Vector3(facing.x, 0.0, facing.z).normalized()
	if aim_marker:
		aim_marker.global_position = selected_player.global_position + aim * 1.7 + Vector3(0, 0.05, 0)
		aim_marker.rotation.y = atan2(aim.x, aim.z)


func _update_player_control() -> void:
	# Reuse the parent logic with the stick rotated to match the camera.
	var raw := joystick_input
	var world := _screen_input()
	joystick_input = Vector2(world.x, world.z)
	super()
	joystick_input = raw


func _create_pitch() -> void:
	super()
	var size := Vector3(FIELD_WIDTH + APRON * 2.0 + 2.0, 0.5, FIELD_LENGTH + APRON * 2.0 + 2.0)
	var apron := StaticBody3D.new()
	apron.name = "Apron"
	apron.position.y = -0.26
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	apron.add_child(collision)
	add_child(apron)
	_make_box(apron, "ApronGrass", size, Vector3.ZERO, _make_material(Color(0.08, 0.25, 0.11)))


func _create_ball_boundaries() -> void:
	# Safety walls sit outside the apron so the ball can cross the lines.
	var x := FIELD_HALF_WIDTH + APRON
	var z := FIELD_HALF_LENGTH + APRON
	_add_boundary_wall("WestTouchlineBarrier", Vector3(-x, 5, 0), Vector3(0.5, 10, z * 2.0))
	_add_boundary_wall("EastTouchlineBarrier", Vector3(x, 5, 0), Vector3(0.5, 10, z * 2.0))
	_add_boundary_wall("GoalBackstop", Vector3(0, 5, -z), Vector3(x * 2.0, 10, 0.5))
	_add_boundary_wall("GoalBackstopFar", Vector3(0, 5, z), Vector3(x * 2.0, 10, 0.5))


func _create_pitch_markings() -> void:
	super()
	var white := _make_material(Color(0.9, 0.94, 0.88))
	for side in [-1.0, 1.0]:
		for box in [[40.32, 16.5], [18.32, 5.5]]:
			var width: float = box[0]
			var depth: float = box[1]
			_add_line("BoxFront", Vector3(0, 0.014, side * (FIELD_HALF_LENGTH - depth)), Vector3(width, 0.012, LINE_THICKNESS), white)
			for edge in [-1.0, 1.0]:
				_add_line("BoxSide", Vector3(edge * width * 0.5, 0.014, side * (FIELD_HALF_LENGTH - depth * 0.5)), Vector3(LINE_THICKNESS, 0.012, depth), white)


func _create_ball() -> void:
	super()
	(ball.get_node("Visual") as MeshInstance3D).scale = Vector3.ONE * 1.8


func _create_camera() -> void:
	super()
	camera.fov = 42.0
	camera.position = CAMERA_OFFSET
	camera.look_at(Vector3.ZERO, Vector3.UP)


func _update_camera(delta: float) -> void:
	if camera == null or ball == null:
		return
	var focus := ball.global_position
	focus = Vector3(clampf(focus.x * 0.65, -20.0, 20.0), 0.0, clampf(focus.z, -40.0, 40.0))
	camera.global_position = camera.global_position.lerp(focus + CAMERA_OFFSET, clampf(delta * 3.0, 0.0, 1.0))
	camera.look_at(camera.global_position - CAMERA_OFFSET, Vector3.UP)


func _update_ball_interaction(delta: float) -> void:
	# Right after a kick, stop dribble assist from dragging the ball back.
	if kick_cooldown > 0.0:
		pass_requested = false
		shoot_requested = false
		return
	super(delta)



var tackle_assist_timer := 0.0
var tackle_assist_target: MatchPlayer


func _update_team_ai(delta: float) -> void:
	super(delta)
	if restart_kind != "" or selected_player == null:
		return
	if possession_known and home_possession:
		var owner := _closest_player_to_ball()
		if owner != null and owner.is_home_team and not owner.is_goalkeeper:
			var owner_distance := owner.global_position.distance_to(ball.global_position)
			var selected_distance := selected_player.global_position.distance_to(ball.global_position)
			if owner != selected_player and owner_distance < 1.45 and selected_distance > owner_distance + 2.2 and auto_switch_cooldown <= 0.0:
				_select_player(home_players.find(owner))
				auto_switch_cooldown = 0.7
	elif not possession_known:
		var nearest_home := _closest_outfield_player(home_players)
		if nearest_home != null and nearest_home != selected_player and auto_switch_cooldown <= 0.0:
			var candidate_distance := nearest_home.global_position.distance_to(ball.global_position)
			var selected_distance := selected_player.global_position.distance_to(ball.global_position)
			if selected_distance > candidate_distance + 3.5:
				_select_player(home_players.find(nearest_home))
				auto_switch_cooldown = 0.7


func _update_player_control() -> void:
	super()
	if selected_player == null or restart_kind != "":
		return
	var stick_direction := _screen_input()
	var has_manual_direction := stick_direction.length() > 0.12
	tackle_assist_timer = maxf(0.0, tackle_assist_timer - get_physics_process_delta_time())
	if tackle_assist_timer > 0.0 and tackle_assist_target != null and is_instance_valid(tackle_assist_target):
		var approach := ball.global_position - selected_player.global_position
		approach.y = 0.0
		selected_player.move_direction = _constrain_player_direction(selected_player, approach.normalized() + _get_player_separation(selected_player) * 1.5)
		_try_assisted_tackle()
	elif not has_manual_direction and not possession_known:
		var nearest_home := _closest_outfield_player(home_players)
		var nearest_all := _closest_player_to_ball()
		var selected_distance := selected_player.global_position.distance_to(ball.global_position)
		var nearest_home_distance := nearest_home.global_position.distance_to(ball.global_position) if nearest_home != null else INF
		var nearest_all_distance := nearest_all.global_position.distance_to(ball.global_position) if nearest_all != null else INF
		var ball_is_loose := nearest_all_distance > 1.35 or ball.linear_velocity.length() > 5.0
		if ball_is_loose and nearest_home == selected_player and selected_distance <= nearest_home_distance + 0.2:
			var intercept := ball.global_position + ball.linear_velocity * 0.22
			var chase := intercept - selected_player.global_position
			chase.y = 0.0
			selected_player.move_direction = _constrain_player_direction(selected_player, chase.normalized() + _get_player_separation(selected_player) * 1.5)


func _pass_ball() -> void:
	var has_direction := _screen_input().length() > 0.18
	var pass_direction := aim
	if not has_direction:
		pass_direction = -selected_player.global_transform.basis.z
		pass_direction.y = 0.0
		pass_direction = pass_direction.normalized()
	var receiver := _choose_pass_receiver(pass_direction, has_direction)
	var target_direction := pass_direction
	var distance := 20.0
	if receiver != null:
		var lead := receiver.global_position + receiver.velocity * 0.28
		var offset := lead - ball.global_position
		offset.y = 0.0
		if offset.length() > 0.1:
			target_direction = offset.normalized()
			distance = offset.length()
	var pass_speed := clampf(9.5 + distance * 0.42, 11.0, 25.0)
	_kick(target_direction * pass_speed + Vector3.UP * 0.45)
	if receiver != null and receiver.is_home_team and not receiver.is_goalkeeper:
		_select_player(home_players.find(receiver))


func _choose_pass_receiver(direction: Vector3, directional: bool) -> MatchPlayer:
	if selected_player == null:
		return null
	var team: Array[MatchPlayer] = home_players if selected_player.is_home_team else away_players
	var best: MatchPlayer
	var best_score := INF
	var fallback: MatchPlayer
	var fallback_distance := INF
	var forward := direction.normalized()
	for mate: MatchPlayer in team:
		if mate == selected_player or mate.is_goalkeeper:
			continue
		var offset := mate.global_position - ball.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < 1.0 or distance > 48.0:
			continue
		if distance < fallback_distance:
			fallback_distance = distance
			fallback = mate
		var angle := forward.angle_to(offset.normalized())
		if directional and angle > 1.22:
			continue
		var progress := offset.z * (1.0 if selected_player.is_home_team else -1.0)
		var score := distance + angle * (23.0 if directional else 0.0) - progress * 0.045
		if score < best_score:
			best_score = score
			best = mate
	return best if best != null else fallback


func _shoot_ball() -> void:
	var has_direction := _screen_input().length() > 0.18
	var remaining := maxf(5.0, FIELD_HALF_LENGTH - ball.global_position.z)
	var keeper_x := away_players[0].global_position.x if selected_player.is_home_team else home_players[0].global_position.x
	var keeper_avoid_x := -2.1 if keeper_x >= 0.0 else 2.1
	var aimed_x := ball.global_position.x
	if aim.z > 0.12:
		aimed_x += (aim.x / aim.z) * remaining
	var target_x := lerpf(keeper_avoid_x, clampf(aimed_x, -3.0, 3.0), 0.72 if has_direction else 0.28)
	var attack_sign := 1.0 if selected_player.is_home_team else -1.0
	var target := Vector3(target_x, 0.85, attack_sign * (FIELD_HALF_LENGTH + 1.0))
	var shot_direction := (target - ball.global_position).normalized()
	var power := clampf(22.0 + remaining * 0.12, 23.0, 31.0)
	_kick(shot_direction * power + Vector3.UP * clampf(2.0 + remaining * 0.035, 2.2, 4.0))


func _update_ball_interaction(delta: float) -> void:
	if tackle_requested:
		tackle_requested = false
		_start_tackle_assist()
	super(delta)


func _start_tackle_assist() -> void:
	if selected_player == null:
		return
	var target := _closest_opponent_to_selected()
	if target == null:
		return
	tackle_assist_target = target
	tackle_assist_timer = 0.65
	var to_ball := ball.global_position - selected_player.global_position
	to_ball.y = 0.0
	if to_ball.length() < 2.15:
		_try_assisted_tackle()


func _try_assisted_tackle() -> void:
	if selected_player == null or tackle_assist_target == null or auto_tackle_cooldown > 0.0:
		return
	var ball_distance := selected_player.global_position.distance_to(ball.global_position)
	var opponent_distance := tackle_assist_target.global_position.distance_to(ball.global_position)
	if ball_distance > 2.0 or opponent_distance > 2.5:
		return
	var clear_direction := Vector3(0.0, 0.0, 1.0)
	var lateral := signf(selected_player.global_position.x - ball.global_position.x) * 0.22
	clear_direction.x = lateral
	ball.apply_central_impulse(clear_direction.normalized() * 6.2 + Vector3.UP * 0.12)
	last_touch_home = selected_player.is_home_team
	auto_tackle_cooldown = 0.85
	tackle_assist_timer = 0.0
	tackle_assist_target = null

func _pass_ball() -> void:
	var receiver: MatchPlayer
	var best := INF
	var team := home_players if selected_player.is_home_team else away_players
	for mate: MatchPlayer in team:
		if mate == selected_player:
			continue
		var offset := mate.global_position - ball.global_position
		offset.y = 0.0
		var angle := aim.angle_to(offset.normalized())
		var score := offset.length() + angle * 45.0
		if angle < 0.6 and offset.length() < 45.0 and score < best:
			best = score
			receiver = mate
	var direction := aim
	var distance := 18.0
	if receiver != null:
		var offset := receiver.global_position - ball.global_position
		offset.y = 0.0
		direction = offset.normalized()
		distance = offset.length()
	var speed := clampf(8.0 + distance * 0.55, 10.0, 28.0)
	_kick(direction * speed + Vector3.UP * 0.6)
	if receiver != null and selected_player.is_home_team and not receiver.is_goalkeeper:
		_select_player(home_players.find(receiver))


func _shoot_ball() -> void:
	var direction := aim
	if aim.z > 0.3:
		var hit_x := ball.global_position.x + aim.x / aim.z * (FIELD_HALF_LENGTH - ball.global_position.z)
		if absf(hit_x) < 12.0:
			var target := Vector3(clampf(hit_x, -3.2, 3.2), 0.0, FIELD_HALF_LENGTH)
			direction = (target - Vector3(ball.global_position.x, 0.0, ball.global_position.z)).normalized()
	_kick(direction * 29.0 + Vector3.UP * 4.0)


func _kick(velocity: Vector3) -> void:
	ball.apply_central_impulse((velocity - ball.linear_velocity) * ball.mass)
	last_touch_home = selected_player.is_home_team
	kick_cooldown = 0.35


func _track_last_touch() -> void:
	var player := _closest_player_to_ball()
	if player != null:
		var reach := 1.7 if player.is_goalkeeper else 1.0
		var flat := player.global_position - ball.global_position
		flat.y = 0.0
		if flat.length() < reach and ball.global_position.y < 2.3:
			last_touch_home = player.is_home_team


func _update_goal_detection() -> void:
	var p := ball.global_position
	var side := signf(p.z)
	if p.y < -2.0:
		_reset_positions()
	elif absf(p.z) > FIELD_HALF_LENGTH + 0.2:
		if absf(p.x) < 3.66 and p.y < 2.44:
			if side < 0.0:
				match_score.y += 1
			else:
				match_score.x += 1
			_reset_after_goal()
			return
		# Home defends -Z, away defends +Z.
		var defending_home := side < 0.0
		if last_touch_home == defending_home:
			var corner_x := (FIELD_HALF_WIDTH - 0.3) * (1.0 if p.x >= 0.0 else -1.0)
			_start_restart("CORNER", not defending_home, Vector3(corner_x, 0.2, side * (FIELD_HALF_LENGTH - 0.3)))
		else:
			_start_restart("GOAL KICK", defending_home, Vector3(0, 0.2, side * (FIELD_HALF_LENGTH - 5.5)))
	elif absf(p.x) > FIELD_HALF_WIDTH + 0.2:
		_start_restart("KICK-IN", not last_touch_home, Vector3(signf(p.x) * (FIELD_HALF_WIDTH - 0.2), 0.2, p.z))


func _start_restart(kind: String, for_home: bool, spot: Vector3) -> void:
	restart_kind = kind
	restart_home = for_home
	restart_timer = 1.5
	press_held = false
	possession_known = false
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.freeze = true
	ball.global_position = spot
	var team := home_players if for_home else away_players
	var opponents := away_players if for_home else home_players
	restart_taker = team[0] if kind == "GOAL KICK" else _closest_outfield_player(team)
	var infield := Vector3(-spot.x, 0.0, -spot.z).normalized()
	for player: MatchPlayer in home_players + away_players:
		player.velocity = Vector3.ZERO
		player.move_direction = Vector3.ZERO
	if kind == "CORNER":
		var side := signf(spot.z)
		for i in range(5, 11):
			for player: MatchPlayer in [team[i], opponents[i - 4]]:
				if player == restart_taker:
					continue
				var shift := 1.2 if opponents.has(player) else 0.0
				player.global_position = Vector3((i - 7.5) * 3.5 + shift, 0.0, side * (FIELD_HALF_LENGTH - 7.0 - (i % 3) * 3.0))
	for player: MatchPlayer in opponents:
		var away_from := player.global_position - spot
		away_from.y = 0.0
		if not player.is_goalkeeper and away_from.length() < 9.15:
			player.global_position = Vector3(spot.x, 0.0, spot.z) + infield * 10.0
	restart_taker.global_position = Vector3(spot.x, 0.0, spot.z) - infield * 0.9
	aim = infield
	restart_taker.rotation.y = atan2(-infield.x, -infield.z)
	if for_home:
		_select_player(home_players.find(restart_taker))
	pass_requested = false
	shoot_requested = false
	if hud_label:
		hud_label.text = "%s  •  %s\n%s" % [kind, "RED" if for_home else "BLUE", "Aim with the stick, then PASS or SHOOT" if for_home else "Get ready..."]


func _update_restart(delta: float) -> void:
	touch_controls.set_defending_state(false)
	restart_timer -= delta
	switch_requested = false
	tackle_requested = false
	var shoot := shoot_requested or Input.is_action_just_pressed("shoot_ball")
	var passing := pass_requested or Input.is_action_just_pressed("pass_ball")
	pass_requested = false
	shoot_requested = false
	if restart_home:
		if shoot or passing:
			_take_restart(shoot)
	elif restart_timer <= 0.0:
		_take_restart(false)


func _take_restart(shoot: bool) -> void:
	var kind := restart_kind
	restart_kind = ""
	ball.freeze = false
	var controlled := selected_player
	selected_player = restart_taker
	if not restart_home:
		var mate := away_players[9] if kind != "GOAL KICK" else away_players[6]
		if mate == restart_taker:
			mate = away_players[8]
		aim = mate.global_position - ball.global_position
		aim.y = 0.0
		aim = aim.normalized()
	if kind == "CORNER" and (shoot or not restart_home):
		var cross := Vector3(0, 0, signf(ball.global_position.z) * (FIELD_HALF_LENGTH - 9.0)) - ball.global_position
		cross.y = 0.0
		_kick(cross * 0.62 + Vector3.UP * 7.5)
	elif shoot:
		_shoot_ball()
	else:
		_pass_ball()
	if not restart_home:
		selected_player = controlled
	elif selected_player.is_goalkeeper:
		_select_player(9)
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  RED %d - %d BLUE" % [match_score.x, match_score.y]


func _face_forward() -> void:
	for player: MatchPlayer in home_players:
		player.rotation.y = PI
	for player: MatchPlayer in away_players:
		player.rotation.y = 0.0


func _reset_positions() -> void:
	restart_kind = ""
	ball.freeze = false
	last_touch_home = true
	super()
	_face_forward()
