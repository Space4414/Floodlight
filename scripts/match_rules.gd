extends "res://scripts/main.gd"
## Match rules: one clear ball owner, aiming, assists, restarts and a sideline camera.

const APRON := 8.0
const CAMERA_OFFSET := Vector3(-34.0, 29.0, 0.0)
const Stadium = preload("res://scripts/stadium.gd")

var restart_kind := ""
var restart_home := true
var restart_taker: MatchPlayer
var restart_timer := 0.0
var last_touch_home := true
var aim := Vector3(0, 0, 1)
var ring: Node3D
var pass_line: MeshInstance3D
var shot_line: MeshInstance3D
var charging := ""
var charge := 0.0
var power := 0.4
var receiver_player: MatchPlayer
var receive_timer := 0.0
var ball_owner: MatchPlayer
var owned_time := 0.0
var steal_protect := 0.0
var lockout := {}
var buffered := ""


func _ready() -> void:
	super()
	# The ball never collides with bodies; control is decided in _update_possession.
	ball.collision_layer = 0
	ball.collision_mask = 3
	for player: MatchPlayer in home_players + away_players:
		player.collision_layer = 4
		player.collision_mask = 5
	add_child(Stadium.new())
	_create_guides()
	touch_controls.pass_released.connect(_release.bind("pass"))
	touch_controls.shoot_released.connect(_release.bind("shoot"))
	_face_forward()


func _add_key_action(action_name: String, key: Key) -> void:
	var names := {"move_left": "cam_left", "move_right": "cam_right", "move_forward": "cam_up", "move_back": "cam_down"}
	var used: String = names.get(action_name, action_name)
	if not InputMap.has_action(used):
		InputMap.add_action(used)
	super(used, key)


func _physics_process(delta: float) -> void:
	_update_aim()
	if restart_kind != "":
		_update_restart(delta)
	else:
		_update_possession(delta)
		_update_player_control()
		_update_team_ai(delta)
		_update_receiving(delta)
		_carry_ball(delta)
		_update_goal_detection()
	_update_camera(delta)
	_update_charge(delta)
	_update_guides()


func _screen_input() -> Vector3:
	var keys := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	var stick := keys if keys.length_squared() > 0.01 else joystick_input
	# Camera is on the west touchline: screen right is +Z, screen up is +X.
	return Vector3(-stick.y, 0.0, stick.x)


func _update_aim() -> void:
	var wanted := _screen_input()
	if wanted.length() > 0.2:
		aim = wanted.normalized()
	elif restart_kind == "":
		aim = _facing(selected_player)


func _facing(player: MatchPlayer) -> Vector3:
	return _flat(-player.global_transform.basis.z).normalized()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _dist(a: Node3D, b: Node3D) -> float:
	return _flat(a.global_position - b.global_position).length()


# --- Possession -----------------------------------------------------------

func _update_possession(delta: float) -> void:
	steal_protect = maxf(0.0, steal_protect - delta)
	for player in lockout.keys():
		lockout[player] -= delta
		if lockout[player] <= 0.0:
			lockout.erase(player)
	if ball_owner == null:
		_keeper_dives()
		var best: MatchPlayer
		var best_distance := INF
		for player: MatchPlayer in home_players + away_players:
			var reach := 1.6 if player.is_goalkeeper else (1.35 if player == receiver_player else 1.0)
			var height := 2.3 if player.is_goalkeeper else 1.4
			var distance := _dist(player, ball)
			if not lockout.has(player) and not player.is_ragdolled and distance < reach and distance < best_distance and ball.global_position.y < height:
				best = player
				best_distance = distance
		if best != null:
			_give_ball(best)
	else:
		owned_time += delta
		if steal_protect <= 0.0 and not ball_owner.is_goalkeeper:
			for player: MatchPlayer in home_players + away_players:
				if player.is_home_team == ball_owner.is_home_team or lockout.has(player) or player.is_ragdolled or _dist(player, ball) > 1.1:
					continue
				var rate := 2.5 if player == selected_player and press_held else 0.9
				if randf() < rate * delta:
					player.play_action("tackle", 0.45)
					_give_ball(player)
					break
	possession_known = ball_owner != null
	home_possession = possession_known and ball_owner.is_home_team


