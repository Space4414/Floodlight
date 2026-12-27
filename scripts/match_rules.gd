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
var ring: Node3D
var pass_line: MeshInstance3D
var shot_line: MeshInstance3D
var charging := ""
var charge := 0.0
var power := 0.4
var receiver_player: MatchPlayer
var receive_timer := 0.0


func _ready() -> void:
	super()
	_create_guides()
	touch_controls.pass_released.connect(_release.bind("pass"))
	touch_controls.shoot_released.connect(_release.bind("shoot"))
	_face_forward()


func _add_key_action(action_name: String, key: Key) -> void:
	# Movement keys get their own names so the parent never reads them unrotated.
	var names := {"move_left": "cam_left", "move_right": "cam_right", "move_forward": "cam_up", "move_back": "cam_down"}
	if names.has(action_name):
		# The parent controller also queries the original action names. Keep empty
		# aliases there while the actual key events are rotated into camera space.
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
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
		_update_camera(delta)
	else:
		_track_last_touch()
		super(delta)
		_update_receiving(delta)
		_update_assists()
	_update_charge(delta)
	_update_guides()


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
	if tackle_requested:
		tackle_requested = false
		_start_tackle_assist()
	# Do not let dribble assist pull a moving pass back toward the passer.
	if kick_cooldown > 0.0:
		pass_requested = false
		shoot_requested = false
		return
	# A pass or shot requested in flight waits until the controlled receiver meets it.
	if receiver_player != null and selected_player == receiver_player and _flat(ball.global_position - selected_player.global_position).length() > 1.6:
		return
	super(delta)



var tackle_assist_timer := 0.0
var tackle_assist_target: MatchPlayer


func _update_team_ai(delta: float) -> void:
	super(delta)
	if restart_kind != "" or selected_player == null:
		return
	var owner := _closest_player_to_ball()
	if possession_known and home_possession and owner != null and owner.is_home_team and not owner.is_goalkeeper:
		var owner_distance := owner.global_position.distance_to(ball.global_position)
		var selected_distance := selected_player.global_position.distance_to(ball.global_position)
		if owner != selected_player and owner_distance < 1.35 and selected_distance > owner_distance + 1.25 and auto_switch_cooldown <= 0.0:
			_select_player(home_players.find(owner))
			auto_switch_cooldown = 0.35
	elif not possession_known:
		var candidate := _best_home_interceptor()
		if candidate != null and candidate != selected_player and auto_switch_cooldown <= 0.0:
			var candidate_score := _interception_score(candidate)
			var selected_score := _interception_score(selected_player)
			if selected_score > candidate_score + 1.35:
				_select_player(home_players.find(candidate))
				auto_switch_cooldown = 0.32


func _auto_switch_to_defender() -> void:
	if selected_player == null:
		return
	var candidate := _best_home_interceptor()
	if candidate == null or candidate == selected_player:
		return
	if _interception_score(selected_player) > _interception_score(candidate) + 0.85:
		_select_player(home_players.find(candidate))


func _best_home_interceptor() -> MatchPlayer:
	var best: MatchPlayer
	var best_score := INF
	for player: MatchPlayer in home_players:
		if player.is_goalkeeper:
			continue
		var score := _interception_score(player)
		if score < best_score:
			best_score = score
			best = player
	return best


func _interception_score(player: MatchPlayer) -> float:
	var predicted := ball.global_position + ball.linear_velocity * 0.28
	predicted.y = 0.0
	var player_position := player.global_position
	player_position.y = 0.0
	var score := player_position.distance_to(predicted)
	# Prefer a defender goal-side of the ball, but do not ignore a much better interceptor.
	if player_position.z > ball.global_position.z + 0.8:
		score += 3.2
	if player == selected_player:
		score -= 0.45
	return score


func _update_player_control() -> void:
	var raw := joystick_input
	var world := _screen_input()
	joystick_input = Vector2(world.x, world.z)
	super()
	joystick_input = raw
	if selected_player == null or restart_kind != "":
		return
	selected_player.sprinting = (sprint_held or Input.is_action_pressed("sprint")) and _screen_input().length_squared() > 0.01
	var stick_direction := _screen_input()
	var has_manual_direction := stick_direction.length() > 0.12
	tackle_assist_timer = maxf(0.0, tackle_assist_timer - get_physics_process_delta_time())
	if tackle_assist_timer > 0.0 and tackle_assist_target != null and is_instance_valid(tackle_assist_target):
		var approach := _flat(ball.global_position - selected_player.global_position)
		selected_player.move_direction = _constrain_player_direction(selected_player, approach.normalized() + _get_player_separation(selected_player) * 1.5)
		_try_assisted_tackle()
	tackle_assist_timer = maxf(0.0, tackle_assist_timer - get_physics_process_delta_time())
	if tackle_assist_timer > 0.0 and tackle_assist_target != null and is_instance_valid(tackle_assist_target):
		var approach := ball.global_position - selected_player.global_position
		approach.y = 0.0
		selected_player.move_direction = _constrain_player_direction(selected_player, approach.normalized() + _get_player_separation(selected_player) * 1.5)
		_try_assisted_tackle()
	elif not has_manual_direction:
		var nearest_home := _closest_outfield_player(home_players)
		var nearest_all := _closest_player_to_ball()
		var selected_distance := selected_player.global_position.distance_to(ball.global_position)
		var nearest_home_distance := nearest_home.global_position.distance_to(ball.global_position) if nearest_home != null else INF
		var nearest_all_distance := nearest_all.global_position.distance_to(ball.global_position) if nearest_all != null else INF
		var ball_is_loose := nearest_all_distance > 1.5 or (ball.linear_velocity.length() > 6.0 and nearest_all_distance > 1.0)
		if ball_is_loose and nearest_home == selected_player and selected_distance <= nearest_home_distance + 0.2:
			var intercept := ball.global_position + ball.linear_velocity * 0.22
			var chase := intercept - selected_player.global_position
			chase.y = 0.0
			selected_player.move_direction = _constrain_player_direction(selected_player, chase.normalized() + _get_player_separation(selected_player) * 1.5)


