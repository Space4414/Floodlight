extends SceneTree

func _initialize() -> void:
	call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
	var packed_scene := load("res://scenes/main.tscn") as PackedScene
	if packed_scene == null:
		_fail("Main scene could not be loaded.")
		return

	var match_scene := packed_scene.instantiate()
	root.add_child(match_scene)
	await process_frame

	var home_team := match_scene.get_node_or_null("HomeTeam")
	var away_team := match_scene.get_node_or_null("AwayTeam")
	var match_ball := match_scene.get_node_or_null("MatchBall")
	var controlled_player := match_scene.get_node_or_null("HomeTeam/Player_10")
	var broadcast_camera := match_scene.get_node_or_null("BroadcastCamera")
	var west_barrier := match_scene.get_node_or_null("WestTouchlineBarrier")
	var east_barrier := match_scene.get_node_or_null("EastTouchlineBarrier")
	var goal_backstop := match_scene.get_node_or_null("GoalBackstop")
	var match_ball_body := match_ball as RigidBody3D

	if home_team == null or home_team.get_child_count() != 11:
		_fail("Home team must contain exactly 11 player placeholders.")
		return
	if away_team == null or away_team.get_child_count() != 11:
		_fail("Away team must contain exactly 11 player placeholders.")
		return
	if not (controlled_player is CharacterBody3D):
		_fail("Home team players must use controllable physics bodies.")
		return
	if not (match_ball is RigidBody3D):
		_fail("A physics-driven match ball is missing.")
		return
	if not (broadcast_camera is Camera3D):
		_fail("The broadcast camera is missing.")
		return
	if west_barrier == null or east_barrier == null or goal_backstop == null:
		_fail("Ball containment barriers are missing.")
		return
	if match_ball_body.collision_mask != 3:
		_fail("The ball must collide with the pitch and ball-only containment barriers.")
		return
	if west_barrier.collision_layer != 2 or east_barrier.collision_layer != 2:
		_fail("Containment barriers must not block player movement.")
		return
	if int(ProjectSettings.get_setting("display/window/handheld/orientation")) != DisplayServer.SCREEN_LANDSCAPE:
		_fail("Android project orientation must be landscape.")
		return

	if controlled_player.get_script() == null:
		_fail("Match player controller script is missing.")
		return
	if typeof(controlled_player.get("sprinting")) != TYPE_BOOL or controlled_player.get("stamina") == null:
		_fail("Player sprint and stamina controls are missing.")
		return

	# Passing assistance must select a teammate, never an opponent.
	match_scene.selected_player.global_position = Vector3.ZERO
	match_ball_body.global_position = Vector3.ZERO
	match_scene.home_players[8].global_position = Vector3(3.0, 0.0, 8.0)
	match_scene.home_players[10].global_position = Vector3(15.0, 0.0, 0.0)
	var nearest_receiver: MatchPlayer = match_scene._choose_pass_receiver(Vector3.FORWARD, false)
	if nearest_receiver != match_scene.home_players[8]:
		_fail("An undirected pass must select the nearest available teammate.")
		return
	var directional_receiver: MatchPlayer = match_scene._choose_pass_receiver(Vector3.RIGHT, true)
	if directional_receiver != match_scene.home_players[10]:
		_fail("A directional pass must select the teammate in the aimed direction.")
		return

	# A charged assisted pass must hand control to its receiver, who runs to meet the ball.
	match_scene.aim = Vector3(0.0, 0.0, 1.0)
	match_scene.power = 0.4
	match_scene._pass_ball()
	if match_scene.receiver_player != match_scene.home_players[8] or match_scene.selected_player != match_scene.home_players[8]:
		_fail("An assisted pass must select its intended teammate as the receiver.")
		return
	match_scene.receiver_player.global_position = Vector3(0.0, 0.0, 10.0)
	match_ball_body.global_position = Vector3(0.0, 0.45, 3.0)
	match_ball_body.linear_velocity = Vector3(0.0, 0.0, 8.0)
	match_scene.receive_timer = 4.0
	match_scene.kick_cooldown = 0.0
	match_scene._update_receiving(1.0 / 60.0)
	if match_scene.receiver_player.move_direction.dot(Vector3.FORWARD) < 0.5:
		_fail("The selected receiver must move to meet an incoming pass.")
		return

	match_scene._select_player(9)

	# With no stick input, the selected nearest player should automatically contest a loose ball.
	match_scene.selected_player.global_position = Vector3(8.0, 0.0, 8.0)
	match_scene.home_players[8].global_position = Vector3(30.0, 0.0, 30.0)
	match_scene.home_players[10].global_position = Vector3(20.0, 0.0, 20.0)
	match_ball_body.global_position = Vector3(10.0, 0.0, 10.0)
	match_scene.possession_known = false
	match_scene.joystick_input = Vector2.ZERO
	match_scene._update_player_control()
	var expected_chase: Vector3 = (match_ball_body.global_position - match_scene.selected_player.global_position).normalized()
	if match_scene.selected_player.move_direction.dot(expected_chase) < 0.5:
		_fail("The controlled player must automatically chase a loose ball without joystick input.")
		return

	# Defensive auto-switch should choose the better goal-side interceptor.
	match_scene.selected_player.global_position = Vector3(25.0, 0.0, 15.0)
	match_scene.home_players[8].global_position = Vector3(2.0, 0.0, -3.0)
	match_ball_body.global_position = Vector3(0.0, 0.0, 2.0)
	match_ball_body.linear_velocity = Vector3(0.0, 0.0, 0.0)
	match_scene._auto_switch_to_defender()
	if match_scene.selected_player != match_scene.home_players[8]:
		_fail("Automatic defensive switching must select the best goal-side interceptor.")
		return

	# Sprint must consume stamina while the player is moving.
	var sprint_test_player: MatchPlayer = match_scene.selected_player
	if sprint_test_player == null:
		_fail("A selected player is required for sprint testing.")
		return
	sprint_test_player.move_direction = Vector3(0.0, 0.0, 1.0)
	sprint_test_player.sprinting = true
	var stamina_before_sprint := sprint_test_player.stamina
	sprint_test_player._physics_process(1.0 / 60.0)
	if sprint_test_player.stamina >= stamina_before_sprint:
		_fail("Sprint must activate and consume stamina while moving.")
		return
	sprint_test_player.sprinting = false

	# Winning a tackle must immediately establish visible, moving possession.
	match_scene.selected_player = match_scene.home_players[8]
	match_scene.selected_player.global_position = Vector3.ZERO
	match_scene.selected_player.move_direction = Vector3(0.0, 0.0, 1.0)
	var tackled_opponent: MatchPlayer = match_scene.away_players[8]
	tackled_opponent.global_position = Vector3(0.0, 0.0, 1.0)
	match_ball_body.global_position = Vector3(0.0, 0.45, 0.8)
	match_ball_body.linear_velocity = Vector3.ZERO
	match_scene._claim_ball_for_selected(tackled_opponent)
	if not match_scene.possession_known or not match_scene.home_possession:
		_fail("A successful tackle must immediately transfer possession to the home player.")
		return
	if match_ball_body.global_position.distance_to(match_scene.selected_player.global_position) > 1.2:
		_fail("A successful tackle must bring the ball under the tackler's control.")
		return
	if tackled_opponent.move_direction.length() > 0.5:
		_fail("A tackled opponent must not freeze both players in place.")
		return

	# A moving player should pull the ball along instead of running away from it.
	match_scene.selected_player.move_direction = Vector3(1.0, 0.0, 0.0)
	match_ball_body.global_position = Vector3(0.0, 0.45, 0.0)
	match_ball_body.linear_velocity = Vector3.ZERO
	match_scene._update_dribble_control(0.45)
	await physics_frame
	if match_ball_body.global_position.distance_to(match_scene.selected_player.global_position) > 1.85:
		_fail("The ball must remain within dribbling distance when the player changes direction.")
		return
	match_scene.selected_player.move_direction = Vector3(0.0, 0.0, -1.0)
	match_scene._update_dribble_control(match_ball_body.global_position.distance_to(match_scene.selected_player.global_position))
	await physics_frame
	if match_ball_body.global_position.distance_to(match_scene.selected_player.global_position) > 1.85:
		_fail("The ball must stay controllable after the joystick direction changes again.")
		return

	# Each case: ball position, last touch by home, expected restart, home takes it.
	for case in [[Vector3(20, 0.2, 54), false, "CORNER", true], [Vector3(20, 0.2, 54), true, "GOAL KICK", false],
			[Vector3(-20, 0.2, -54), true, "CORNER", false], [Vector3(-20, 0.2, -54), false, "GOAL KICK", true],
			[Vector3(35, 0.2, 0), false, "KICK-IN", true]]:
		match_ball_body.global_position = case[0]
		match_scene.last_touch_home = case[1]
		match_scene._update_goal_detection()
		if match_scene.restart_kind != case[2] or match_scene.restart_home != case[3]:
			_fail("Wrong restart for %s: %s" % [case, match_scene.restart_kind])
			return
		match_scene._take_restart(false)
		for i in 90:
			await physics_frame
		if match_ball_body.global_position.y < -0.5:
			_fail("Ball fell out of the map after %s" % case[2])
			return

	print("PASS: playable match scene loaded with 22 player bodies, a physics ball, a broadcast camera, and ball-only containment barriers, plus landscape orientation.")
	quit(0)


func _fail(message: String) -> void:
	push_error("Floodlight smoke test failed: " + message)
	quit(1)