func _give_ball(player: MatchPlayer) -> void:
	if ball_owner != null and ball_owner != player:
		lockout[ball_owner] = 0.9
	if ball.linear_velocity.length() > 8.0 and not player.is_goalkeeper:
		player.play_action("trap", 0.25)
	ball_owner = player
	owned_time = 0.0
	steal_protect = 0.8
	receiver_player = null
	last_touch_home = player.is_home_team
	ball.freeze = true
	if player.is_home_team and not player.is_goalkeeper and player != selected_player:
		_select_player(home_players.find(player))


func _keeper_dives() -> void:
	var velocity := _flat(ball.linear_velocity)
	if velocity.length() < 12.0:
		return
	for keeper: MatchPlayer in [home_players[0], away_players[0]]:
		var offset := _flat(ball.global_position - keeper.global_position)
		if keeper.animation_action != "dive" and offset.length() < 6.0 and velocity.dot(offset) < 0.0:
			# Dive towards where the shot will pass the keeper.
			var side := _flat(offset + velocity * 0.2)
			keeper.play_dive(Vector3(side.x, 0.0, 0.0))


func _carry_ball(delta: float) -> void:
	if ball_owner == null:
		return
	# Always in front of the feet, so sprinting and quick turns keep it.
	var direction := _flat(ball_owner.move_direction)
	direction = direction.normalized() if direction.length() > 0.1 else _facing(ball_owner)
	var spot := ball_owner.global_position + direction * 0.8 + _flat(ball_owner.velocity) * delta
	spot.y = 0.13
	var held := ball.global_position.lerp(spot, clampf(delta * 18.0, 0.0, 1.0))
	var offset := _flat(held - ball_owner.global_position).limit_length(1.0)
	ball.global_position = Vector3(ball_owner.global_position.x + offset.x, 0.13, ball_owner.global_position.z + offset.z)


func _kick(velocity: Vector3) -> void:
	var kicker := selected_player if ball_owner == null else ball_owner
	lockout[kicker] = 0.5
	ball_owner = null
	ball.freeze = false
	ball.linear_velocity = velocity
	ball.angular_velocity = Vector3.ZERO
	last_touch_home = kicker.is_home_team
	power = 0.4


# --- Controls -------------------------------------------------------------

func _update_player_control() -> void:
	touch_controls.set_defending_state(ball_owner == null or not ball_owner.is_home_team)
	if switch_requested or Input.is_action_just_pressed("switch_player"):
		switch_requested = false
		_switch_player()
	pass_requested = pass_requested or Input.is_action_just_pressed("pass_ball")
	shoot_requested = shoot_requested or Input.is_action_just_pressed("shoot_ball")
	# A kick tapped just before the ball arrives happens on the first touch.
	if pass_requested:
		buffered = "pass"
	if shoot_requested:
		buffered = "shoot"
	pass_requested = false
	shoot_requested = false
	if buffered != "" and ball_owner == selected_player:
		var kind := buffered
		buffered = ""
		if kind == "pass":
			_pass_ball()
		else:
			_shoot_ball()
	elif buffered != "" and receiver_player != selected_player:
		buffered = ""

	var direction := _screen_input()
	var manual := direction.length() > 0.15
	var defending := ball_owner == null or not ball_owner.is_home_team
	if tackle_requested:
		tackle_requested = false
		_tackle()
	if defending and receiver_player != selected_player:
		if press_held:
			direction = _flat(ball.global_position - selected_player.global_position).normalized()
		elif not manual:
			if ball_owner == null:
				direction = _flat(_intercept(selected_player) - selected_player.global_position).normalized()
			else:
				var goal := Vector3(0, 0, -FIELD_HALF_LENGTH)
				var spot := ball_owner.global_position + _flat(goal - ball_owner.global_position).normalized() * 2.0
				var to_spot := _flat(spot - selected_player.global_position)
				direction = to_spot.normalized() if to_spot.length() > 0.5 else Vector3.ZERO
	selected_player.move_speed = 6.2
	selected_player.move_direction = _constrain_player_direction(selected_player, direction)
	selected_player.sprinting = (sprint_held or Input.is_action_pressed("sprint")) and selected_player.move_direction.length() > 0.1