# Assisted pass: selects a teammate near the aiming direction and leads their run.
func _pass_plan() -> Dictionary:
	var best: MatchPlayer
	var best_score := INF
	var team := home_players if selected_player.is_home_team else away_players
	for mate: MatchPlayer in team:
		if mate == selected_player:
			continue
		var offset := _flat(mate.global_position - ball.global_position)
		var angle := aim.angle_to(offset.normalized())
		var score := offset.length() * (0.6 + power) * 0.5 + absf(offset.length() - 8.0 - power * 35.0) + angle * 45.0
		if angle < 0.8 and offset.length() < 55.0 and score < best_score:
			best_score = score
			best = mate
	var target := ball.global_position + aim * (8.0 + power * 30.0)
	if best != null:
		var distance := _flat(best.global_position - ball.global_position).length()
		target = best.global_position + _flat(best.velocity) * distance / 22.0
	return {"receiver": best, "target": target}


func _shot_target() -> Vector3:
	var from := ball.global_position
	var goal_side := 1.0 if selected_player.is_home_team else -1.0
	if aim.z * goal_side > 0.25:
		var hit_x := from.x + aim.x / absf(aim.z) * (FIELD_HALF_LENGTH - from.z * goal_side)
		if absf(hit_x) < 16.0:
			var keeper := away_players[0] if selected_player.is_home_team else home_players[0]
			var corner := signf(hit_x) if absf(hit_x) > 1.5 else (-1.0 if keeper.global_position.x > 0.0 else 1.0)
			return Vector3(corner * 2.9, 0.0, goal_side * FIELD_HALF_LENGTH)
	return from + aim * 30.0


func _pass_ball() -> void:
	var plan := _pass_plan()
	var mate: MatchPlayer = plan.receiver
	var offset := _flat(plan.target - ball.global_position)
	var speed := clampf(8.0 + offset.length() * 0.55, 10.0, 28.0) * lerpf(0.85, 1.3, power)
	_kick(offset.normalized() * speed + Vector3.UP * (0.6 + maxf(0.0, power - 0.7) * 10.0))
	if mate != null and selected_player.is_home_team and not mate.is_goalkeeper:
		_select_player(home_players.find(mate))
		receiver_player = mate
		receive_timer = 4.0


# Compatibility helper retained for the automated directional-pass checks.
func _choose_pass_receiver(direction: Vector3, directional: bool) -> MatchPlayer:
	var forward := _flat(direction).normalized()
	var team: Array[MatchPlayer] = home_players if selected_player.is_home_team else away_players
	var best: MatchPlayer
	var fallback: MatchPlayer
	var best_score := INF
	var fallback_distance := INF
	for mate: MatchPlayer in team:
		if mate == selected_player or mate.is_goalkeeper:
			continue
		var offset := _flat(mate.global_position - ball.global_position)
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
	var direction := _flat(_shot_target() - ball.global_position).normalized()
	_kick(direction * lerpf(21.0, 34.0, power) + Vector3.UP * lerpf(2.0, 6.0, power))



func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _kick(velocity: Vector3) -> void:
	ball.apply_central_impulse((velocity - ball.linear_velocity) * ball.mass)
	last_touch_home = selected_player.is_home_team
	kick_cooldown = 0.35
	power = 0.4


func _update_receiving(delta: float) -> void:
	if receiver_player == null or kick_cooldown > 0.0:
		return
	receive_timer -= delta
	var closest: MatchPlayer = _closest_player_to_ball()
	var offset: Vector3 = _flat(ball.global_position - receiver_player.global_position)
	if offset.length() < 1.3 and ball.global_position.y < 2.0:
		ball.linear_velocity = offset.normalized() * 0.5
		receiver_player = null
		return
	if receive_timer <= 0.0 or (not closest.is_home_team and _flat(closest.global_position - ball.global_position).length() < 1.0):
		receiver_player = null
		return
	var meet: Vector3 = ball.global_position
	for i in range(1, 31):
		var t := i * 0.1
		meet = ball.global_position + _flat(ball.linear_velocity) * t * maxf(0.4, 1.0 - t * 0.15)
		if _flat(meet - receiver_player.global_position).length() <= receiver_player.move_speed * t:
			break
	receiver_player.move_direction = _flat(meet - receiver_player.global_position).normalized()


