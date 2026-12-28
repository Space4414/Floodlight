extends SceneTree

func _initialize() -> void:
	call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
	seed(1337)
	var packed_scene := load("res://scenes/main.tscn") as PackedScene
	if packed_scene == null:
		_fail("Main scene could not be loaded.")
		return

	var match_scene := packed_scene.instantiate()
	if match_scene.get_script() != load("res://scripts/match_rules.gd"):
		_fail("Main scene match-rules script did not load.")
		return
	root.add_child(match_scene)
	await process_frame
	var match_menu := match_scene.get_node_or_null("Menu")
	if match_menu == null or not match_menu.has_method("start"):
		_fail("Match menu did not initialize correctly.")
		return
	if match_menu._page != "title" or match_menu._column.get_child_count() < 5:
		_fail("The redesigned Floodlight title screen did not initialize.")
		return
	if match_scene._get_referee_count() != 1:
		_fail("A visible on-pitch referee was not created.")
		return
	# Keep the long legacy gameplay regression deterministic; foul cases are tested directly below.
	match_scene.fouls_enabled = false
	if not match_scene._is_penalty_area(Vector3(0.0, 0.2, 48.0), true):
		_fail("The attacking penalty-area detector missed a valid home-side box position.")
		return
	if match_scene._is_penalty_area(Vector3(0.0, 0.2, 30.0), true):
		_fail("The penalty-area detector incorrectly classified a position outside the box.")
		return

	# Corner roles: near post, central six-yard, far post, penalty spot and edge cover.
	var corner_roles_test_point := Vector3(37.7, 0.2, 57.2)
	var near_run: Vector3 = match_scene._corner_attack_target(2, corner_roles_test_point)
	var central_run: Vector3 = match_scene._corner_attack_target(3, corner_roles_test_point)
	var far_run: Vector3 = match_scene._corner_attack_target(4, corner_roles_test_point)
	var second_ball: Vector3 = match_scene._corner_attack_target(7, corner_roles_test_point)
	if near_run.distance_to(far_run) < 4.0 or central_run.distance_to(near_run) < 1.0 or second_ball.distance_to(central_run) < 5.0:
		_fail("Corner attacking roles collapsed into the same space.")
		return
	if match_scene._corner_defend_target(1, corner_roles_test_point, match_scene.home_players).distance_to(match_scene._corner_defend_target(3, corner_roles_test_point, match_scene.home_players)) < 4.0:
		_fail("Corner defensive near-post and far-post zones overlapped.")
		return
	# Throw-ins create a short option, line option and inside pocket instead of a crowd.
	var throwin_roles_test_point := Vector3(37.7, 0.2, 12.0)
	var throw_short: Vector3 = match_scene._throw_in_attack_target(1, throwin_roles_test_point, 1.0)
	var throw_line: Vector3 = match_scene._throw_in_attack_target(2, throwin_roles_test_point, 1.0)
	var throw_inside: Vector3 = match_scene._throw_in_attack_target(3, throwin_roles_test_point, 1.0)
	if throw_short.distance_to(throw_line) < 3.0 or throw_inside.distance_to(throw_short) < 3.0:
		_fail("Throw-in support options are too clustered.")
		return
	# Goal-kick build-up must split centre-backs, stretch fullbacks and offer midfield outlets.
	var cb_left: Vector3 = match_scene._goal_kick_attack_target(1, true)
	var cb_right: Vector3 = match_scene._goal_kick_attack_target(2, true)
	var fullback_left: Vector3 = match_scene._goal_kick_attack_target(3, true)
	var dm: Vector3 = match_scene._goal_kick_attack_target(5, true)
	if absf(cb_left.x - cb_right.x) < 10.0 or absf(fullback_left.x) < 20.0 or dm.distance_to(cb_left) < 8.0:
		_fail("Goal-kick build-up shape does not provide width and central support.")
		return

	# Direct free kicks build a five-player wall and wait for a manual kick.
	match_scene._start_restart("FREE KICK", true, Vector3(0.0, 0.2, 28.0))
	if match_scene.restart_phase != "READY" or match_scene.restart_taker == null:
		_fail("A direct free kick did not enter its ready-to-take phase.")
		return
	if not match_scene.restart_taker.is_physics_processing():
		_fail("A free-kick taker had physics disabled before the kick.")
		return
	var free_wall_center: Vector3 = match_scene.restart_spot + match_scene.aim * 9.2
	var wall_distance := INF
	for wall_index in range(1, 6):
		wall_distance = minf(wall_distance, match_scene.away_players[wall_index].global_position.distance_to(free_wall_center))
	if wall_distance > 2.0:
		_fail("The free-kick defensive wall was not formed at the regulation distance.")
		return
	match_scene.power = 0.65
	match_scene._take_restart(true)
	if match_scene.restart_kind != "" or match_scene.ball.linear_velocity.length() < 10.0:
		_fail("The direct free kick did not launch a shot.")
		return
	# Penalties place the goalkeeper on the goal line and require a shot input.
	var penalty_spot := Vector3(0.0, 0.2, match_scene.FIELD_HALF_LENGTH - 11.0)
	match_scene._start_restart("PENALTY", true, penalty_spot)
	if match_scene.restart_phase != "READY" or absf(match_scene.away_players[0].global_position.z - (match_scene.FIELD_HALF_LENGTH - 0.12)) > 0.05:
		_fail("Penalty setup did not place the goalkeeper on the goal line.")
		return
	match_scene.power = 0.7
	match_scene._take_restart(true)
	if match_scene.restart_kind != "" or match_scene.ball.linear_velocity.length() < 15.0:
		_fail("Penalty kick did not execute its dedicated shot.")
		return
	match_scene._reset_positions()
	# A foul in the attacking box must award a penalty and summon the referee.
	match_scene.home_players[8].global_position = Vector3(0.0, 0.0, 48.0)
	match_scene.away_players[4].global_position = Vector3(1.0, 0.0, 47.0)
	match_scene._award_foul(match_scene.away_players[4], match_scene.home_players[8])
	if match_scene.restart_kind != "PENALTY" or not match_scene.referee_marker.visible:
		_fail("A foul in the box did not produce a penalty decision and referee signal.")
		return
	match_scene._reset_positions()
	match_menu.call("start", 1)
	if not match_scene.get_tree().paused:
		_fail("Match must remain paused until the kickoff confirmation.")
		return
	match_menu.call("_kickoff")
	var initial_stats: Dictionary = match_scene._build_match_stats()
	if not initial_stats.has("home_shots") or not initial_stats.has("home_possession"):
		_fail("Match statistics were not initialized.")
		return
	match_menu.show_match_details(initial_stats)
	if match_menu._page != "details":
		_fail("Match Details screen did not open.")
		return
	match_menu.show_pause()
	if match_menu._page != "pause":
		_fail("Match Details did not return to the pause menu.")
		return
	match_menu.call("_cycle_tactic")
	if match_scene.home_tactic != "ATTACKING" or match_menu._tactic != "ATTACKING":
		_fail("Pause-menu tactic selection did not activate attacking mode.")
		return
	var tactic_player: MatchPlayer = match_scene.home_players[6]
	match_scene.ball.global_position = Vector3(0.0, 0.2, 18.0)
	match_scene.home_tactic = "BALANCED"
	var balanced_target: Vector3 = match_scene._home_support_target(tactic_player, 6)
	match_scene.home_tactic = "DEFENSIVE"
	var defensive_target: Vector3 = match_scene._home_support_target(tactic_player, 6)
	match_scene.home_tactic = "ATTACKING"
	var attacking_target: Vector3 = match_scene._home_support_target(tactic_player, 6)
	if not (attacking_target.z > balanced_target.z and defensive_target.z < balanced_target.z):
		_fail("Attacking and defensive tactics did not change the support line.")
		return
	match_scene.home_tactic = "BALANCED"
	match_menu.call("_resume")
	if match_scene.get_tree().paused:
		_fail("Kick-off confirmation did not unpause the match.")
		return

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
	for player: MatchPlayer in match_scene.home_players + match_scene.away_players:
		if player.collision_layer != 1 or player.collision_mask != 5:
			_fail("Players must retain physical contacts with the pitch and other players.")
			return
	if west_barrier.collision_layer != 2 or east_barrier.collision_layer != 2:
		_fail("Containment barriers must not block player movement.")
		return
	if int(ProjectSettings.get_setting("display/window/handheld/orientation")) != DisplayServer.SCREEN_LANDSCAPE:
		_fail("Android project orientation must be landscape.")
		return

	if match_scene.get_node_or_null("Stadium") == null:
		_fail("Stadium scene is missing.")
		return
	match_scene._apply_game_settings("LOW", false, true, true)
	if match_scene.get_node("Stadium").visible or Engine.max_fps != 30:
		_fail("Low-end graphics/FPS settings were not applied.")
		return
	match_scene._apply_game_settings("LOW", true, false, true)
	if not match_scene.get_node("Stadium").visible or Engine.max_fps != 60:
		_fail("Graphics settings did not restore stadium and frame cap.")
		return
	if match_scene.touch_controls._buttons.get("PAUSE") == null:
		_fail("Pause button is missing from the touch layout.")
		return
	if controlled_player.get_script() == null:
		_fail("Match player controller script is missing.")
		return
	controlled_player.set_lite(false)
	await process_frame
	var rig := controlled_player.get_node_or_null("Model/XBot/Skeleton3D") as Skeleton3D
	var xbot_player := controlled_player.get_node_or_null("Model/XBot/AnimationPlayer") as AnimationPlayer
	if rig == null or rig.get_bone_count() < 60:
		_fail("Players need the imported X Bot humanoid skeleton.")
		return
	if xbot_player == null or xbot_player.get_animation_list().size() < 54:
		_fail("The shared X Bot animation library must contain all 54 clips.")
		return
	if not xbot_player.has_animation("floodlight_jog_forward") or not xbot_player.has_animation("floodlight_goalkeeper_diving_save"):
		_fail("The X Bot locomotion or goalkeeper clips are missing.")
		return
	if absf(controlled_player._xbot_transition_blend("floodlight_jog_forward", "floodlight_jog_strafe_left") - 0.30) > 0.001:
		_fail("Locomotion-to-locomotion transitions are not using the smooth blend window.")
		return
	if absf(controlled_player._xbot_transition_blend("floodlight_jog_forward", "floodlight_kick_soccerball") - 0.13) > 0.001:
		_fail("Locomotion-to-kick transitions are not using the responsive blend window.")
		return
	if controlled_player._xbot_transition_blend("floodlight_soccer_trip", "floodlight_standing_up") < 0.15:
		_fail("Fall-to-recovery transitions are not blended.")
		return
	if controlled_player._xbot_movement_threshold("floodlight_jog_forward") >= controlled_player._xbot_movement_threshold("floodlight_offensive_idle"):
		_fail("Locomotion hysteresis is not preventing idle/jog flicker.")
		return

	# The in-game Animation Lab must expose the full imported library and
	# report the real gameplay mappings without changing match animation logic.
	if not match_menu.has_signal("animation_gallery_requested"):
		_fail("The main menu does not expose the Animation Lab.")
		return
	var gallery_script = load("res://scripts/animation_gallery.gd")
	if gallery_script == null:
		_fail("Animation Lab script could not be loaded.")
		return
	var gallery = gallery_script.new()
	root.add_child(gallery)
	await process_frame
	if gallery.get_clip_count() < 54:
		_fail("Animation Lab loaded only %d clips; expected all 54 imported animations." % gallery.get_clip_count())
		return
	if gallery.get_action_audit_count() < 25:
		_fail("Gameplay action audit is missing expected action mappings.")
		return
	if gallery.get_gameplay_usage("floodlight_kick_soccerball") != "Pass and through pass":
		_fail("Animation Lab did not identify the live pass animation mapping.")
		return
	if gallery.get_gameplay_usage("floodlight_jog_forward").begins_with("Gallery only"):
		_fail("Animation Lab did not identify the live forward locomotion mapping.")
		return
	gallery._switch_view("audit")
	if String(gallery._selected_action.get("action", "")) != "Outfield idle":
		_fail("Gameplay audit did not select its first action.")
		return
	gallery._step_action(1)
	if String(gallery._selected_action.get("action", "")) != "Goalkeeper idle":
		_fail("Gameplay audit Previous/Next navigation lost its selected action.")
		return
	gallery._switch_view("clips")
	gallery.queue_free()
	await process_frame

	# The smart-motion overlay must procedurally react to the live ball without
	# replacing the shared Mixamo animation library.
	controlled_player.ball = match_ball_body
	match_ball_body.global_position = controlled_player.global_position + Vector3(3.5, 0.4, 1.0)
	var head_bone := rig.find_bone("mixamorig_Head")
	controlled_player._clear_smart_motion_overlay()
	var head_before := rig.get_bone_pose_rotation(head_bone)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	var head_during := rig.get_bone_pose_rotation(head_bone)
	if not controlled_player.smart_motion_enabled or not controlled_player.smart_motion_active:
		_fail("The context-aware procedural smart-motion layer did not activate.")
		return
	if head_before.angle_to(head_during) < 0.001:
		_fail("The procedural head tracking did not react to the ball target.")
		return
	controlled_player._clear_smart_motion_overlay()
	if controlled_player.smart_motion_active or rig.get_bone_pose_rotation(head_bone).angle_to(head_before) > 0.001:
		_fail("The procedural pose overlay did not restore its animation base pose.")
		return
	if not controlled_player._smart_bone_indices.has("mixamorig_Head"):
		_fail("X Bot bone indices were not cached for runtime animation updates.")
		return
	# Distant outfielders keep their authored clip but skip unnecessary live IK.
	controlled_player.is_user_controlled = false
	match_ball_body.global_position = controlled_player.global_position + Vector3(20.0, 0.4, 0.0)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	if controlled_player.smart_motion_active:
		_fail("Distant off-ball players should skip the expensive procedural overlay.")
		return
	controlled_player.is_user_controlled = true
	match_ball_body.global_position = controlled_player.global_position + Vector3(3.5, 0.4, 1.0)
	match_ball_body.global_position = Vector3(0.0, 0.45, 0.0)
	var ik_hip := rig.find_bone("mixamorig_LeftUpLeg")
	var ik_knee := rig.find_bone("mixamorig_LeftLeg")
	var hip_before_ik := rig.get_bone_pose_rotation(ik_hip)
	var knee_before_ik := rig.get_bone_pose_rotation(ik_knee)
	controlled_player._smart_solve_leg_ik("mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", controlled_player.global_position + Vector3(0.65, 0.08, 0.45), 0.8)
	var ik_changed := hip_before_ik.angle_to(rig.get_bone_pose_rotation(ik_hip)) > 0.001 or knee_before_ik.angle_to(rig.get_bone_pose_rotation(ik_knee)) > 0.001
	if not ik_changed:
		_fail("Two-joint procedural leg IK did not adjust the leg toward its contact target.")
		return
	controlled_player._clear_smart_motion_overlay()
	if hip_before_ik.angle_to(rig.get_bone_pose_rotation(ik_hip)) > 0.001 or knee_before_ik.angle_to(rig.get_bone_pose_rotation(ik_knee)) > 0.001:
		_fail("Leg IK did not restore the original animated pose.")
		return

	# Separation forces are computed once per physics frame, with symmetric
	# pair contributions so player avoidance remains consistent.
	var separation_a: MatchPlayer = home_team.get_node("Player_10")
	var separation_b: MatchPlayer = away_team.get_node("Player_10")
	var separation_test_index := 0
	for test_player: MatchPlayer in match_scene.home_players + match_scene.away_players:
		test_player.global_position = Vector3(30.0 + separation_test_index * 3.0, 0.0, 30.0)
		separation_test_index += 1
	separation_a.global_position = Vector3.ZERO
	separation_b.global_position = Vector3(1.0, 0.0, 0.0)
	match_scene._separation_cache_frame = -1
	var separation_force_a: Vector3 = match_scene._get_player_separation(separation_a)
	var separation_force_b: Vector3 = match_scene._get_player_separation(separation_b)
	if separation_force_a.x >= 0.0 or separation_force_b.x <= 0.0:
		_fail("Cached player separation did not preserve pairwise avoidance directions.")
		return
	match_scene._separation_cache_frame = -1
	match_scene._reset_positions()

	# A grounded pass should plant the support foot beside the ball without
	# replacing the authored kick animation.
	match_ball_body.global_position = controlled_player.global_position + Vector3(0.0, 0.2, 0.9)
	match_ball_body.linear_velocity = Vector3.ZERO
	controlled_player.play_action("pass", 0.42)
	var support_hip := rig.find_bone("mixamorig_LeftUpLeg")
	var support_knee := rig.find_bone("mixamorig_LeftLeg")
	var support_hip_before := rig.get_bone_pose_rotation(support_hip)
	var support_knee_before := rig.get_bone_pose_rotation(support_knee)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	var support_foot_planted := support_hip_before.angle_to(rig.get_bone_pose_rotation(support_hip)) > 0.001 or support_knee_before.angle_to(rig.get_bone_pose_rotation(support_knee)) > 0.001
	if not support_foot_planted:
		_fail("Pass action did not procedurally position the support foot.")
		return
	controlled_player._clear_smart_motion_overlay()
	if support_hip_before.angle_to(rig.get_bone_pose_rotation(support_hip)) > 0.001 or support_knee_before.angle_to(rig.get_bone_pose_rotation(support_knee)) > 0.001:
		_fail("Support-foot IK did not restore the kick animation pose.")
		return

	# Shielding and tackling must produce different live body responses.
	match_ball_body.global_position = controlled_player.global_position + Vector3(0.35, 0.25, 0.85)
	controlled_player.play_action("shield", 0.5)
	var spine_bone := rig.find_bone("mixamorig_Spine")
	var spine_before_shield := rig.get_bone_pose_rotation(spine_bone)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	if spine_before_shield.angle_to(rig.get_bone_pose_rotation(spine_bone)) < 0.001:
		_fail("Shield action did not engage its protective body posture.")
		return
	controlled_player._clear_smart_motion_overlay()
	controlled_player.play_action("tackle", 0.5)
	var hips_bone := rig.find_bone("mixamorig_Hips")
	var hips_before_tackle := rig.get_bone_pose_rotation(hips_bone)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	if hips_before_tackle.angle_to(rig.get_bone_pose_rotation(hips_bone)) < 0.001:
		_fail("Tackle action did not engage its context-aware bracing posture.")
		return
	controlled_player._clear_smart_motion_overlay()

	# Jog cycles must lock the stance foot in world space and alternate feet.
	controlled_player._play_xbot_clip("jog_forward", true)
	controlled_player.animation_action = "idle"
	controlled_player.velocity = Vector3(3.0, 0.0, 0.0)
	controlled_player._clip_time = 0.08
	controlled_player._smart_apply_gait_foot_lock(1.0)
	if not controlled_player._smart_left_foot_planted:
		_fail("Locomotion did not lock the left foot during its stance phase.")
		return
	var left_anchor: Vector3 = controlled_player._smart_left_foot_anchor
	controlled_player._clip_time = controlled_player._xbot_clip_length(controlled_player.xbot_current_clip) * 0.76
	controlled_player._smart_apply_gait_foot_lock(1.0)
	if controlled_player._smart_left_foot_planted or not controlled_player._smart_right_foot_planted:
		_fail("Gait foot locking did not alternate to the right stance foot.")
		return
	if absf(left_anchor.y - (controlled_player.global_position.y + 0.055)) > 0.01:
		_fail("Gait foot lock did not anchor the foot to pitch height.")
		return
	controlled_player._clear_smart_motion_overlay()
	controlled_player.velocity = Vector3.ZERO

	# Goalkeeper anticipation should react asymmetrically to a ball approaching
	# from one side, before a dive action begins.
	controlled_player.is_goalkeeper = true
	match_ball_body.global_position = controlled_player.global_position + Vector3(2.0, 0.9, -3.0)
	controlled_player._play_xbot_clip("goalkeeper_idle", true)
	var keeper_spine := rig.find_bone("mixamorig_Spine")
	var keeper_spine_before := rig.get_bone_pose_rotation(keeper_spine)
	controlled_player._apply_smart_motion(1.0 / 60.0)
	if keeper_spine_before.angle_to(rig.get_bone_pose_rotation(keeper_spine)) < 0.001:
		_fail("Goalkeeper stance did not anticipate the incoming ball lane.")
		return
	controlled_player._clear_smart_motion_overlay()
	controlled_player.is_goalkeeper = false
	controlled_player._play_xbot_clip("offensive_idle", true)

	if rig.get_bone_global_pose(rig.find_bone("mixamorig_Head")).origin.y < 1.4:
		_fail("X Bot bones are collapsed; the model would display wrongly.")
		return
	controlled_player.play_action("pass", 0.12)
	if not String(xbot_player.current_animation).contains("kick_soccerball"):
		_fail("Pass actions are not selecting the Mixamo kick animation.")
		return
	controlled_player.play_reaction("celebrate", 0.45)
	if controlled_player.reaction_kind != "celebrate":
		_fail("Full player rig did not start a contextual celebration reaction.")
		return
	for frame in 60:
		await physics_frame
	if not controlled_player.reaction_kind.is_empty():
		_fail("Full player rig did not finish its timed celebration reaction.")
		return
	controlled_player.start_ragdoll(Vector3(2.5, 0.0, 0.8), 0.9)
	for frame in 55:
		await physics_frame
	if not controlled_player.is_ragdolled or rig.get_bone_global_pose(rig.find_bone("mixamorig_Head")).origin.y > 0.9:
		_fail("The trip clip did not take the player to the ground.")
		return
	var hips := rig.get_bone_pose_position(rig.find_bone("mixamorig_Hips"))
	if Vector2(hips.x, hips.z).length() > 0.2:
		_fail("The animation is carrying the body away from its player.")
		return
	for frame in 200:
		await physics_frame
	if controlled_player.is_ragdolled:
		_fail("Player did not get back up.")
		return
	# Lite mode uses the low-poly body with the baked Mixamo moves, then switches back.
	controlled_player.set_lite(true)
	controlled_player.play_action("dive", 0.75)
	for frame in 70:
		await physics_frame
	var lite := controlled_player.get_node_or_null("Model/HumanoidSkeleton") as Skeleton3D
	if lite == null or not controlled_player.lite_mode or lite.get_bone_global_pose(lite.find_bone("Head")).origin.y > 1.1:
		_fail("Lite model did not play the baked dive.")
		return
	if lite.get_bone_count() != 23:
		_fail("Lite player rig must expose the complete 23-bone structure.")
		return
	for required_bone in ["Chest", "Neck", "ClavL", "ShoulderL", "HandL", "ClavR", "ShoulderR", "HandR", "ToeL", "ToeR"]:
		if lite.find_bone(required_bone) < 0:
			_fail("Lite player rig is missing bone: " + required_bone)
			return
	controlled_player.play_reaction("frustrated", 0.4)
	if controlled_player.reaction_kind != "frustrated":
		_fail("Lite player rig did not start a contextual frustration reaction.")
		return
	for frame in 30:
		await physics_frame
	if not controlled_player.reaction_kind.is_empty():
		_fail("Lite player rig did not finish its timed frustration reaction.")
		return
	controlled_player.set_lite(false)
	await process_frame
	if typeof(controlled_player.get("sprinting")) != TYPE_BOOL or controlled_player.get("stamina") == null:
		_fail("Player sprint and stamina controls are missing.")
		return

	var scene = match_scene
	var player: MatchPlayer = scene.selected_player
	# Sprinting and reversing must keep the ball at the feet, in front.
	scene._reset_positions()
	scene._select_player(9)
	player = scene.selected_player
	for other: MatchPlayer in scene.away_players:
		other.global_position += Vector3(0, 0, 30)
	match_ball_body.global_position = player.global_position + Vector3(0, 0.2, 0.7)
	scene._give_ball(player)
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
	if scene.selected_player != mate:
		_fail("Smart switching must select the intended receiver immediately on the pass.")
		return

	# An opponent gaining possession selects the closest available home defender.
	scene._reset_positions()
	var away_carrier: MatchPlayer = scene.away_players[4]
	var expected_defender: MatchPlayer = scene._nearest_outfield_player(scene.home_players, away_carrier.global_position)
	scene._give_ball(away_carrier)
	if expected_defender == null or scene.selected_player != expected_defender:
		_fail("Smart switching did not select the nearest defender when the opponent gained possession.")
		return

	# A loose ball selects the home player with the quickest predicted arrival.
	scene._reset_positions()
	var loose_target: MatchPlayer = scene.home_players[5]
	for i in range(1, scene.home_players.size()):
		if i != 5:
			scene.home_players[i].global_position = Vector3(25.0 + i, 0.0, 25.0)
	loose_target.global_position = Vector3.ZERO
	scene._select_player(9)
	match_ball_body.linear_velocity = Vector3.ZERO
	match_ball_body.global_position = loose_target.global_position + Vector3(0.0, 0.2, 1.2)
	scene._smart_switch_to_loose_ball()
	if scene.selected_player != loose_target:
		_fail("Smart switching did not select the best-positioned player for a loose ball.")
		return

	# A player switch must ease the camera target instead of snapping to the new player.
	var camera_before_switch: Vector3 = scene.camera.global_position
	scene._select_player(8)
	if scene._camera_switch_blend != 0.0:
		_fail("Camera switch transition did not reset its blend.")
		return
	scene._update_camera(1.0 / 60.0)
	if scene._camera_switch_blend >= 1.0 or scene.camera.global_position.distance_to(camera_before_switch) > 3.0:
		_fail("Camera jumped when control switched to another player.")
		return

	# Broadcast camera keeps the ball and selected player in a smooth shared frame.
	scene._on_camera_height_changed(38.0)
	scene._update_camera(1.0)
	if absf(scene.camera.global_position.y - 38.0) > 0.5:
		_fail("Camera height setting did not update the camera position.")
		return
	if scene.camera.fov < 38.0 or scene.camera.fov > 49.0:
		_fail("Broadcast camera dynamic zoom moved outside its safe field of view.")
		return

	# Goal replay records both team transforms and the active Mixamo clip state.
	scene._goal_replay_buffer.clear()
	scene._capture_goal_replay_frame(true)
	match_ball_body.global_position += Vector3(0.5, 0.0, 0.0)
	scene._capture_goal_replay_frame(true)
	if scene._goal_replay_buffer.size() != 2:
		_fail("Goal replay did not capture a rolling pair of match snapshots.")
		return
	if scene._goal_replay_buffer[0]["players"].size() != 22 or scene._goal_replay_buffer[0]["clips"].size() != 22:
		_fail("Goal replay snapshots must preserve all 22 players and their animation states.")
		return
	if not scene._begin_goal_replay():
		_fail("Goal replay did not start from its recorded snapshots.")
		return
	for frame in 12:
		await physics_frame
	if scene._goal_replay_active:
		_fail("Short replay playback did not finish and restore the live match.")
		return
	if controlled_player.is_physics_processing() == false:
		_fail("Player physics was not restored after replay playback.")
		return
	if scene.touch_controls._camera_slider == null:
		_fail("Camera height slider is missing from the touch controls.")
		return
	if scene.scoreboard_label == null or not scene.scoreboard_layer.visible:
		_fail("The live match scoreboard did not initialize.")
		return
	if not scene.scoreboard_label.text.contains("RED") or not scene.scoreboard_label.text.contains("BLUE"):
		_fail("The scoreboard must show both teams and the match clock.")
		return

	# A goal must prepare a centre restart for the team that conceded.
	scene._prepare_center_kickoff(true)
	if scene.restart_kind != "KICKOFF" or scene.restart_taker != scene.home_players[9]:
		_fail("A goal did not prepare a proper centre-circle kickoff for the conceding team.")
		return
	if scene.ball.global_position.distance_to(Vector3(0.0, 0.2, 0.0)) > 0.01:
		_fail("Kickoff ball was not placed on the centre spot.")
		return
	scene.pass_requested = false
	scene.shoot_requested = false
	scene._update_restart(1.0)
	if scene.restart_kind != "KICKOFF":
		_fail("The user's kickoff was taken automatically without input.")
		return

	# Home goal kicks also wait for user input instead of auto-releasing.
	scene._start_restart("GOAL KICK", true, Vector3(0.0, 0.2, -scene.FIELD_HALF_LENGTH + 5.5))
	if scene.restart_taker != scene.home_players[0] or scene.selected_player != scene.home_players[0]:
		_fail("A home goal kick did not assign the goalkeeper as the controlled taker.")
		return
	scene.pass_requested = false
	scene.shoot_requested = false
	scene._update_restart(2.0)
	if scene.restart_kind != "GOAL KICK":
		_fail("A home goal kick was taken automatically.")
		return
	scene.pass_requested = true
	scene._update_restart(1.0 / 60.0)
	if scene.restart_kind != "" or scene.ball.linear_velocity.y <= 0.0:
		_fail("User input did not release the manual goal kick.")
		return

	# Home goalkeeper distribution is manual: no delayed AI release, then a
	# charged PASS becomes a lofted throw and SHOOT becomes a long punt.
	scene.restart_kind = ""
	scene._give_ball(scene.home_players[0])
	if scene.selected_player != scene.home_players[0]:
		_fail("Catching the ball did not hand control to the home goalkeeper.")
		return
	scene.owned_time = 3.0
	scene._play_owner(scene.home_players[0])
	if scene.ball_owner != scene.home_players[0]:
		_fail("The home goalkeeper released the ball automatically.")
		return
	scene.aim = Vector3(0.25, 0.0, 1.0).normalized()
	scene.power = 0.7
	scene._pass_ball()
	if scene.ball_owner != null or scene.ball.freeze or scene.ball.linear_velocity.y <= 0.0:
		_fail("Manual goalkeeper throw did not release a controllable lofted pass.")
		return
	scene._give_ball(scene.home_players[0])
	scene.aim = Vector3(0.0, 0.0, 1.0)
	scene.power = 0.8
	scene._shoot_ball()
	if scene.ball_owner != null or scene.ball.linear_velocity.length() < 15.0:
		_fail("Manual goalkeeper punt was not released with user-selected power.")
		return

	# A shot with the stick held to a corner must bend in flight.
	match_scene._reset_positions()
	await physics_frame
	match_scene._select_player(9)
	match_ball_body.global_position = Vector3(0, 0.15, 30)
	match_scene.ball_owner = null
	match_ball_body.freeze = false
	match_scene.joystick_input = Vector2(0, -1)
	match_scene.power = 0.8
	match_scene._shoot_ball()
	await physics_frame
	var start_x := match_ball_body.linear_velocity.x
	for i in 20:
		await physics_frame
	match_scene.joystick_input = Vector2.ZERO
	if not (start_x - match_ball_body.linear_velocity.x) * signf(start_x) > 0.5:
		_fail("Shot did not curl back: %s %s" % [start_x, match_ball_body.linear_velocity.x])
		return

	# Flicking up on Pass and Through must select the lofted kicks.
	var pads = match_scene.touch_controls
	match_scene._reset_positions()
	await physics_frame
	for entry in [["PASS", "LOB"], ["THROUGH", "LOB THRU"], ["SHOOT", "chip"]]:
		pads.set_defending_state(false)
		var pad: Control = pads._buttons[entry[0]]
		var centre: Vector2 = pad.position + pad.size * 0.5
		pads._touch(1, centre, true)
		pads._drag(1, centre + Vector2(0, -90))
		if match_scene.charging != entry[1]:
			_fail("Flicking up on %s gave %s" % [entry[0], match_scene.charging])
			return
		pads._touch(1, centre + Vector2(0, -90), false)
	# The editor must move a button, then restore it.
	pads.open_editor()
	var start: Vector2 = pads._buttons["PASS"].position
	pads._touch(2, start + pads._buttons["PASS"].size * 0.5, true)
	pads._drag(2, Vector2(600, 400))
	pads._touch(2, Vector2(600, 400), false)
	if pads._buttons["PASS"].position.distance_to(start) < 50.0:
		_fail("Layout editor did not move the button.")
		return
	pads.reset_layout()
	pads.close_editor()

	# Lofted and through passes must reach the intended team-mate.
	for kind in ["THROUGH", "LOB", "LOB THRU"]:
		match_scene._reset_positions()
		await physics_frame
		match_scene._select_player(9)
		var passer: CharacterBody3D = match_scene.selected_player
		for other in match_scene.away_players:
			other.global_position = Vector3(-36, 0, other.global_position.z)
		match_scene._give_ball(passer)
		match_scene.aim = Vector3(1, 0, 0.3).normalized()
		match_scene.power = 0.4
		match_scene._pass_ball(kind)
		var runner = match_scene.receiver_player
		if runner == null:
			_fail("%s found no receiver." % kind)
			return
		var marked := false
		for i in 300:
			await physics_frame
			marked = marked or match_scene.landing_marker.visible
			if match_scene.ball_owner != null:
				break
		if match_scene.ball_owner != runner:
			_fail("%s was not received." % kind)
			return
		if marked != kind.begins_with("LOB"):
			_fail("%s landing marker is wrong." % kind)
			return

	# Set pieces must be approached naturally instead of snapping the taker
	# or the supporting players into their restart positions.
	scene._reset_positions()
	var corner_role_geometry_probe := Vector3(scene.FIELD_HALF_WIDTH - 0.3, 0.2, scene.FIELD_HALF_LENGTH - 0.3)
	scene.ball.global_position = corner_role_geometry_probe
	var corner_taker: MatchPlayer = scene._closest_outfield_player(scene.home_players)
	var corner_start := corner_taker.global_position
	scene._start_restart("CORNER", true, corner_role_geometry_probe)
	if scene.restart_phase != "APPROACH" or corner_taker.global_position.distance_to(corner_start) > 0.01:
		_fail("Corner taker was teleported instead of approaching the ball.")
		return
	for i in 900:
		await physics_frame
		if scene.restart_phase == "READY":
			break
	if scene.restart_phase != "READY" or corner_taker.global_position.distance_to(scene.restart_spot) > 2.2:
		_fail("Corner approach failed: phase=%s start=%s taker=%s spot=%s gap=%s move=%s velocity=%s selected=%s physics=%s floor=%s collisions=%s layer=%s mask=%s" % [scene.restart_phase, corner_start, corner_taker.global_position, scene.restart_spot, corner_taker.global_position.distance_to(scene.restart_spot), corner_taker.move_direction, corner_taker.velocity, scene.restart_taker == corner_taker, corner_taker.is_physics_processing(), corner_taker.is_on_floor(), corner_taker.get_slide_collision_count(), corner_taker.collision_layer, corner_taker.collision_mask])
		return
	scene._take_restart(false)
	if scene.restart_kind != "":
		_fail("Corner restart did not return to live play.")
		return

	# A throw-in player runs to the ball, picks it up, and waits with it held
	# before the user can release the throw.
	scene._reset_positions()
	var ai_throw_spot := Vector3(scene.FIELD_HALF_WIDTH - 0.2, 0.2, 5.0)
	scene._start_restart("KICK-IN", true, ai_throw_spot)
	var throw_taker: MatchPlayer = scene.restart_taker
	for i in 420:
		await physics_frame
		if scene.restart_phase == "READY":
			break
	if scene.restart_phase != "READY" or not scene.restart_ball_held:
		_fail("Throw-in did not complete its ball-retrieval sequence.")
		return
	# Let the ball finish its short, visible hand-attachment blend.
	for i in 20:
		await physics_frame
	if scene.ball.global_position.y < 1.0 or scene.ball.global_position.distance_to(throw_taker.global_position) > 2.0:
		_fail("Throw-in ball was not visibly held by the taker.")
		return
	scene.aim = Vector3(-1.0, 0.0, 0.0)
	scene.power = 0.55
	scene._take_restart(false)
	if scene.restart_kind != "" or scene.ball.freeze or scene.ball.linear_velocity.y <= 0.0:
		_fail("Throw-in did not release the ball into live play.")
		return

	# Each case: ball position, last touch by home, expected restart, home takes it.
	for case in [[Vector3(20, 0.2, 59), false, "CORNER", true], [Vector3(20, 0.2, 59), true, "GOAL KICK", false],
			[Vector3(-20, 0.2, -59), true, "CORNER", false], [Vector3(-20, 0.2, -59), false, "GOAL KICK", true],
			[Vector3(39, 0.2, 0), false, "KICK-IN", true]]:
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