func _tackle() -> void:
	if ball_owner != null and ball_owner.is_home_team:
		return
	var to_ball := _flat(ball.global_position - selected_player.global_position)
	if to_ball.length() > 3.0 or lockout.has(selected_player) or selected_player.is_ragdolled:
		return
	selected_player.global_position += to_ball.limit_length(maxf(0.0, to_ball.length() - 0.7))
	if ball_owner == null or (not ball_owner.is_goalkeeper and randf() < 0.75):
		var carrier := ball_owner
		selected_player.play_action("slide", 0.7)
		_give_ball(selected_player)
		if carrier != null and randf() < 0.5:
			carrier.start_ragdoll(to_ball.normalized() * 3.0, 1.1)
	else:
		selected_player.play_action("slide", 0.7)
		lockout[selected_player] = 0.8


func _switch_player() -> void:
	if ball_owner == selected_player:
		return
	var best: MatchPlayer
	for player: MatchPlayer in home_players:
		if player != selected_player and not player.is_goalkeeper and (best == null or _dist(player, ball) < _dist(best, ball)):
			best = player
	_select_player(home_players.find(best))


func _intercept(player: MatchPlayer) -> Vector3:
	var meet := ball.global_position
	var velocity := _flat(ball.linear_velocity)
	for i in range(1, 26):
		var t := i * 0.1
		meet = ball.global_position + velocity * t * maxf(0.4, 1.0 - t * 0.15)
		if _flat(meet - player.global_position).length() <= player.move_speed * t:
			break
	return meet


func _update_receiving(delta: float) -> void:
	if receiver_player == null:
		return
	receive_timer -= delta
	if receive_timer <= 0.0:
		receiver_player = null
		return
	receiver_player.move_direction = _flat(_intercept(receiver_player) - receiver_player.global_position).normalized()
	receiver_player.sprinting = false


# --- AI -------------------------------------------------------------------

func _update_team_ai(delta: float) -> void:
	for team: Array[MatchPlayer] in [home_players, away_players]:
		var is_home: bool = team == home_players
		var side := 1.0 if is_home else -1.0
		var attacking := ball_owner != null and ball_owner.is_home_team == is_home
		var chasers: Array[MatchPlayer] = []
		for player: MatchPlayer in team:
			if not player.is_goalkeeper and player != selected_player:
				chasers.append(player)
		chasers.sort_custom(func(a: MatchPlayer, b: MatchPlayer) -> bool: return _dist(a, ball) < _dist(b, ball))
		var chase_count := 1
		if is_home:
			chase_count = 1 if press_held else (1 if ball_owner == null and _dist(selected_player, ball) > 8.0 else 0)
		for player: MatchPlayer in team:
			if player == selected_player or player == receiver_player:
				continue
			if player == ball_owner:
				_play_owner(player)
			elif player.is_goalkeeper:
				_set_ai_movement(player, _goalkeeper_target(player, is_home), 4.8)
			elif not attacking and chasers.find(player) < chase_count:
				var target := _intercept(player) if ball_owner == null else ball.global_position
				_set_ai_movement(player, target, 5.6)
			else:
				# Keep shape, push up when attacking and drop back when defending.
				var target := player.formation_position
				target.z += clampf(ball.global_position.z * 0.55, -22.0, 22.0) + side * (12.0 if attacking else -3.0)
				target.z = clampf(target.z, -46.0, 46.0)
				target.x += ball.global_position.x * 0.2
				_set_ai_movement(player, target, 4.6)


# Ball carriers the user is not controlling: keepers and the away team.
func _play_owner(player: MatchPlayer) -> void:
	var goal := Vector3(0, 0, -FIELD_HALF_LENGTH)
	if player.is_goalkeeper:
		player.move_direction = Vector3.ZERO
		if owned_time > 1.0:
			_ai_pass(player)
		return
	var nearest_opponent: MatchPlayer = null
	for other: MatchPlayer in home_players:
		if nearest_opponent == null or _dist(other, player) < _dist(nearest_opponent, player):
			nearest_opponent = other
	if _flat(goal - player.global_position).length() < 24.0 and owned_time > 0.3:
		var target := Vector3(randf_range(-4.2, 4.2), 0.0, goal.z)
		_kick(_flat(target - ball.global_position).normalized() * 25.0 + Vector3.UP * randf_range(2.0, 4.5))
	elif _dist(nearest_opponent, player) < 3.0 and owned_time > 0.8:
		_ai_pass(player)
	else:
		_set_ai_movement(player, goal, 5.0)