func _update_assists() -> void:
	if not possession_known or home_possession or receiver_player != null:
		return
	var carrier: MatchPlayer = _closest_opponent_to_ball()
	if carrier == null:
		return
	var goal := Vector3(0.0, 0.0, -FIELD_HALF_LENGTH)
	var jockey := carrier.global_position + _flat(goal - carrier.global_position).normalized() * 2.2
	if press_held:
		var helper: MatchPlayer
		for player: MatchPlayer in home_players:
			if player == selected_player or player.is_goalkeeper:
				continue
			if helper == null or player.global_position.distance_to(carrier.global_position) < helper.global_position.distance_to(carrier.global_position):
				helper = player
		if helper != null:
			_set_ai_movement(helper, jockey, 6.0)
	elif _screen_input().length() < 0.2 and selected_player != null:
		var to_spot: Vector3 = _flat(jockey - selected_player.global_position)
		selected_player.move_direction = to_spot.normalized() if to_spot.length() > 0.6 else Vector3.ZERO


func _on_pass_requested() -> void:
	charging = "pass"
	charge = 0.0


func _on_shoot_requested() -> void:
	charging = "shoot"
	charge = 0.0


func _release(kind: String) -> void:
	if charging != kind:
		return
	charging = ""
	power = charge
	if kind == "pass":
		pass_requested = true
	else:
		shoot_requested = true


func _update_charge(delta: float) -> void:
	if charging != "":
		charge = minf(1.0, charge + delta / 0.9)
		power = charge
	touch_controls.show_power(charge if charging != "" else -1.0)


func _select_player(index: int) -> void:
	super(index)
	receiver_player = null
	charging = ""


func _create_guides() -> void:
	ring = Node3D.new()
	add_child(ring)
	var yellow := _make_material(Color(1.0, 0.85, 0.1))
	var torus := TorusMesh.new()
	torus.inner_radius = 0.75
	torus.outer_radius = 0.92
	var circle := MeshInstance3D.new()
	circle.mesh = torus
	circle.material_override = yellow
	circle.scale.y = 0.15
	ring.add_child(circle)
	for side in [-1.0, 1.0]:
		var wing := _make_box(ring, "Arrow", Vector3(0.18, 0.04, 0.75), Vector3(side * 0.23, 0.0, 1.3), yellow)
		wing.rotation.y = -side * 0.7
	pass_line = _make_box(self, "PassLine", Vector3(0.22, 0.03, 1.0), Vector3.ZERO, _make_material(Color(0.2, 0.85, 1.0)))
	shot_line = _make_box(self, "ShotLine", Vector3(0.28, 0.03, 1.0), Vector3.ZERO, _make_material(Color(1.0, 0.35, 0.15)))


func _draw_line(line: MeshInstance3D, target: Vector3) -> void:
	var from: Vector3 = _flat(ball.global_position)
	var offset: Vector3 = _flat(target) - from
	line.visible = offset.length() > 0.5
	if line.visible:
		line.global_position = from + offset * 0.5 + Vector3(0, 0.06, 0)
		line.rotation.y = atan2(offset.x, offset.z)
		line.scale.z = offset.length()


func _update_guides() -> void:
	if selected_player == null or ring == null:
		return
	ring.global_position = _flat(selected_player.global_position) + Vector3(0, 0.07, 0)
	ring.rotation.y = atan2(aim.x, aim.z)
	pass_line.visible = false
	shot_line.visible = false
	if charging == "pass":
		_draw_line(pass_line, _pass_plan().target)
	elif charging == "shoot":
		_draw_line(shot_line, _shot_target())


func _start_tackle_assist() -> void:
	if selected_player == null:
		return
	var target: MatchPlayer = _closest_opponent_to_ball()
	if target == null:
		return
	tackle_assist_target = target
	tackle_assist_timer = 0.65
	var to_ball: Vector3 = _flat(ball.global_position - selected_player.global_position)
	if to_ball.length() < 2.15:
		_try_assisted_tackle()


func _try_assisted_tackle() -> void:
	if selected_player == null or tackle_assist_target == null or auto_tackle_cooldown > 0.0:
		return
	var ball_distance := selected_player.global_position.distance_to(ball.global_position)
	var opponent_distance := tackle_assist_target.global_position.distance_to(ball.global_position)
	if ball_distance > 2.0 or opponent_distance > 2.5:
		return
	_claim_ball_for_selected(tackle_assist_target)
	last_touch_home = selected_player.is_home_team
	auto_tackle_cooldown = 0.85
	tackle_assist_timer = 0.0
	tackle_assist_target = null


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
	receiver_player = null
	charging = ""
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
		player.sprinting = false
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
	receiver_player = null
	charging = ""
	ball.freeze = false
	last_touch_home = true
	super()
	_face_forward()
