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

	if controlled_player.get_script() == null:
		_fail("Match player controller script is missing.")
		return

	print("PASS: playable match scene loaded with 22 player bodies, a physics ball, a broadcast camera, and ball containment barriers.")
	quit(0)


func _fail(message: String) -> void:
	push_error("Floodlight smoke test failed: " + message)
	quit(1)