func _ai_pass(player: MatchPlayer) -> void:
	var team := home_players if player.is_home_team else away_players
	var side := 1.0 if player.is_home_team else -1.0
	var best: MatchPlayer
	var best_score := -INF
	for mate: MatchPlayer in team:
		var distance := _dist(mate, player)
		if mate == player or mate.is_goalkeeper or distance < 6.0 or distance > 35.0:
			continue
		var score := (mate.global_position.z - player.global_position.z) * side - distance * 0.3
		if score > best_score:
			best_score = score
			best = mate
	var offset := _flat(best.global_position - ball.global_position) if best != null else Vector3(0, 0, side * 25.0)
	_kick(offset.normalized() * clampf(9.0 + offset.length() * 0.6, 12.0, 28.0) + Vector3.UP * 0.8)
	if best != null and best.is_home_team:
		_select_player(home_players.find(best))
		receiver_player = best
		receive_timer = 3.0


# --- Passing and shooting -------------------------------------------------

func _pass_plan() -> Dictionary:
	var best: MatchPlayer
	var best_score := INF
	for mate: MatchPlayer in home_players if selected_player.is_home_team else away_players:
		if mate == selected_player:
			continue
		var offset := _flat(mate.global_position - ball.global_position)
		var angle := aim.angle_to(offset.normalized())
		var score := absf(offset.length() - 8.0 - power * 35.0) + angle * 45.0
		if angle < 0.8 and offset.length() < 55.0 and score < best_score:
			best_score = score
			best = mate
	var target := ball.global_position + aim * (8.0 + power * 30.0)
	if best != null:
		var distance := _flat(best.global_position - ball.global_position).length()
		target = best.global_position + _flat(best.velocity) * distance / 22.0
	return {"receiver": best, "target": target}


# Shots always go at the opponent goal. The stick picks the corner.
func _shot_target() -> Vector3:
	var goal_side := 1.0 if selected_player.is_home_team else -1.0
	var keeper := away_players[0] if selected_player.is_home_team else home_players[0]
	var stick := _screen_input()
	var corner := signf(stick.x) if absf(stick.x) > 0.35 else (-1.0 if keeper.global_position.x > 0.0 else 1.0)
	return Vector3(corner * 2.9, 0.0, goal_side * FIELD_HALF_LENGTH)


func _pass_ball() -> void:
	var plan := _pass_plan()
	var mate: MatchPlayer = plan.receiver
	var offset := _flat(plan.target - ball.global_position)
	var speed := clampf(9.0 + offset.length() * 0.6, 12.0, 29.0) * lerpf(0.9, 1.2, power)
	var kicker: MatchPlayer = selected_player if ball_owner == null else ball_owner
	if kicker != null:
		kicker.play_action("pass", 0.38)
	_kick(offset.normalized() * speed + Vector3.UP * (0.6 + maxf(0.0, power - 0.7) * 10.0))
	if mate != null and mate.is_home_team and not mate.is_goalkeeper:
		_select_player(home_players.find(mate))
		receiver_player = mate
		receive_timer = 4.0


func _shoot_ball() -> void:
	var direction := _flat(_shot_target() - ball.global_position).normalized()
	var kicker: MatchPlayer = selected_player if ball_owner == null else ball_owner
	if kicker != null:
		kicker.play_action("shoot", 0.48)
	_kick(direction * lerpf(23.0, 34.0, power) + Vector3.UP * lerpf(2.0, 5.5, power))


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
	camera.look_at(camera.global_position - CAMERA_OFFSET + Vector3(7, 0, 0), Vector3.UP)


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
	if selected_player != receiver_player:
		receiver_player = null
	charging = ""
	buffered = ""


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
	for player: MatchPlayer in home_players + away_players:
		player.reset_state()
	receiver_player = null
	ball_owner = null
	charging = ""
	ball_owner = null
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
	ball_owner = null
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
	ball_owner = null
	charging = ""
	ball.freeze = false
	last_touch_home = true
	super()
	for player: MatchPlayer in home_players + away_players:
		player.reset_state()
	_face_forward()
