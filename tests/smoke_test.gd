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
	if match_ball_body.collision_mask != 7:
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
	var humanoid_skeleton := controlled_player.get_node_or_null("HumanoidSkeleton") as Skeleton3D
	if humanoid_skeleton == null or humanoid_skeleton.get_bone_count() < 18:
		_fail("Players must have a complete articulated humanoid skeleton.")
		return
	if controlled_player.get_node_or_null("HumanoidSkeleton/HeadMeshAttachment/HeadMesh") == null:
		_fail("Humanoid head mesh is missing from the skeleton.")
		return
	controlled_player.play_action("shoot", 0.48)
	if controlled_player.animation_action != "shoot":
		_fail("Player action animation trigger is missing.")
		return
	controlled_player.start_ragdoll(Vector3(2.5, 2.0, 0.8), 0.30)
	await physics_frame
	await physics_frame
	if not controlled_player.is_ragdolled or controlled_player.ragdoll_simulator == null:
		_fail("Selective physical ragdoll did not start.")
		return
	var physical_spine := controlled_player.ragdoll_bodies.get("Spine") as PhysicalBone3D
	if physical_spine == null or physical_spine.get_bone_id() < 0:
		_fail("Ragdoll spine is not bound to the humanoid skeleton.")
		return
	for frame in 45:
		await physics_frame
	if controlled_player.is_ragdolled:
		_fail("Ragdoll did not recover to normal player control.")
		return
	await physics_frame
	if controlled_player.root_collision_shape != null and controlled_player.root_collision_shape.disabled:
		_fail("Player collision was not restored after ragdoll recovery.")
		return
	controlled_player.play_dive(Vector3(-1, 0, 0))
	if controlled_player.animation_action != "dive":
		_fail("Goalkeeper dive animation trigger is missing.")
		return
	if typeof(controlled_player.get("sprinting")) != TYPE_BOOL or controlled_player.get("stamina") == null:
		_fail("Player sprint and stamina controls are missing.")
		return

	var scene = match_scene
	var player: MatchPlayer = scene.selected_player
	# Sprinting and reversing must keep the ball at the feet, in front.
	for other: MatchPlayer in scene.away_players:
		other.global_position += Vector3(0, 0, 30)
	match_ball_body.global_position = player.global_position + Vector3(0, 0.2, 0.7)
	for direction in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		scene.sprint_held = true
		scene.joystick_input = direction
		for i in 50:
			await physics_frame
		if scene.ball_owner != scene.selected_player or scene._dist(scene.selected_player, match_ball_body) > 1.05:
			_fail("Ball was lost while sprinting and turning.")
			return
	scene.sprint_held = false
	scene.joystick_input = Vector2.ZERO
	# A shot while facing backwards must still travel towards the away goal (+Z).
	scene.selected_player.rotation.y = 0.0
	scene._shoot_ball()
	await physics_frame
	await physics_frame
	if match_ball_body.linear_velocity.z < 5.0:
		_fail("Shot went backwards.")
		return
	# Losing the ball must show the defending buttons.
	scene._reset_positions()
	await physics_frame
	await physics_frame
	if not scene.touch_controls._buttons["TACKLE"].visible or not scene.touch_controls._buttons["PRESS"].visible:
		_fail("Tackle and press must show when the ball is loose.")
		return
	# A pass must be collected by a teammate.
	scene._select_player(9)
	player = scene.selected_player
	match_ball_body.global_position = player.global_position + Vector3(0, 0.2, -0.7)
	player.rotation.y = 0.0
	for i in 5:
		await physics_frame
	scene._pass_ball()
	var mate: MatchPlayer = scene.receiver_player
	for i in 180:
		await physics_frame
		if scene.ball_owner != null and scene.ball_owner != player:
			break
	if mate == null or scene.ball_owner != mate:
		_fail("Pass was not received.")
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
