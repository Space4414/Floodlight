extends "res://scripts/main.gd"
## Match rules: one clear ball owner, aiming, assists, restarts and a sideline camera.

const APRON := 8.0
const CAMERA_OFFSET := Vector3(-36.0, 31.0, 0.0)
const Stadium = preload("res://scripts/stadium.gd")
const Menu = preload("res://scripts/menu.gd")
const AnimationGallery = preload("res://scripts/animation_gallery.gd")

var restart_kind := ""
var restart_home := true
var restart_taker: MatchPlayer
var restart_timer := 0.0
var restart_phase := ""
var restart_spot := Vector3.ZERO
var restart_ball_held := false
var setpiece_followup_kind := ""
var setpiece_followup_home := true
var setpiece_followup_timer := 0.0
var last_touch_home := true
var referee: Node3D
var referee_marker: Label3D
var referee_target := Vector3.ZERO
var referee_whistle_timer := 0.0
var foul_cooldown := 0.0
var fouls_enabled := true
var player_foul_counts: Dictionary = {}
var yellow_cards: Dictionary = {}
var red_cards: Dictionary = {}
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
var difficulty := 1
var loose_time := 0.0
# Sideways bend and downward dip (m/s²) still acting on the ball in flight.
var spin := Vector3.ZERO
var shot_style := "shoot"
var lofted := false
var landing := Vector3.ZERO
var landing_marker: MeshInstance3D
var menu: CanvasLayer
var animation_gallery: CanvasLayer
var _gallery_return_page := "title"
var smart_switch_pending := false
var camera_height := 31.0
var camera_settings := ConfigFile.new()
var stadium_instance: Node3D
var graphics_quality := "LOW"
var stadium_enabled := true
var fps_optimization := true
var adaptive_controls := true
var match_started := false
var scoreboard_layer: CanvasLayer
var scoreboard_label: Label
var match_elapsed_seconds := 0.0
var half_duration_seconds := 300.0
var match_half := 1
var _half_time_pending := false
var _full_time_reached := false
var _ai_update_accumulator := 0.0
const AI_UPDATE_INTERVAL := 1.0 / 30.0
var _camera_focus := Vector3.ZERO
var _camera_focus_initialized := false
var _camera_switch_blend := 1.0
var _pending_kickoff_home := false
var _scoreboard_last_text := ""

# A compact rolling buffer records transforms and authored animation times,
# not a second physics simulation. 15 Hz is enough for smooth interpolated playback.
const GOAL_REPLAY_SAMPLE_INTERVAL := 1.0 / 15.0
const GOAL_REPLAY_BUFFER_SECONDS := 7.2
const GOAL_REPLAY_SPEED := 0.72
var _goal_replay_buffer: Array[Dictionary] = []
var _goal_replay_capture_accumulator := 0.0
var _goal_replay_frames: Array[Dictionary] = []
var _goal_replay_active := false
var _goal_replay_elapsed := 0.0
var _goal_replay_duration := 0.0
var _goal_replay_goal_position := Vector3.ZERO
var _goal_replay_saved_fov := 42.0
var _goal_replay_controls_were_visible := false
var _last_shooter: MatchPlayer
var _last_shot_time := -100.0
var match_stats := {
	"home_passes": 0, "away_passes": 0,
	"home_passes_completed": 0, "away_passes_completed": 0,
	"home_shots": 0, "away_shots": 0,
	"home_tackles": 0, "away_tackles": 0,
	"home_saves": 0, "away_saves": 0,
	"home_possession": 0.0, "away_possession": 0.0
}


func _ready() -> void:
	super()
	# The ball never collides with bodies; control is decided in _update_possession.
	ball.collision_layer = 0
	ball.collision_mask = 3
	stadium_instance = Stadium.new()
	stadium_instance.name = "Stadium"
	add_child(stadium_instance)
	_create_referee()
	var settings_error := camera_settings.load("user://floodlight_settings.cfg")
	if settings_error == OK:
		camera_height = clampf(float(camera_settings.get_value("camera", "height", 31.0)), 22.0, 44.0)
	graphics_quality = str(camera_settings.get_value("graphics", "quality", "LOW"))
	stadium_enabled = bool(camera_settings.get_value("graphics", "stadium", true))
	fps_optimization = bool(camera_settings.get_value("performance", "smooth_mode", true))
	adaptive_controls = bool(camera_settings.get_value("controls", "adaptive", true))
	touch_controls.camera_height_changed.connect(_on_camera_height_changed)
	touch_controls.pause_pressed.connect(_pause_match)
	touch_controls.set_adaptive_layout(adaptive_controls)
	touch_controls.set_camera_height(camera_height)
	_create_guides()
	_create_scoreboard()
	touch_controls.pass_released.connect(_release.bind("pass"))
	touch_controls.shoot_released.connect(_release.bind("shoot"))
	touch_controls.kick_pressed.connect(_on_kick_pressed)
	touch_controls.kick_released.connect(_release)
	touch_controls.kick_flicked.connect(_on_kick_flicked)
	touch_controls.switch_flicked.connect(_switch_towards)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.25
	landing_marker = MeshInstance3D.new()
	landing_marker.mesh = torus
	landing_marker.material_override = _make_material(Color(1.0, 0.2, 0.55))
	landing_marker.scale.y = 0.15
	landing_marker.visible = false
	add_child(landing_marker)
	_face_forward()
	_merge_scenery()
	menu = Menu.new()
	menu.name = "Menu"
	menu.started.connect(_on_match_start)
	menu.second_half_requested.connect(_begin_second_half)
	menu.return_title_requested.connect(_return_to_title)
	menu.kickoff_requested.connect(_begin_kickoff)
	menu.resumed.connect(_resume_match)
	menu.settings_changed.connect(_apply_game_settings)
	menu.quit_to_title.connect(_return_to_title)
	menu.match_details_requested.connect(_show_match_details)
	menu.tactic_changed.connect(_set_home_tactic)
	menu.animation_gallery_requested.connect(_open_animation_gallery)
	add_child(menu)
	menu.customize_requested.connect(_customize_controls)
	menu.lite_changed.connect(_apply_lite)
	menu.lite_players = bool(camera_settings.get_value("graphics", "lite_models", true))
	_apply_lite(menu.lite_players)
	touch_controls.editor_closed.connect(_close_customize)
	menu.configure_settings(graphics_quality, stadium_enabled, fps_optimization, adaptive_controls)
	touch_controls.visible = false
	_apply_game_settings(graphics_quality, stadium_enabled, fps_optimization, adaptive_controls)
	get_tree().paused = true


func _open_animation_gallery() -> void:
	_gallery_return_page = menu.get_page()
	menu.visible = false
	if animation_gallery == null:
		animation_gallery = AnimationGallery.new()
		animation_gallery.name = "AnimationGallery"
		animation_gallery.closed.connect(_close_animation_gallery)
		add_child(animation_gallery)
	animation_gallery.open_gallery()


func _close_animation_gallery() -> void:
	if menu == null:
		return
	if _gallery_return_page == "pause":
		menu.show_pause()
	else:
		menu.show_title()


func _on_match_start(level: int, half_minutes: int) -> void:
	difficulty = level
	half_duration_seconds = float(clampi(half_minutes, 1, 10) * 60)
	match_half = 1
	_half_time_pending = false
	_full_time_reached = false
	scoreboard_layer.visible = true
	match_elapsed_seconds = 0.0
	match_score = Vector2i.ZERO
	match_half = 1
	_scoreboard_last_text = ""
	_reset_match_stats()
	_prepare_kickoff()
	touch_controls.visible = false
	get_tree().paused = true
	menu.show_kickoff()


func _prepare_kickoff() -> void:
	_reset_positions()
	_select_player(9)
	var taker: MatchPlayer = home_players[9]
	taker.global_position = Vector3(0.0, 0.0, -1.35)
	taker.velocity = Vector3.ZERO
	taker.move_direction = Vector3.ZERO
	_face_forward()
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.freeze = true
	ball_owner = taker
	owned_time = 0.0
	last_touch_home = true
	match_started = false
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  KICK-OFF\nPass or shoot to start play."
	_update_scoreboard(0.0)


func _begin_second_half() -> void:
	if not _half_time_pending or _full_time_reached:
		return
	_half_time_pending = false
	match_half = 2
	_prepare_center_kickoff(false)
	match_started = true
	touch_controls.visible = true
	get_tree().paused = false
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  SECOND HALF"
	_update_scoreboard(0.0)


func _begin_kickoff() -> void:
	if match_started:
		return
	match_started = true
	touch_controls.visible = true
	get_tree().paused = false
	if hud_label:
		hud_label.text = "FLOODLIGHT  •  KICK-OFF"
	_update_scoreboard(0.0)


func _pause_match() -> void:
	if not match_started or get_tree().paused:
		return
	get_tree().paused = true
	touch_controls.visible = false
	menu.show_pause()


func _resume_match() -> void:
	if match_started:
		touch_controls.visible = true
		get_tree().paused = false


func _return_to_title() -> void:
	match_started = false
	if scoreboard_layer != null:
		scoreboard_layer.visible = false
	_reset_positions()
	touch_controls.visible = false
	get_tree().paused = true
	menu.show_title()


# Pitch, lines and stadium never move, so each becomes one unlit mesh:
# a single draw call instead of well over a hundred.
func _merge_scenery() -> void:
	_merge_meshes(stadium_instance, stadium_instance, true)
	var moving: Array = [ball, ring, pass_line, shot_line, landing_marker, stadium_instance, referee]
	moving.append_array(home_players + away_players)
	_merge_meshes(self, self, false, moving)


func _merge_meshes(source: Node, holder: Node3D, keep_textured: bool, skip: Array = []) -> void:
	var found: Array[MeshInstance3D] = []
	_collect_meshes(source, skip, keep_textured, found)
	# Highest first, so hidden ground underneath is never shaded.
	found.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool: return (a.global_transform * a.get_aabb()).end.y > (b.global_transform * b.get_aabb()).end.y)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for instance in found:
		var material := instance.get_active_material(0) as BaseMaterial3D
		var color := material.albedo_color if material else Color.WHITE
		if material and material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			color = color.lightened(0.13)
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var base := vertices.size()
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				vertices.append(holder.global_transform.affine_inverse() * (instance.global_transform * vertex))
				colors.append(color)
			if arrays[Mesh.ARRAY_INDEX] != null and arrays[Mesh.ARRAY_INDEX].size() > 0:
				for index: int in arrays[Mesh.ARRAY_INDEX]:
					indices.append(base + index)
			else:
				for index in arrays[Mesh.ARRAY_VERTEX].size():
					indices.append(base + index)
		instance.mesh = null
	if vertices.is_empty():
		return
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	var merged := MeshInstance3D.new()
	merged.name = "MergedScenery"
	merged.mesh = mesh
	merged.material_override = paint
	holder.add_child(merged)


func _collect_meshes(node: Node, skip: Array, keep_textured: bool, found: Array[MeshInstance3D]) -> void:
	if skip.has(node):
		return
	if node is MeshInstance3D and node.mesh != null and node.is_visible_in_tree():
		var material := (node as MeshInstance3D).get_active_material(0) as BaseMaterial3D
		if not (keep_textured and material and material.albedo_texture):
			found.append(node)
	for child in node.get_children():
		_collect_meshes(child, skip, keep_textured, found)


func _apply_lite(enabled: bool) -> void:
	for player: MatchPlayer in _all_players:
		player.set_lite(enabled)
	camera_settings.set_value("graphics", "lite_models", enabled)
	camera_settings.save("user://floodlight_settings.cfg")


func _apply_game_settings(graphics: String, show_stadium: bool, optimize_fps: bool, adaptive: bool) -> void:
	graphics_quality = graphics
	stadium_enabled = show_stadium
	fps_optimization = optimize_fps
	adaptive_controls = adaptive
	if is_instance_valid(stadium_instance):
		stadium_instance.visible = stadium_enabled
	var sunlight := get_node_or_null("Sunlight") as DirectionalLight3D
	if sunlight:
		sunlight.shadow_enabled = graphics_quality == "HIGH" and not fps_optimization
	get_viewport().msaa_3d = Viewport.MSAA_2X if graphics_quality == "HIGH" and not fps_optimization else Viewport.MSAA_DISABLED
	Engine.max_fps = 30 if fps_optimization else 60
	# Draw the 3D view smaller and stretch it; buttons and text stay sharp.
	get_viewport().scaling_3d_scale = 0.65 if fps_optimization else (1.0 if graphics_quality == "HIGH" else 0.8)
	if touch_controls:
		touch_controls.set_adaptive_layout(adaptive_controls)
	camera_settings.set_value("graphics", "quality", graphics_quality)
	camera_settings.set_value("graphics", "stadium", stadium_enabled)
	camera_settings.set_value("performance", "smooth_mode", fps_optimization)
	camera_settings.set_value("controls", "adaptive", adaptive_controls)
	camera_settings.save("user://floodlight_settings.cfg")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if match_started and not get_tree().paused:
			_pause_match()
		elif get_tree().paused and menu and menu._page == "pause":
			_resume_match()
			menu.visible = false


# Spread the formation to fit the bigger pitch.
func _create_team(team_name: String, positions: Array[Vector2], material: Material, is_home: bool) -> void:
	var spread: Array[Vector2] = []
	for point in positions:
		spread.append(point * Vector2(FIELD_WIDTH / 68.0, FIELD_LENGTH / 105.0))
	super(team_name, spread, material, is_home)


func _add_key_action(action_name: String, key: Key) -> void:
	var names := {"move_left": "cam_left", "move_right": "cam_right", "move_forward": "cam_up", "move_back": "cam_down"}
	var used: String = names.get(action_name, action_name)
	if not InputMap.has_action(used):
		InputMap.add_action(used)
	super(used, key)


func _physics_process(delta: float) -> void:
	if _goal_replay_active:
		_update_goal_replay(delta)
		_update_scoreboard(0.0)
		return
	if setpiece_followup_timer > 0.0:
		setpiece_followup_timer = maxf(0.0, setpiece_followup_timer - delta)
		if setpiece_followup_timer <= 0.0:
			setpiece_followup_kind = ""
	if foul_cooldown > 0.0:
		foul_cooldown = maxf(0.0, foul_cooldown - delta)
	if referee_whistle_timer > 0.0:
		referee_whistle_timer = maxf(0.0, referee_whistle_timer - delta)
		if referee_marker != null:
			referee_marker.visible = referee_whistle_timer > 0.0
	_update_referee(delta)
	if match_started and restart_kind == "" and not _half_time_pending and not _full_time_reached:
		match_elapsed_seconds += delta
		if match_elapsed_seconds >= half_duration_seconds * float(match_half):
			match_elapsed_seconds = half_duration_seconds * float(match_half)
			if match_half == 1:
				_half_time_pending = true
				get_tree().paused = true
				touch_controls.visible = false
				menu.show_half_time()
			else:
				_full_time_reached = true
				match_started = false
				get_tree().paused = true
				touch_controls.visible = false
				menu.show_full_time(match_score.x, match_score.y)
		if ball_owner != null:
			var possession_key := "home_possession" if ball_owner.is_home_team else "away_possession"
			match_stats[possession_key] = float(match_stats[possession_key]) + delta
	_update_aim()
	if restart_kind != "":
		_update_restart(delta)
	else:
		_update_possession(delta)
		_update_player_control()
		_ai_update_accumulator += delta
		if _ai_update_accumulator >= AI_UPDATE_INTERVAL:
			var ai_delta := _ai_update_accumulator
			_ai_update_accumulator = fposmod(_ai_update_accumulator, AI_UPDATE_INTERVAL)
			_update_team_ai(ai_delta)
		_update_setpiece_followup_ai(delta)
		_update_receiving(delta)
		_carry_ball(delta)
		_apply_spin(delta)
		_capture_goal_replay_frame()
		_update_goal_detection()
	_update_camera(delta)
	_update_charge(delta)
	_update_guides()
	_update_landing()
	_update_scoreboard(0.0)


func _capture_goal_replay_frame(force: bool = false) -> void:
	if not match_started or _goal_replay_active or restart_kind != "" or ball == null:
		return
	_goal_replay_capture_accumulator += 0.0 if force else get_physics_process_delta_time()
	if not force and _goal_replay_capture_accumulator < GOAL_REPLAY_SAMPLE_INTERVAL:
		return
	if not force:
		_goal_replay_capture_accumulator = fposmod(_goal_replay_capture_accumulator, GOAL_REPLAY_SAMPLE_INTERVAL)
	var transforms: Array[Transform3D] = []
	var clips: Array[String] = []
	var clip_times: Array[float] = []
	for player: MatchPlayer in _all_players:
		transforms.append(player.global_transform)
		clips.append(player.xbot_current_clip)
		clip_times.append(player._clip_time)
	_goal_replay_buffer.append({
		"ball": ball.global_transform,
		"players": transforms,
		"clips": clips,
		"clip_times": clip_times
	})
	var max_frames := int(ceil(GOAL_REPLAY_BUFFER_SECONDS / GOAL_REPLAY_SAMPLE_INTERVAL)) + 2
	while _goal_replay_buffer.size() > max_frames:
		_goal_replay_buffer.pop_front()


func _begin_goal_replay() -> bool:
	if _goal_replay_buffer.size() < 2:
		return false
	_goal_replay_frames = _goal_replay_buffer.duplicate(true)
	_goal_replay_duration = float(_goal_replay_frames.size() - 1) * GOAL_REPLAY_SAMPLE_INTERVAL
	_goal_replay_elapsed = 0.0
	_goal_replay_goal_position = ball.global_position
	_goal_replay_saved_fov = camera.fov if camera != null else 42.0
	_goal_replay_controls_were_visible = touch_controls.visible if touch_controls != null else false
	_goal_replay_active = true
	if touch_controls != null:
		touch_controls.visible = false
	ball.freeze = true
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	for player: MatchPlayer in _all_players:
		player.set_physics_process(false)
	if hud_label != null:
		hud_label.text = "GOAL!  •  REPLAY"
	return true


func _update_goal_replay(delta: float) -> void:
	if _goal_replay_frames.size() < 2:
		_finish_goal_replay()
		return
	_goal_replay_elapsed = minf(_goal_replay_duration, _goal_replay_elapsed + delta * GOAL_REPLAY_SPEED)
	var sample := _goal_replay_elapsed / GOAL_REPLAY_SAMPLE_INTERVAL
	var frame_index := mini(int(sample), _goal_replay_frames.size() - 2)
	var blend := clampf(sample - float(frame_index), 0.0, 1.0)
	var from_frame: Dictionary = _goal_replay_frames[frame_index]
	var to_frame: Dictionary = _goal_replay_frames[frame_index + 1]
	var from_ball_transform: Transform3D = from_frame["ball"]
	var to_ball_transform: Transform3D = to_frame["ball"]
	ball.global_transform = from_ball_transform.interpolate_with(to_ball_transform, blend)
	var from_players: Array = from_frame["players"]
	var to_players: Array = to_frame["players"]
	var from_clips: Array = from_frame["clips"]
	var from_times: Array = from_frame["clip_times"]
	for i in mini(home_players.size() + away_players.size(), from_players.size()):
		var player: MatchPlayer = (_all_players)[i]
		var from_player_transform: Transform3D = from_players[i]
		var to_player_transform: Transform3D = to_players[i]
		player.global_transform = from_player_transform.interpolate_with(to_player_transform, blend)
		player.apply_replay_animation(String(from_clips[i]), float(from_times[i]))
	if camera != null:
		var focus := ball.global_position
		var goal_side := signf(_goal_replay_goal_position.z)
		var cinematic_offset := Vector3(-25.0, camera_height * 0.78, -goal_side * 11.0)
		camera.global_position = camera.global_position.lerp(focus + cinematic_offset, clampf(delta * 5.0, 0.0, 1.0))
		camera.fov = lerpf(camera.fov, 37.0, clampf(delta * 3.0, 0.0, 1.0))
		camera.look_at(focus + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	if _goal_replay_elapsed >= _goal_replay_duration:
		_finish_goal_replay()


func _finish_goal_replay() -> void:
	_goal_replay_active = false
	_goal_replay_frames.clear()
	_goal_replay_buffer.clear()
	_goal_replay_capture_accumulator = 0.0
	if camera != null:
		camera.fov = _goal_replay_saved_fov
	for player: MatchPlayer in _all_players:
		player.set_physics_process(true)
	if touch_controls != null:
		touch_controls.visible = _goal_replay_controls_were_visible
	# Re-enter the normal goal reset only after replay playback has ended.
	_reset_after_goal()


func _reset_after_goal() -> void:
	if not _goal_replay_active:
		_capture_goal_replay_frame(true)
		if _begin_goal_replay():
			return
	super()
	_goal_replay_buffer.clear()
	_prepare_center_kickoff(_pending_kickoff_home)
	_trigger_goal_reactions()
	_last_shooter = null
	_last_shot_time = -100.0


func _trigger_goal_reactions() -> void:
	var scoring_home := not _pending_kickoff_home
	var scorer := _last_shooter if is_instance_valid(_last_shooter) and _last_shooter.is_home_team == scoring_home and match_elapsed_seconds - _last_shot_time < 8.0 else null
	if scorer == null:
		return
	scorer.play_reaction("celebrate", 2.1)
	var teammates := _team(scoring_home).duplicate()
	teammates.sort_custom(func(a: MatchPlayer, b: MatchPlayer) -> bool:
		return a.global_position.distance_squared_to(scorer.global_position) < b.global_position.distance_squared_to(scorer.global_position))
	var joined := 0
	for mate: MatchPlayer in teammates:
		if mate == scorer or mate.is_goalkeeper:
			continue
		if mate.global_position.distance_to(scorer.global_position) > 15.0:
			continue
		mate.play_reaction("celebrate", 1.65)
		joined += 1
		if joined >= 3:
			break
	var opponents := _team(not scoring_home)
	opponents.sort_custom(func(a: MatchPlayer, b: MatchPlayer) -> bool:
		return a.global_position.distance_squared_to(scorer.global_position) < b.global_position.distance_squared_to(scorer.global_position))
	var reacted := 0
	for rival: MatchPlayer in opponents:
		if rival.is_goalkeeper:
			continue
		rival.play_reaction("frustrated", 1.25)
		reacted += 1
		if reacted >= 2:
			break


func _prepare_center_kickoff(for_home: bool) -> void:
	restart_kind = "KICKOFF"
	restart_home = for_home
	restart_timer = 1.0
	restart_taker = home_players[9] if for_home else away_players[9]
	receiver_player = null
	ball_owner = null
	charging = ""
	buffered = ""
	press_held = false
	possession_known = false
	spin = Vector3.ZERO
	lofted = false
	for player: MatchPlayer in _all_players:
		player.reset_state()
		player.velocity = Vector3.ZERO
		player.move_direction = Vector3.ZERO
		player.sprinting = false
		player.global_position = player.formation_position
	_face_forward()
	for player: MatchPlayer in (away_players if for_home else home_players):
		if not player.is_goalkeeper and absf(player.global_position.z) < 9.15:
			player.global_position.z = -10.0 if player.is_home_team else 10.0
	restart_taker.global_position = Vector3(0.0, 0.0, -1.35 if for_home else 1.35)
	restart_taker.rotation.y = PI if for_home else 0.0
	_select_player(home_players.find(restart_taker) if for_home else 9)
	ball.freeze = true
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	match_started = true
	touch_controls.visible = true
	if hud_label:
		hud_label.text = "KICK-OFF  •  %s TEAM\nPass or shoot to restart." % ("RED" if for_home else "BLUE")
	_update_scoreboard(0.0)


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
	loose_time = loose_time + delta if ball_owner == null else 0.0
	if ball_owner == null:
		if smart_switch_pending and receiver_player == null:
			_smart_switch_to_loose_ball()
			smart_switch_pending = false
		var best: MatchPlayer
		var best_distance_squared := INF
		for player: MatchPlayer in _all_players:
			var reach := (2.15 if player.animation_action == "dive" else 1.2) if player.is_goalkeeper else (1.35 if player == receiver_player else 1.0)
			var height := 2.3 if player.is_goalkeeper else 1.4
			if lofted and ball.linear_velocity.y < 0.0 and _flat(player.global_position - landing).length_squared() < 4.0:
				reach = maxf(reach, 1.8)
				height = 2.2
			var distance_squared := _flat(player.global_position - ball.global_position).length_squared()
			if not lockout.has(player) and not player.is_ragdolled and distance_squared < reach * reach and distance_squared < best_distance_squared and ball.global_position.y < height:
				best = player
				best_distance_squared = distance_squared
		if best != null:
			if best.is_goalkeeper and not _keeper_holds(best):
				lockout[best] = 1.2
			elif best.is_goalkeeper and ball.linear_velocity.length() > 22.0:
				# Too hot to hold: parry it wide.
				var wide := signf(ball.global_position.x - best.global_position.x + 0.01)
				ball.linear_velocity = Vector3(wide * 10.0, 3.0, -ball.linear_velocity.z * 0.25)
				lockout[best] = 0.6
				last_touch_home = best.is_home_team
			elif not _heavy_touch(best):
				_give_ball(best)
	else:
		owned_time += delta
		if steal_protect <= 0.0 and not ball_owner.is_goalkeeper:
			for player: MatchPlayer in _all_players:
				if player.is_home_team == ball_owner.is_home_team or lockout.has(player) or player.is_ragdolled:
					continue
				var ball_gap_squared := _flat(player.global_position - ball.global_position).length_squared()
				var owner_gap_squared := _flat(player.global_position - ball_owner.global_position).length_squared()
				if ball_gap_squared > 1.21 and owner_gap_squared > 2.56:
					continue
				var rate := 1.8 if player == selected_player and press_held else (0.55 if player.is_home_team else 0.25 + difficulty * 0.3)
				if randf() < rate * delta:
					if _maybe_call_foul(player, ball_owner):
						break
					player.play_action("tackle", 0.45)
					_give_ball(player)
					break
	possession_known = ball_owner != null
	home_possession = possession_known and ball_owner.is_home_team


func _give_ball(player: MatchPlayer) -> void:
	if receiver_player == player and player != null:
		var completed_key := "home_passes_completed" if player.is_home_team else "away_passes_completed"
		match_stats[completed_key] = int(match_stats[completed_key]) + 1
	if player.is_goalkeeper and is_instance_valid(_last_shooter) and player.is_home_team != _last_shooter.is_home_team and match_elapsed_seconds - _last_shot_time < 5.0:
		var saves_key := "home_saves" if player.is_home_team else "away_saves"
		match_stats[saves_key] = int(match_stats[saves_key]) + 1
	if ball_owner != null and ball_owner != player:
		lockout[ball_owner] = 0.9
		if ball_owner.is_home_team != player.is_home_team:
			ball_owner.play_reaction("frustrated", 0.95)
	if player.is_goalkeeper and is_instance_valid(_last_shooter) and player.is_home_team != _last_shooter.is_home_team and match_elapsed_seconds - _last_shot_time < 5.0:
		player.play_reaction("relief", 1.35)
	if ball.linear_velocity.length() > 8.0 and not player.is_goalkeeper:
		player.play_action("trap", 0.25)
	spin = Vector3.ZERO
	ball_owner = player
	owned_time = 0.0
	steal_protect = 0.8
	receiver_player = null
	last_touch_home = player.is_home_team
	ball.freeze = true
	smart_switch_pending = false
	if player.is_home_team:
		if player != selected_player:
			_select_player(home_players.find(player))
	else:
		# Defending starts with the nearest available outfield player to the carrier.
		var defender := _nearest_outfield_player(home_players, player.global_position)
		if defender != null and defender != selected_player:
			_select_player(home_players.find(defender))


# Fast balls can bounce off the foot, more so when not facing them.
func _heavy_touch(player: MatchPlayer) -> bool:
	if player.is_goalkeeper:
		return false
	var relative := _flat(ball.linear_velocity - player.velocity) * (0.5 if lofted else 1.0)
	var facing := _facing(player)
	var awkward := 0.2 if facing.dot(relative.normalized()) > 0.3 else 0.0
	var chance := clampf((relative.length() - 15.0) / 20.0, 0.0, 0.5) + (awkward if relative.length() > 11.0 else 0.0)
	if randf() >= chance:
		return false
	var away := facing.rotated(Vector3.UP, randf_range(-0.7, 0.7))
	ball.linear_velocity = _flat(player.velocity) * 0.5 + away * 4.0 + Vector3.UP
	spin = Vector3.ZERO
	lockout[player] = 0.3
	last_touch_home = player.is_home_team
	player.play_action("trap", 0.3)
	return true


# A stand-in for the Magnus effect: a steady push while the spinning ball flies.
func _apply_spin(delta: float) -> void:
	if ball_owner != null or ball.freeze:
		spin = Vector3.ZERO
		return
	ball.apply_central_force(spin * ball.mass)
	spin = spin.move_toward(Vector3.ZERO, 4.0 * delta)


func _carry_ball(delta: float) -> void:
	if ball_owner == null:
		return
	var direction := _facing(ball_owner)
	if ball_owner.is_goalkeeper:
		# Keep the held ball at chest height until the user chooses a distribution.
		var keeper_spot := ball_owner.global_position + direction * 0.22 + Vector3.UP * 1.15
		ball.global_position = ball.global_position.lerp(keeper_spot, clampf(delta * 14.0, 0.0, 1.0))
		return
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
	spin = Vector3.ZERO
	lofted = false
	last_touch_home = kicker.is_home_team
	smart_switch_pending = true
	power = 0.4


# --- Controls -------------------------------------------------------------

func _update_player_control() -> void:
	var our_pass := ball_owner == null and receiver_player != null and receiver_player.is_home_team
	touch_controls.set_defending_state(not our_pass and (ball_owner == null or not ball_owner.is_home_team))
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
		if kind in ["shoot", "chip", "low"]:
			shot_style = kind
			_shoot_ball()
			shot_style = "shoot"
		else:
			_pass_ball(kind)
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
	var carrier_before_tackle := ball_owner
	if carrier_before_tackle != null and _maybe_call_foul(selected_player, carrier_before_tackle):
		return
	var tackle_key := "home_tackles" if selected_player.is_home_team else "away_tackles"
	match_stats[tackle_key] = int(match_stats[tackle_key]) + 1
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
	var best := _nearest_outfield_player(home_players, ball.global_position)
	if best != null and best != selected_player:
		_select_player(home_players.find(best))


func _nearest_outfield_player(team: Array[MatchPlayer], point: Vector3) -> MatchPlayer:
	var best: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in team:
		if player.is_goalkeeper or player.is_ragdolled or not player.visible:
			continue
		var distance := _flat(player.global_position - point).length()
		if distance < best_distance:
			best = player
			best_distance = distance
	return best


func _smart_switch_to_loose_ball() -> void:
	var best: MatchPlayer
	var best_arrival := INF
	for player: MatchPlayer in home_players:
		if player.is_goalkeeper or player.is_ragdolled:
			continue
		var meet := _intercept(player)
		var arrival := _flat(player.global_position - meet).length() / maxf(player.move_speed * MatchPlayer.PACE, 1.0)
		if arrival < best_arrival:
			best = player
			best_arrival = arrival
	if best != null and best != selected_player:
		_select_player(home_players.find(best))


# Where a ball in the air will come down.
func _update_landing() -> void:
	var height := ball.global_position.y - 0.2
	var rising := ball.linear_velocity.y
	if ball_owner != null or restart_kind != "" or (height < 0.3 and rising < 1.0):
		lofted = false
	if lofted:
		var time := (rising + sqrt(maxf(0.0, rising * rising + 19.6 * height))) / 9.8
		landing = _flat(ball.global_position + ball.linear_velocity * time * maxf(0.8, 1.0 - 0.06 * time))
		landing_marker.global_position = landing + Vector3(0, 0.08, 0)
	landing_marker.visible = lofted


func _intercept(player: MatchPlayer) -> Vector3:
	if lofted:
		return landing
	var meet := ball.global_position
	var velocity := _flat(ball.linear_velocity)
	for i in range(1, 26):
		var t := i * 0.1
		meet = ball.global_position + velocity * t * maxf(0.4, 1.0 - t * 0.15)
		if _flat(meet - player.global_position).length() <= player.move_speed * MatchPlayer.PACE * t:
			break
	return meet


func _update_receiving(delta: float) -> void:
	if receiver_player == null:
		return
	receive_timer -= delta
	if receive_timer <= 0.0:
		receiver_player = null
		smart_switch_pending = true
		return
	var run := _flat(_intercept(receiver_player) - receiver_player.global_position)
	# Get under the ball and wait; sprint only when there is ground to cover.
	receiver_player.move_direction = run.normalized() if run.length() > 0.5 else Vector3.ZERO
	receiver_player.sprinting = run.length() > 3.0


# --- AI -------------------------------------------------------------------
# "up" is metres toward the opponent goal, so one set of rules serves both teams.

func _team(is_home: bool) -> Array[MatchPlayer]:
	return home_players if is_home else away_players


func _own_goal(is_home: bool) -> Vector3:
	return Vector3(0, 0, -FIELD_HALF_LENGTH if is_home else FIELD_HALF_LENGTH)


func _dist_to(player: MatchPlayer, point: Vector3) -> float:
	return _flat(player.global_position - point).length()


func _nearest(players: Array, point: Vector3) -> MatchPlayer:
	var best: MatchPlayer
	var best_distance := INF
	for player: MatchPlayer in players:
		var distance := _flat(player.global_position - point).length()
		if distance < best_distance and not player.is_ragdolled:
			best_distance = distance
			best = player
	return best


func _go(player: MatchPlayer, target: Vector3, speed: float, hurry: float = 9.0) -> void:
	target.x = clampf(target.x, -FIELD_HALF_WIDTH + 1.5, FIELD_HALF_WIDTH - 1.5)
	target.z = clampf(target.z, -FIELD_HALF_LENGTH + 1.5, FIELD_HALF_LENGTH - 1.5)
	var skill := 1.0 if player.is_home_team else 0.9 + difficulty * 0.08
	_set_ai_movement(player, target, speed * skill)
	player.sprinting = _flat(target - player.global_position).length() > hurry and player.stamina > 25.0


func _update_team_ai(_delta: float) -> void:
	for is_home in [true, false]:
		_run_team(is_home)


func _run_team(is_home: bool) -> void:
	var side := 1.0 if is_home else -1.0
	var team := _team(is_home)
	var rivals := _team(not is_home)
	var our_pass := ball_owner == null and receiver_player != null and receiver_player.is_home_team == is_home
	var attacking := our_pass or (ball_owner != null and ball_owner.is_home_team == is_home)
	var goal := _own_goal(is_home)
	var ball_up := ball.global_position.z * side
	var free: Array = []
	for player: MatchPlayer in team:
		if player.is_goalkeeper:
			if player == ball_owner:
				_play_owner(player)
			else:
				_keep_goal(player)
		elif player == ball_owner and player != selected_player:
			_play_owner(player)
		elif player != selected_player and player != receiver_player:
			free.append(player)

	# One player goes to the ball and, when defending, one covers behind him.
	if not attacking:
		var user_is_close := is_home and _dist(selected_player, ball) < 9.0
		var first := _nearest(free, ball.global_position)
		if first != null and not user_is_close:
			free.erase(first)
			var target := _intercept(first) if ball_owner == null else ball.global_position
			_go(first, target, 5.9, 4.0)
			# Go right up to the ball: no spacing or dead zone for the presser.
			first.move_direction = _flat(target - first.global_position).normalized()
		var cover := _nearest(free, ball.global_position)
		if cover != null and ball_owner != null:
			free.erase(cover)
			var lane := _flat(goal - ball.global_position)
			var spot := ball.global_position + lane.normalized() * minf(6.0, lane.length() * 0.5)
			if is_home and press_held:
				spot = ball.global_position
			_go(cover, spot, 5.6)
	elif ball_owner != null:
		# Nearest team-mate shows for a short pass at an angle.
		var helper := _nearest(free, ball_owner.global_position)
		if helper != null:
			free.erase(helper)
			var wing := 1.0 if helper.global_position.x > ball_owner.global_position.x else -1.0
			_go(helper, ball_owner.global_position + Vector3(wing * 9.0, 0, side * 4.0), 5.4)

	# A pass is on its way: two defenders race to where they can cut it out.
	if ball_owner == null and not attacking and loose_time > 0.4 - difficulty * 0.1:
		for n in 2:
			var hunter: MatchPlayer
			var quickest := INF
			for player: MatchPlayer in free:
				var time := _dist_to(player, _intercept(player)) / (player.move_speed * MatchPlayer.PACE)
				if time < quickest:
					quickest = time
					hunter = player
			if hunter == null:
				break
			free.erase(hunter)
			var meet := _intercept(hunter)
			if n == 1:
				meet += _flat(goal - meet).normalized() * 4.0
			_go(hunter, meet, 6.0, 2.0)

	var line := clampf(ball_up - (22.0 if attacking else 13.0), -FIELD_HALF_LENGTH + 9.0, 8.0 if attacking else -4.0)
	var offside := ball_up
	for rival: MatchPlayer in rivals:
		if not rival.is_goalkeeper:
			offside = maxf(offside, rival.global_position.z * side)
	var marked: Array = []
	for player: MatchPlayer in free:
		var index := team.find(player)
		var up := line
		if index >= 8:
			up = clampf(ball_up + 15.0, -8.0, minf(offside, FIELD_HALF_LENGTH - 10.0)) if attacking else line + 27.0
		elif index >= 5:
			up = ball_up - 3.0 if attacking else line + 12.0
		var x := player.formation_position.x * (1.15 if attacking else 0.75) + ball.global_position.x * (0.15 if attacking else 0.35)
		var target := Vector3(x, 0, up * side)
		# Defenders and midfielders stick to the nearest free attacker, goal side.
		if not attacking and index < 8 and ball_up < 12.0:
			var threat: MatchPlayer
			for rival: MatchPlayer in rivals:
				if rival.is_goalkeeper or rival == ball_owner or marked.has(rival):
					continue
				var gap := _flat(rival.global_position - target).length()
				if gap < 11.0 and (threat == null or gap < _flat(threat.global_position - target).length()):
					threat = rival
			if threat != null:
				marked.append(threat)
				target = threat.global_position + _flat(goal - threat.global_position).normalized() * 1.8
		_go(player, target, 5.3 if index < 5 else 5.0)


# How far the closest rival is from the straight line between two points.
func _lane_space(from: Vector3, to: Vector3, rivals: Array[MatchPlayer]) -> float:
	var space := 20.0
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for rival: MatchPlayer in rivals:
		var p := Vector2(rival.global_position.x, rival.global_position.z)
		space = minf(space, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return space


func _best_mate(player: MatchPlayer) -> Dictionary:
	var side := 1.0 if player.is_home_team else -1.0
	var rivals := _team(not player.is_home_team)
	var best: MatchPlayer
	var best_score := -INF
	for mate: MatchPlayer in _team(player.is_home_team):
		var distance := _dist(mate, player)
		if mate == player or mate.is_goalkeeper or distance < 6.0 or distance > 40.0:
			continue
		var open := minf(_dist(_nearest(rivals, mate.global_position), mate), 10.0)
		var lane := minf(_lane_space(player.global_position, mate.global_position, rivals), 6.0)
		var score := (mate.global_position.z - player.global_position.z) * side * 0.5 + open + lane * 3.0 - distance * 0.2
		if score > best_score:
			best_score = score
			best = mate
	return {"mate": best, "score": best_score}


# Ball carriers the user is not controlling: keepers and the away team.
func _play_owner(player: MatchPlayer) -> void:
	var rivals := _team(not player.is_home_team)
	var goal := _own_goal(not player.is_home_team)
	var think := 1.2 - difficulty * 0.3
	if player.is_goalkeeper:
		player.move_direction = Vector3.ZERO
		# The human keeper must never auto-throw or auto-punt the ball.
		if player.is_home_team:
			return
		if owned_time > 1.0:
			_ai_pass(player, _best_mate(player).mate)
		return
	var rival := _nearest(rivals, player.global_position)
	var to_goal := _flat(goal - player.global_position)
	var option := _best_mate(player)
	if owned_time > think and to_goal.length() < 26.0 and _lane_space(player.global_position, goal, rivals.slice(1)) > 1.2:
		var corner := -1.0 if rivals[0].global_position.x > 0.0 else 1.0
		var miss := randf_range(-1.2, 1.2) * (1.3 - difficulty * 0.4)
		_smart_shot(player, Vector3(corner * 2.8 + miss, 0, goal.z), randf_range(0.45, 0.85), 0.0)
	elif owned_time > think and option.mate != null and (_dist(rival, player) < 3.5 or (option.score > 22.0 and owned_time > 1.2)):
		_ai_pass(player, option.mate)
	else:
		# Dribble at goal, steering round the nearest defender in the way.
		var direction := to_goal.normalized()
		var away := _flat(player.global_position - rival.global_position)
		if away.length() < 6.0 and away.dot(direction) < 0.0:
			direction = (direction + away.normalized() * 0.9).normalized()
		_go(player, player.global_position + direction * 8.0, 5.4, 6.0)
		player.sprinting = _dist(rival, player) > 7.0


func _ai_pass(player: MatchPlayer, mate: MatchPlayer) -> void:
	var side := 1.0 if player.is_home_team else -1.0
	var target := mate.global_position + _flat(mate.velocity) * 0.5 if mate != null else Vector3(0, 0, side * 10.0)
	var offset := _flat(target - ball.global_position)
	player.play_action("pass", 0.38)
	_kick(offset.normalized() * clampf(8.0 + offset.length() * 0.45, 10.0, 23.0) + Vector3.UP * 0.8)
	if mate != null and mate.is_home_team:
		_select_player(home_players.find(mate))
		receiver_player = mate
		receive_timer = 3.0
		smart_switch_pending = false


# Keeper: narrows the angle, tracks shots, dives late and claims loose balls.
func _keep_goal(keeper: MatchPlayer) -> void:
	if keeper.animation_action == "dive" or keeper.is_ragdolled:
		return
	var goal := _own_goal(keeper.is_home_team)
	var from_goal := _flat(ball.global_position - goal)
	var velocity := _flat(ball.linear_velocity)
	var inward := -signf(goal.z) * velocity.z < -6.0
	var reaction := 0.24 if keeper.is_home_team else 0.34 - difficulty * 0.08
	if ball_owner == null and inward and from_goal.length() < 30.0:
		if loose_time < reaction:
			return
		var seconds := (keeper.global_position.z - ball.global_position.z) / velocity.z
		var cross_x := ball.global_position.x + velocity.x * seconds
		if seconds > 0.0 and seconds < 1.2 and absf(cross_x) < 5.0:
			var gap := cross_x - keeper.global_position.x
			if seconds < 0.45 and absf(gap) > 0.9:
				keeper.play_dive(Vector3(gap, 0, 0))
			else:
				_go(keeper, Vector3(cross_x, 0, keeper.global_position.z), 6.0, 2.0)
			return
	var projected := _predict_ball_landing(1.4)
	var aerial_threat := ball_owner == null and ball.global_position.y > 1.4 and from_goal.length() < 25.0
	if aerial_threat and projected.distance_to(goal) < 12.0 and projected.distance_to(keeper.global_position) < 15.0 and ball.linear_velocity.y < 1.0:
		_go(keeper, Vector3(clampf(projected.x, -3.0, 3.0), 0.0, projected.z), 6.4, 3.0)
		return
	var closest := _nearest(_team(keeper.is_home_team), projected if aerial_threat else ball.global_position)
	var danger := from_goal.length() < 16.0 and absf(ball.global_position.x) < 18.0
	if danger and closest == keeper and (ball_owner == null or ball_owner.is_home_team != keeper.is_home_team):
		_go(keeper, ball.global_position, 6.2, 3.0)
		return
	var target := goal + from_goal.normalized() * clampf(from_goal.length() * 0.11, 1.0, 4.5)
	target.x = clampf(target.x, -3.4, 3.4)
	var offset := _flat(target - keeper.global_position)
	keeper.move_speed = 5.0
	keeper.sprinting = false
	keeper.move_direction = offset.limit_length(1.0) if offset.length() > 0.2 else Vector3.ZERO


# --- Passing and shooting -------------------------------------------------

# kind: "pass", "THROUGH" (into space), "LOB" (to feet, in the air) or "LOB THRU".
func _pass_plan(kind: String = "pass") -> Dictionary:
	var through := kind in ["THROUGH", "LOB THRU"]
	var side := 1.0 if selected_player.is_home_team else -1.0
	var best: MatchPlayer
	var best_score := INF
	for mate: MatchPlayer in _team(selected_player.is_home_team):
		if mate == selected_player or mate.is_goalkeeper:
			continue
		var offset := _flat(mate.global_position - ball.global_position)
		var angle := aim.angle_to(offset.normalized())
		var wanted := 8.0 + power * 35.0 + (10.0 if kind.begins_with("LOB") else 0.0)
		var score := absf(offset.length() - wanted) + angle * 45.0
		if through:
			score -= (mate.global_position.z - selected_player.global_position.z) * side * 0.5
		if angle < (1.1 if through else 0.8) and offset.length() < 55.0 and score < best_score:
			best_score = score
			best = mate
	var target := ball.global_position + aim * (8.0 + power * 30.0)
	if best != null:
		var distance := _flat(best.global_position - ball.global_position).length()
		target = best.global_position + _flat(best.velocity) * distance / 22.0
		if through:
			# Into the space ahead of the runner: toward goal, bent by the stick.
			var run := (Vector3(0, 0, side) + aim * 0.7).normalized()
			target = best.global_position + run * (7.0 + power * 12.0)
	target.x = clampf(target.x, -FIELD_HALF_WIDTH + 2.0, FIELD_HALF_WIDTH - 2.0)
	target.z = clampf(target.z, -FIELD_HALF_LENGTH + 3.0, FIELD_HALF_LENGTH - 3.0)
	target.y = 0.0
	return {"receiver": best, "target": target}


# Shots always go at the opponent goal. The stick picks the corner.
func _shot_target() -> Vector3:
	var goal_side := 1.0 if selected_player.is_home_team else -1.0
	var keeper := away_players[0] if selected_player.is_home_team else home_players[0]
	var stick := _screen_input()
	var corner := signf(stick.x) if absf(stick.x) > 0.35 else (-1.0 if keeper.global_position.x > 0.0 else 1.0)
	return Vector3(corner * 2.9, 0.0, goal_side * FIELD_HALF_LENGTH)


func _pass_ball(kind: String = "pass") -> void:
	_last_shooter = null
	_last_shot_time = -100.0
	var kicker: MatchPlayer = selected_player if ball_owner == null else ball_owner
	var passes_key := "home_passes" if kicker.is_home_team else "away_passes"
	match_stats[passes_key] = int(match_stats[passes_key]) + 1
	var plan := _pass_plan(kind)
	var mate: MatchPlayer = plan.receiver
	var offset := _flat(plan.target - ball.global_position)
	var kick_animation := "pass"
	if kicker.is_goalkeeper:
		# PASS is a user-directed keeper throw with a controllable arc.
		var throw_direction := _flat(plan.target - ball.global_position)
		if throw_direction.length_squared() < 0.01:
			throw_direction = aim
		throw_direction = throw_direction.normalized()
		kicker.play_action("pass", 0.48)
		var throw_speed := lerpf(13.0, 23.0, power)
		_kick(throw_direction * throw_speed + Vector3.UP * (3.4 + power * 2.8))
		return
	if kind == "THROUGH":
		kick_animation = "through_pass"
	elif kind == "LOB":
		kick_animation = "lob_pass"
	elif kind == "LOB THRU":
		kick_animation = "lob_through"
	kicker.play_action(kick_animation, 0.48 if kind.begins_with("LOB") else 0.42)
	if kind.begins_with("LOB"):
		var flight := 1.0 + offset.length() / 40.0
		var flat := offset / flight * (1.0 + 0.06 * flight)
		_kick(flat + Vector3.UP * (4.9 * flight - ball.global_position.y / flight))
		lofted = true
		landing = plan.target
	else:
		var speed := clampf(8.0 + offset.length() * 0.45, 10.0, 23.0) * lerpf(0.9, 1.2, power)
		if kind == "THROUGH":
			speed = clampf(9.0 + offset.length() * 0.4, 11.0, 21.0)
		_kick(offset.normalized() * speed + Vector3.UP * 0.5)
	if mate != null and mate.is_home_team and not mate.is_goalkeeper:
		_select_player(home_players.find(mate))
		receiver_player = mate
		receive_timer = 5.0


func _shoot_ball() -> void:
	var kicker: MatchPlayer = selected_player if ball_owner == null else ball_owner
	if kicker.is_goalkeeper:
		# SHOOT becomes a deliberate long punt, also aimed with the movement stick.
		var punt_direction := aim
		if punt_direction.length_squared() < 0.01:
			punt_direction = _facing(kicker)
		punt_direction = _flat(punt_direction).normalized()
		kicker.play_action("shoot", 0.5)
		_kick(punt_direction * lerpf(19.0, 31.0, power) + Vector3.UP * lerpf(6.0, 10.0, power))
		return
	var target := _shot_target()
	var stick := _screen_input()
	_smart_shot(kicker, target, power, absf(stick.x) if absf(stick.x) > 0.35 else 0.0)


# Picks a chip, placed shot or drive, then works out the flight to the target.
# Balance, pressure, distance and over-hitting all make it less accurate.
func _smart_shot(kicker: MatchPlayer, target: Vector3, strength: float, curl: float) -> void:
	var shots_key := "home_shots" if kicker.is_home_team else "away_shots"
	match_stats[shots_key] = int(match_stats[shots_key]) + 1
	_last_shooter = kicker
	_last_shot_time = match_elapsed_seconds
	var rivals := _team(not kicker.is_home_team)
	var keeper := rivals[0]
	var offset := _flat(target - ball.global_position)
	var distance := offset.length()
	var keeper_out := _flat(keeper.global_position - _own_goal(keeper.is_home_team)).length()
	var style := shot_style if kicker.is_home_team else "shoot"
	var chip := style == "chip" or (style == "shoot" and keeper_out > 6.0 and distance < 30.0 and strength < 0.6)
	var speed := lerpf(19.0, 29.0, strength)
	var height := lerpf(0.3, 1.9, strength) + maxf(0.0, strength - 0.9) * 14.0
	if style == "low":
		height = 0.25
	if chip:
		speed = clampf(distance * 0.7, 11.0, 17.0)
		height = 1.4
		curl = 0.0
	var balance := 1.0 - clampf(_facing(kicker).dot(offset.normalized()), 0.0, 1.0)
	if balance > 0.7:
		speed *= 0.8
	var error := 0.01 + balance * 0.05 + maxf(0.0, strength - 0.8) * 0.15
	error += 0.04 if _dist(_nearest(rivals, kicker.global_position), kicker) < 2.0 else 0.0
	error += 0.025 if kicker.sprinting else 0.0
	error += maxf(0.0, distance - 18.0) * 0.0015
	var side := offset.normalized().cross(Vector3.UP)
	var bend := -signf(side.x * target.x) * 7.0 * curl
	var flight := distance / speed * 1.05
	var dip := 0.0 if chip else strength * 3.0
	var lift := (height - ball.global_position.y) / flight + 0.5 * (9.8 + dip) * flight
	var angle := atan(bend * flight * 0.4 / speed) + randf_range(-error, error)
	kicker.play_action("shoot", 0.5)
	_kick(offset.normalized().rotated(Vector3.UP, angle) * speed + Vector3.UP * lift)
	spin = side * bend + Vector3.DOWN * dip


# One dice roll per shot: close, hard shots into the corners are the hardest to stop.
func _keeper_holds(keeper: MatchPlayer) -> bool:
	var speed := ball.linear_velocity.length()
	if speed < 13.0:
		return true
	var stretch := _dist(keeper, ball)
	var chance := 0.98 - (speed - 13.0) * 0.014 - maxf(0.0, stretch - 0.9) * 0.18
	chance += 0.0 if keeper.is_home_team else (difficulty - 1) * 0.1
	return randf() < clampf(chance, 0.1, 0.95)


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
	camera.position = Vector3(CAMERA_OFFSET.x, camera_height, CAMERA_OFFSET.z)
	camera.look_at(Vector3.ZERO, Vector3.UP)


func _update_camera(delta: float) -> void:
	if camera == null or ball == null or _goal_replay_active:
		return
	# The ball remains the anchor. A newly selected player only influences a
	# small part of the frame, and that influence fades in rather than jumping.
	var ball_focus := ball.global_position
	var focus_target := Vector3(clampf(ball_focus.x * 0.68, -25.0, 25.0), 0.0, clampf(ball_focus.z * 0.94, -48.0, 48.0))
	_camera_switch_blend = move_toward(_camera_switch_blend, 1.0, delta * 1.35)
	if selected_player != null:
		var player_focus := selected_player.global_position
		player_focus.y = 0.0
		focus_target = focus_target.lerp(player_focus, 0.10 * _camera_switch_blend)
	if not _camera_focus_initialized:
		_camera_focus = focus_target
		_camera_focus_initialized = true
	var focus_smoothing := 1.0 - exp(-delta * 1.9)
	_camera_focus = _camera_focus.lerp(focus_target, focus_smoothing)
	var offset := Vector3(CAMERA_OFFSET.x, camera_height, CAMERA_OFFSET.z)
	var camera_smoothing := 1.0 - exp(-delta * 2.7)
	camera.global_position = camera.global_position.lerp(_camera_focus + offset, camera_smoothing)
	var separation := 0.0 if selected_player == null else _flat(ball.global_position - selected_player.global_position).length()
	var target_fov := lerpf(41.0, 46.0, clampf(separation / 24.0, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-delta * 1.7))
	camera.look_at(_camera_focus + Vector3(6.0, 0.0, 0.0), Vector3.UP)


func _on_camera_height_changed(value: float) -> void:
	camera_height = clampf(value, 22.0, 44.0)
	camera_settings.set_value("camera", "height", camera_height)
	camera_settings.save("user://floodlight_settings.cfg")


func _on_pass_requested() -> void:
	charging = "pass"
	charge = 0.0


func _on_kick_pressed(kind: String) -> void:
	charging = kind
	charge = 0.0


# A flick changes the kick being charged without restarting the power bar.
func _on_kick_flicked(kind: String) -> void:
	if charging != "" or kind == "":
		charging = kind


func _switch_towards(screen: Vector2) -> void:
	var wanted := Vector3(-screen.y, 0.0, screen.x)
	var best: MatchPlayer
	var best_score := INF
	for player: MatchPlayer in home_players:
		if player == selected_player or player.is_goalkeeper:
			continue
		var offset := _flat(player.global_position - selected_player.global_position)
		var score := wanted.angle_to(offset) * 30.0 + offset.length()
		if score < best_score:
			best_score = score
			best = player
	_select_player(home_players.find(best))


func _customize_controls() -> void:
	menu.visible = false
	touch_controls.open_editor()


func _close_customize() -> void:
	touch_controls.visible = false
	menu.visible = true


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
	elif kind == "shoot":
		shoot_requested = true
	else:
		buffered = kind


func _update_charge(delta: float) -> void:
	if charging != "":
		charge = minf(1.0, charge + delta / 0.9)
		power = charge
	touch_controls.show_power(charge if charging != "" else -1.0)


func _select_player(index: int) -> void:
	var previous := selected_player
	super(index)
	if previous != selected_player:
		_camera_switch_blend = 0.0
	if selected_player != receiver_player:
		receiver_player = null
	charging = ""
	buffered = ""


func _reset_match_stats() -> void:
	match_stats = {
		"home_passes": 0, "away_passes": 0,
		"home_passes_completed": 0, "away_passes_completed": 0,
		"home_shots": 0, "away_shots": 0,
		"home_tackles": 0, "away_tackles": 0,
		"home_saves": 0, "away_saves": 0,
		"home_possession": 0.0, "away_possession": 0.0
	}


func _build_match_stats() -> Dictionary:
	var home_time := float(match_stats["home_possession"])
	var away_time := float(match_stats["away_possession"])
	var total_time := home_time + away_time
	var home_percent := int(round(home_time / total_time * 100.0)) if total_time > 0.0 else 50
	return {
		"home_score": match_score.x, "away_score": match_score.y,
		"home_possession": home_percent, "away_possession": 100 - home_percent,
		"home_passes": match_stats["home_passes"], "away_passes": match_stats["away_passes"],
		"home_passes_completed": match_stats["home_passes_completed"], "away_passes_completed": match_stats["away_passes_completed"],
		"home_shots": match_stats["home_shots"], "away_shots": match_stats["away_shots"],
		"home_tackles": match_stats["home_tackles"], "away_tackles": match_stats["away_tackles"],
		"home_saves": match_stats["home_saves"], "away_saves": match_stats["away_saves"],
		"elapsed": int(match_elapsed_seconds)
	}


func _set_home_tactic(tactic: String) -> void:
	if tactic not in ["BALANCED", "ATTACKING", "DEFENSIVE"]:
		return
	home_tactic = tactic
	if hud_label != null:
		hud_label.text = "TEAM TACTIC  •  %s" % tactic


func _show_match_details() -> void:
	menu.show_match_details(_build_match_stats())


func _create_scoreboard() -> void:
	scoreboard_layer = CanvasLayer.new()
	scoreboard_layer.name = "Scoreboard"
	scoreboard_layer.layer = 5
	scoreboard_layer.visible = false
	add_child(scoreboard_layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -190.0
	panel.offset_right = 190.0
	panel.offset_top = 14.0
	panel.offset_bottom = 82.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.045, 0.065, 0.88)
	style.set_corner_radius_all(14)
	style.set_border_width_all(1)
	style.border_color = Color(0.72, 0.78, 0.92, 0.65)
	panel.add_theme_stylebox_override("panel", style)
	scoreboard_layer.add_child(panel)
	scoreboard_label = Label.new()
	scoreboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scoreboard_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scoreboard_label.add_theme_font_size_override("font_size", 25)
	scoreboard_label.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))
	panel.add_child(scoreboard_label)
	_update_scoreboard(0.0)


func _update_scoreboard(_delta: float) -> void:
	if scoreboard_label == null:
		return
	var half_elapsed := match_elapsed_seconds - (half_duration_seconds if match_half == 2 else 0.0)
	var total_seconds := int(floor(maxf(0.0, half_elapsed)))
	var minutes := int(total_seconds / 60)
	var seconds := total_seconds % 60
	var display := "RED   %d  -  %d   BLUE     H%d  %02d:%02d" % [match_score.x, match_score.y, match_half, minutes, seconds]
	if display != _scoreboard_last_text:
		scoreboard_label.text = display
		_scoreboard_last_text = display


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
	if charging in ["shoot", "chip", "low"]:
		_draw_line(shot_line, _shot_target())
	elif charging != "":
		_draw_line(pass_line, _pass_plan("pass" if charging == "pass" else charging).target)


func _update_goal_detection() -> void:
	var p := ball.global_position
	var side := signf(p.z)
	if p.y < -2.0:
		_reset_positions()
	elif absf(p.z) > FIELD_HALF_LENGTH + 0.2:
		if absf(p.x) < 3.66 and p.y < 2.44:
			if side < 0.0:
				match_score.y += 1
				_pending_kickoff_home = true
			else:
				match_score.x += 1
				_pending_kickoff_home = false
			_update_scoreboard(0.0)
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


func _create_referee() -> void:
	referee = Node3D.new()
	referee.name = "Referee"
	referee.position = Vector3(4.5, 0.0, 0.0)
	add_child(referee)
	var shirt := _make_material(Color(0.08, 0.09, 0.12))
	var shorts := _make_material(Color(0.035, 0.04, 0.055))
	var skin := _make_material(Color(0.72, 0.49, 0.34))
	var body := MeshInstance3D.new()
	var torso := CapsuleMesh.new()
	torso.radius = 0.22
	torso.height = 0.72
	body.mesh = torso
	body.material_override = shirt
	body.position.y = 1.05
	referee.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.14
	head_mesh.height = 0.28
	head.mesh = head_mesh
	head.material_override = skin
	head.position.y = 1.58
	referee.add_child(head)
	var lower := MeshInstance3D.new()
	var lower_mesh := CapsuleMesh.new()
	lower_mesh.radius = 0.17
	lower_mesh.height = 0.42
	lower.mesh = lower_mesh
	lower.material_override = shorts
	lower.position.y = 0.48
	referee.add_child(lower)
	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.065
		arm_mesh.height = 0.52
		arm.mesh = arm_mesh
		arm.material_override = shirt
		arm.position = Vector3(side * 0.29, 1.08, 0.0)
		arm.rotation.z = side * -0.22
		referee.add_child(arm)
	referee_marker = Label3D.new()
	referee_marker.text = "!"
	referee_marker.font_size = 64
	referee_marker.modulate = Color(1.0, 0.83, 0.18)
	referee_marker.position.y = 2.15
	referee_marker.visible = false
	referee.add_child(referee_marker)


func _update_referee(delta: float) -> void:
	if referee == null or not is_instance_valid(referee):
		return
	var target := referee_target
	if referee_whistle_timer <= 0.0 and restart_kind == "":
		target = Vector3(4.5, 0.0, 0.0)
	referee.global_position = referee.global_position.move_toward(target, 5.5 * delta)
	if _flat(target - referee.global_position).length() > 0.1:
		var direction := _flat(target - referee.global_position).normalized()
		referee.rotation.y = atan2(-direction.x, -direction.z)


func _setup_free_kick_wall(opponents: Array[MatchPlayer], spot: Vector3, direction: Vector3) -> void:
	var wall_center := spot + direction * 9.2
	var lateral := Vector3(-direction.z, 0.0, direction.x)
	var wall_count := mini(5, opponents.size() - 1)
	for i in range(1, opponents.size()):
		var defender: MatchPlayer = opponents[i]
		if defender.is_goalkeeper:
			continue
		if i <= wall_count:
			var lane := float(i - int((wall_count + 1) / 2))
			defender.global_position = wall_center + lateral * lane * 0.78
		else:
			var retreat := _flat(defender.global_position - spot).normalized()
			if retreat.length_squared() < 0.01:
				retreat = direction
			defender.global_position = spot + retreat * 10.0
		defender.rotation.y = atan2(-direction.x, -direction.z)


func _setup_penalty_positions(opponents: Array[MatchPlayer], spot: Vector3, for_home: bool) -> void:
	var goal_z := FIELD_HALF_LENGTH - 0.12 if for_home else -FIELD_HALF_LENGTH + 0.12
	var keeper: MatchPlayer = opponents[0]
	keeper.global_position = Vector3(0.0, 0.0, goal_z)
	keeper.rotation.y = PI if for_home else 0.0
	for i in range(1, opponents.size()):
		var defender: MatchPlayer = opponents[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		defender.global_position = Vector3(side * (7.0 + float(i % 3) * 1.2), 0.0, spot.z - signf(spot.z) * 8.0)
		defender.rotation.y = PI if for_home else 0.0


func _is_penalty_area(position: Vector3, attacking_home: bool) -> bool:
	var goal_side := 1.0 if attacking_home else -1.0
	return absf(position.x) <= 20.16 and (FIELD_HALF_LENGTH - absf(position.z)) <= 16.6 and signf(position.z) == goal_side


func _maybe_call_foul(tackler: MatchPlayer, carrier: MatchPlayer) -> bool:
	if not fouls_enabled or foul_cooldown > 0.0 or carrier == null or carrier.is_goalkeeper or tackler == carrier:
		return false
	var relative := _flat(tackler.global_position - carrier.global_position)
	if relative.length_squared() < 0.01:
		return false
	var behind := _facing(carrier).dot(relative.normalized()) < -0.12
	var side_contact := absf(_facing(carrier).dot(relative.normalized())) < 0.48
	var foul_chance := 0.10 + (0.30 if behind else 0.0) + (0.12 if side_contact else 0.0)
	if randf() >= foul_chance:
		return false
	_award_foul(tackler, carrier)
	return true


func _award_foul(tackler: MatchPlayer, victim: MatchPlayer) -> void:
	var spot := victim.global_position
	spot.y = 0.2
	var attacking_home := victim.is_home_team
	var penalty := _is_penalty_area(spot, attacking_home)
	var foul_key := tackler.get_instance_id()
	player_foul_counts[foul_key] = int(player_foul_counts.get(foul_key, 0)) + 1
	var count := int(player_foul_counts[foul_key])
	if count == 2:
		yellow_cards[foul_key] = true
	elif count >= 4:
		red_cards[foul_key] = true
		if is_instance_valid(tackler):
			tackler.visible = false
			tackler.collision_layer = 0
			tackler.collision_mask = 0
			tackler.set_physics_process(false)
	var card_text := "YELLOW CARD" if count == 2 else ("RED CARD" if count >= 4 else "FOUL")
	referee_target = spot + Vector3(2.0, 0.0, 1.5)
	referee_whistle_timer = 2.2
	if referee_marker != null:
		referee_marker.visible = true
	if hud_label != null:
		hud_label.text = "WHISTLE!  •  %s%s" % [card_text, "  •  PENALTY" if penalty else "  •  FREE KICK"]
	var restart_spot_local := spot
	if penalty:
		restart_spot_local = Vector3(clampf(spot.x * 0.35, -2.5, 2.5), 0.2, (FIELD_HALF_LENGTH - 11.0) * (1.0 if attacking_home else -1.0))
		_start_restart("PENALTY", attacking_home, restart_spot_local)
	else:
		_start_restart("FREE KICK", attacking_home, restart_spot_local)
	foul_cooldown = 1.0


func _get_referee_count() -> int:
	return 1 if referee != null and is_instance_valid(referee) else 0


func _start_restart(kind: String, for_home: bool, spot: Vector3) -> void:
	restart_kind = kind
	restart_phase = "APPROACH" if kind in ["CORNER", "KICK-IN"] else ("READY" if kind in ["FREE KICK", "PENALTY"] else "")
	restart_spot = spot
	restart_ball_held = false
	spin = Vector3.ZERO
	for player: MatchPlayer in _all_players:
		player.reset_state()
		player.velocity = Vector3.ZERO
		player.move_direction = Vector3.ZERO
		player.sprinting = false
	receiver_player = null
	ball_owner = null
	charging = ""
	restart_home = for_home
	restart_timer = 0.0 if restart_phase != "" else 1.5
	press_held = false
	possession_known = false
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.freeze = true
	ball.global_position = spot
	var team := home_players if for_home else away_players
	var opponents := away_players if for_home else home_players
	restart_taker = team[0] if kind == "GOAL KICK" else _closest_outfield_player(team)
	if restart_phase == "APPROACH" and restart_taker != null:
		restart_taker.set_physics_process(false)
		# Temporarily put the other players on a separate collision layer.
		# They still collide with one another and the pitch, but cannot trap
		# the taker inside the crowd during his approach.
		for player: MatchPlayer in _all_players:
			player.collision_layer = 2 if player == restart_taker else 4
			player.collision_mask = 1 if player == restart_taker else 5
	var infield := Vector3(-spot.x, 0.0, -spot.z).normalized()
	if kind == "KICK-IN":
		infield = Vector3(-signf(spot.x), 0.0, 0.0)
	if kind == "PENALTY":
		infield = Vector3(0.0, 0.0, 1.0 if for_home else -1.0)
		aim = infield
	elif kind == "FREE KICK":
		aim = _flat(Vector3(0.0, 0.0, FIELD_HALF_LENGTH * (1.0 if for_home else -1.0)) - spot).normalized()
		infield = aim
	else:
		aim = infield
	if restart_phase == "" or kind in ["FREE KICK", "PENALTY"]:
		for player: MatchPlayer in opponents:
			var away_from := player.global_position - spot
			away_from.y = 0.0
			if not player.is_goalkeeper and away_from.length() < 9.15:
				player.global_position = Vector3(spot.x, 0.0, spot.z) + infield * 10.0
		restart_taker.global_position = Vector3(spot.x, 0.0, spot.z) - infield * 0.9
		restart_taker.rotation.y = atan2(-infield.x, -infield.z)
	if kind == "FREE KICK":
		_setup_free_kick_wall(opponents, spot, aim)
	elif kind == "PENALTY":
		_setup_penalty_positions(opponents, spot, for_home)
	if for_home:
		_select_player(home_players.find(restart_taker))
	pass_requested = false
	shoot_requested = false
	if hud_label:
		hud_label.text = "%s  •  %s\\n%s" % [kind, "RED" if for_home else "BLUE", "Move into position, then PASS or SHOOT" if for_home else "Players are getting into position..."]
	# Trigger reactions after reset_state(), otherwise the restart setup would
	# immediately erase the gestures before they become visible.
	if kind == "GOAL KICK" and is_instance_valid(_last_shooter) and _last_shooter.is_home_team != for_home and match_elapsed_seconds - _last_shot_time < 5.0:
		_last_shooter.play_reaction("frustrated", 1.6)
		var keeper: MatchPlayer = (home_players if for_home else away_players)[0]
		keeper.play_reaction("relief", 1.3)


func _update_restart(delta: float) -> void:
	touch_controls.set_defending_state(false)
	switch_requested = false
	tackle_requested = false
	_update_set_piece_movement(delta)
	if restart_phase != "":
		var shoot := shoot_requested or Input.is_action_just_pressed("shoot_ball")
		var passing := pass_requested or Input.is_action_just_pressed("pass_ball")
		pass_requested = false
		shoot_requested = false
		if restart_phase != "READY":
			return
		restart_timer -= delta
		if restart_home:
			if shoot or passing:
				_take_restart(shoot or restart_kind == "PENALTY")
		elif restart_timer <= 0.0:
			_take_restart(false)
		return
	restart_timer -= delta
	var shoot := shoot_requested or Input.is_action_just_pressed("shoot_ball")
	var passing := pass_requested or Input.is_action_just_pressed("pass_ball")
	pass_requested = false
	shoot_requested = false
	if restart_home:
		if shoot or passing:
			_take_restart(shoot)
	elif restart_timer <= 0.0:
		_take_restart(false)


func _update_set_piece_movement(delta: float) -> void:
	if restart_taker == null or not is_instance_valid(restart_taker):
		return
	var team: Array[MatchPlayer] = home_players if restart_home else away_players
	var opponents: Array[MatchPlayer] = away_players if restart_home else home_players
	var attack_sign := 1.0 if restart_home else -1.0
	var touch_infield := Vector3(-signf(restart_spot.x), 0.0, 0.0)
	if restart_kind == "CORNER":
		for i in range(1, team.size()):
			var runner: MatchPlayer = team[i]
			if runner == restart_taker or runner.is_goalkeeper:
				continue
			_go(runner, _corner_attack_target(i, restart_spot), 4.9, 3.0)
		for i in range(1, opponents.size()):
			var marker: MatchPlayer = opponents[i]
			if marker.is_goalkeeper:
				continue
			_go(marker, _corner_defend_target(i, restart_spot, team), 4.7, 2.5)
	elif restart_kind == "KICK-IN":
		for i in range(1, team.size()):
			var support: MatchPlayer = team[i]
			if support.is_goalkeeper or support == restart_taker:
				continue
			_go(support, _throw_in_attack_target(i, restart_spot, attack_sign), 4.6, 2.5)
		for i in range(1, opponents.size()):
			var defender: MatchPlayer = opponents[i]
			if defender.is_goalkeeper:
				continue
			_go(defender, _throw_in_defend_target(i, restart_spot, attack_sign, team), 4.8, 2.0)
	elif restart_kind == "GOAL KICK":
		for i in range(1, team.size()):
			var support: MatchPlayer = team[i]
			if support.is_goalkeeper:
				continue
			_go(support, _goal_kick_attack_target(i, restart_home), 4.5, 3.0)
		for i in range(1, opponents.size()):
			var presser: MatchPlayer = opponents[i]
			if presser.is_goalkeeper:
				continue
			_go(presser, _goal_kick_press_target(i, restart_spot, restart_home), 5.0, 2.0)
	# Keep the taker walking naturally to the ball. Teammates have already
	# established passing lanes and the opponents have shaped their press.
	var taker_target := restart_spot
	if restart_kind == "CORNER":
		taker_target += Vector3(-signf(restart_spot.x), 0.0, 0.0) * 0.85
	var gap := _flat(taker_target - restart_taker.global_position)
	if restart_phase == "APPROACH" and gap.length() > 1.35:
		var path_direction := gap.normalized()
		var path_side := Vector3(-path_direction.z, 0.0, path_direction.x)
		for blocker: MatchPlayer in _all_players:
			if blocker == restart_taker or blocker.is_goalkeeper or blocker.is_ragdolled:
				continue
			var relative := _flat(blocker.global_position - restart_taker.global_position)
			var along := relative.dot(path_direction)
			var lateral := absf(relative.dot(path_side))
			if along > 0.35 and along < 3.8 and lateral < 1.55:
				var side_sign := signf(relative.dot(path_side))
				if absf(side_sign) < 0.1:
					side_sign = 1.0 if blocker.global_position.x >= restart_taker.global_position.x else -1.0
				blocker.move_direction = path_side * side_sign
				blocker.move_speed = 5.0
				blocker.sprinting = false
		var travel := minf(gap.length(), 4.8 * delta)
		restart_taker.global_position += path_direction * travel
		restart_taker.global_position.y = 0.0
		restart_taker.velocity = path_direction * 4.8
		restart_taker.move_direction = path_direction
		restart_taker.move_speed = 4.8
		restart_taker.sprinting = gap.length() > 7.0
		var taker_facing := touch_infield if restart_kind == "KICK-IN" else ((touch_infield + Vector3(0.0, 0.0, attack_sign)).normalized() if restart_kind == "CORNER" else Vector3(0.0, 0.0, attack_sign))
		restart_taker.rotation.y = rotate_toward(restart_taker.rotation.y, atan2(-taker_facing.x, -taker_facing.z), delta * 2.8)
		restart_taker._animate_xbot(delta, restart_taker.sprinting)
		return
	if restart_phase == "APPROACH":
		restart_taker.set_physics_process(true)
		restart_taker.move_direction = Vector3.ZERO
		restart_taker.sprinting = false
		restart_taker.velocity.x = 0.0
		restart_taker.velocity.z = 0.0
		var ready_facing := touch_infield if restart_kind == "KICK-IN" else ((touch_infield + Vector3(0.0, 0.0, attack_sign)).normalized() if restart_kind == "CORNER" else Vector3(0.0, 0.0, attack_sign))
		restart_taker.rotation.y = atan2(-ready_facing.x, -ready_facing.z)
		for player: MatchPlayer in _all_players:
			player.collision_layer = 1
			player.collision_mask = 5
		restart_phase = "READY"
		restart_timer = 0.85
		if restart_kind == "KICK-IN":
			restart_ball_held = true
			restart_taker.play_action("receive", 0.55)
	if restart_ball_held:
		var facing := _facing(restart_taker)
		var hand_position := restart_taker.global_position + facing * 0.24 + Vector3.UP * 1.42
		ball.global_position = ball.global_position.lerp(hand_position, clampf(delta * 14.0, 0.0, 1.0))
		ball.linear_velocity = Vector3.ZERO
		ball.angular_velocity = Vector3.ZERO
		ball.freeze = true


func _corner_attack_target(index: int, spot: Vector3) -> Vector3:
	var side := signf(spot.z)
	var touch_side := signf(spot.x)
	match index:
		1: return Vector3(spot.x - touch_side * 7.0, 0.0, spot.z - side * 2.5) # short option
		2: return Vector3(touch_side * 2.8, 0.0, side * (FIELD_HALF_LENGTH - 5.5)) # near-post run
		3: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 6.5)) # central six-yard run
		4: return Vector3(-touch_side * 2.8, 0.0, side * (FIELD_HALF_LENGTH - 5.5)) # far post
		5: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 11.0)) # penalty spot
		6: return Vector3(-touch_side * 5.0, 0.0, side * (FIELD_HALF_LENGTH - 8.0)) # delayed far-post run
		7: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 18.0)) # second ball
		8: return Vector3(touch_side * 10.0, 0.0, side * (FIELD_HALF_LENGTH - 14.0))
		9: return Vector3(-touch_side * 12.0, 0.0, side * (FIELD_HALF_LENGTH - 22.0))
		_: return Vector3(-touch_side * 19.0, 0.0, side * (FIELD_HALF_LENGTH - 28.0))


func _corner_defend_target(index: int, spot: Vector3, attackers: Array[MatchPlayer]) -> Vector3:
	var side := signf(spot.z)
	var touch_side := signf(spot.x)
	match index:
		1: return Vector3(touch_side * 2.6, 0.0, side * (FIELD_HALF_LENGTH - 5.0)) # near-post zone
		2: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 5.5)) # central six-yard zone
		3: return Vector3(-touch_side * 2.6, 0.0, side * (FIELD_HALF_LENGTH - 5.0)) # far-post zone
		4: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 10.5)) # penalty spot zone
		5: return Vector3(0.0, 0.0, side * (FIELD_HALF_LENGTH - 18.0)) # edge of box
		6: return Vector3(spot.x - touch_side * 4.0, 0.0, spot.z - side * 1.5) # short-corner cover
		_:
			var attacker_index := clampi(index - 4, 1, attackers.size() - 1)
			var marked: MatchPlayer = attackers[attacker_index]
			return marked.global_position - Vector3(0.0, 0.0, side * 1.15) # goal-side tight marking


func _throw_in_attack_target(index: int, spot: Vector3, attack_sign: float) -> Vector3:
	var inward := -signf(spot.x)
	match index:
		1: return Vector3(spot.x + inward * 5.0, 0.0, spot.z + attack_sign * 1.5) # feet option
		2: return Vector3(spot.x + inward * 1.5, 0.0, spot.z + attack_sign * 8.0) # down the line
		3: return Vector3(spot.x + inward * 9.0, 0.0, spot.z + attack_sign * 4.0) # inside pocket
		4: return Vector3(spot.x + inward * 16.0, 0.0, spot.z + attack_sign * 2.0) # switch option
		5: return Vector3(spot.x + inward * 5.0, 0.0, spot.z + attack_sign * 14.0) # forward run
		6: return Vector3(spot.x + inward * 11.0, 0.0, spot.z - attack_sign * 5.0) # recycle option
		7: return Vector3(spot.x + inward * 22.0, 0.0, spot.z + attack_sign * 10.0)
		8: return Vector3(spot.x + inward * 27.0, 0.0, spot.z + attack_sign * 17.0)
		9: return Vector3(spot.x + inward * 18.0, 0.0, spot.z + attack_sign * 23.0)
		_: return Vector3(spot.x + inward * 30.0, 0.0, spot.z + attack_sign * 29.0)


func _throw_in_defend_target(index: int, spot: Vector3, attack_sign: float, attackers: Array[MatchPlayer]) -> Vector3:
	var inward := -signf(spot.x)
	match index:
		1: return Vector3(spot.x + inward * 3.2, 0.0, spot.z + attack_sign * 0.8) # pressure thrower outlet
		2: return Vector3(spot.x + inward * 7.0, 0.0, spot.z + attack_sign * 3.0) # screen inside lane
		_:
			var attacker_index := clampi(index - 1, 1, attackers.size() - 1)
			var marked: MatchPlayer = attackers[attacker_index]
			return marked.global_position - Vector3(0.0, 0.0, attack_sign * 1.2)


func _goal_kick_attack_target(index: int, for_home: bool) -> Vector3:
	var attack_sign := 1.0 if for_home else -1.0
	var own_goal_z := -attack_sign * FIELD_HALF_LENGTH
	match index:
		1: return Vector3(-9.0, 0.0, own_goal_z + attack_sign * 12.0)
		2: return Vector3(9.0, 0.0, own_goal_z + attack_sign * 12.0)
		3: return Vector3(-25.0, 0.0, own_goal_z + attack_sign * 20.0)
		4: return Vector3(25.0, 0.0, own_goal_z + attack_sign * 20.0)
		5: return Vector3(0.0, 0.0, own_goal_z + attack_sign * 27.0)
		6: return Vector3(-14.0, 0.0, own_goal_z + attack_sign * 34.0)
		7: return Vector3(14.0, 0.0, own_goal_z + attack_sign * 34.0)
		8: return Vector3(-23.0, 0.0, own_goal_z + attack_sign * 42.0)
		9: return Vector3(23.0, 0.0, own_goal_z + attack_sign * 42.0)
		_: return Vector3(0.0, 0.0, own_goal_z + attack_sign * 46.0)


func _goal_kick_press_target(index: int, spot: Vector3, for_home: bool) -> Vector3:
	var attack_sign := 1.0 if for_home else -1.0
	match index:
		8: return Vector3(-11.0, 0.0, spot.z + attack_sign * 20.0)
		9: return Vector3(11.0, 0.0, spot.z + attack_sign * 20.0)
		10: return Vector3(0.0, 0.0, spot.z + attack_sign * 17.0)
		5: return Vector3(-8.0, 0.0, spot.z + attack_sign * 32.0)
		6: return Vector3(0.0, 0.0, spot.z + attack_sign * 34.0)
		7: return Vector3(8.0, 0.0, spot.z + attack_sign * 32.0)
		1: return Vector3(-18.0, 0.0, spot.z + attack_sign * 52.0)
		2: return Vector3(-6.0, 0.0, spot.z + attack_sign * 54.0)
		3: return Vector3(6.0, 0.0, spot.z + attack_sign * 54.0)
		_: return Vector3(18.0, 0.0, spot.z + attack_sign * 52.0)


# The first delivery is only phase one. Keep the team reacting to the ball,
# contesting clearances and preparing the next action for a short live window.
func _predict_ball_landing(max_seconds: float = 2.4) -> Vector3:
	var position := ball.global_position
	var velocity := ball.linear_velocity
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var discriminant := velocity.y * velocity.y + 2.0 * gravity * maxf(position.y - 0.12, 0.0)
	var flight_time := (velocity.y + sqrt(discriminant)) / gravity if gravity > 0.0 else 0.0
	flight_time = clampf(flight_time, 0.0, max_seconds)
	var predicted := position + velocity * flight_time + Vector3(0.0, -0.5 * gravity * flight_time * flight_time, 0.0)
	predicted.x = clampf(predicted.x, -FIELD_HALF_WIDTH + 1.0, FIELD_HALF_WIDTH - 1.0)
	predicted.z = clampf(predicted.z, -FIELD_HALF_LENGTH + 1.0, FIELD_HALF_LENGTH - 1.0)
	predicted.y = 0.0
	return predicted


func _update_setpiece_followup_ai(_delta: float) -> void:
	if setpiece_followup_kind == "" or setpiece_followup_timer <= 0.0:
		return
	var attack_team: Array[MatchPlayer] = home_players if setpiece_followup_home else away_players
	var defend_team: Array[MatchPlayer] = away_players if setpiece_followup_home else home_players
	var attack_sign := 1.0 if setpiece_followup_home else -1.0
	var ball_pos := ball.global_position
	var ball_airborne := ball_pos.y > 0.85 and ball.linear_velocity.y > -1.5
	if ball_airborne:
		ball_pos = _predict_ball_landing(2.0)
	var in_attacking_third := ball_pos.z * attack_sign > FIELD_HALF_LENGTH - 30.0
	var owner_is_attack := ball_owner != null and ball_owner.is_home_team == setpiece_followup_home
	var owner_is_defend := ball_owner != null and ball_owner.is_home_team != setpiece_followup_home
	for i in range(1, attack_team.size()):
		var runner: MatchPlayer = attack_team[i]
		if runner.is_goalkeeper or runner == ball_owner or runner == selected_player or runner == receiver_player:
			continue
		var target := runner.global_position
		if owner_is_defend:
			# On a turnover, nearest attackers counter-press briefly; others recover goal-side.
			if i <= 3:
				target = ball_pos + Vector3(signf(runner.global_position.x - ball_pos.x) * 2.0, 0.0, 0.0)
			else:
				target = Vector3(runner.formation_position.x, 0.0, -attack_sign * (FIELD_HALF_LENGTH - 17.0))
		elif owner_is_attack:
			# Recycle possession: offer a short outlet and stretch the far side.
			if i == 1:
				target = ball_pos + Vector3(-signf(ball_pos.x) * 7.0, 0.0, -attack_sign * 3.0)
			elif i == 2:
				target = Vector3(-runner.formation_position.x * 1.15, 0.0, ball_pos.z - attack_sign * 8.0)
			else:
				continue
		elif ball_airborne and in_attacking_third:
			# Attack the landing area in staggered waves rather than chasing the ball.
			var lane := -1.0 if i % 2 == 0 else 1.0
			if i <= 4:
				target = ball_pos + Vector3(lane * (1.8 + float(i % 3) * 1.1), 0.0, -attack_sign * 1.4)
			elif i <= 7:
				target = Vector3(ball_pos.x + lane * 5.0, 0.0, ball_pos.z - attack_sign * 7.0)
			else:
				target = Vector3(runner.formation_position.x, 0.0, ball_pos.z - attack_sign * 16.0)
		elif ball_pos.y < 0.65 and in_attacking_third:
			# Second-ball structure: two players close to the drop, one protects the recycle.
			if i <= 2:
				target = ball_pos + Vector3((float(i) - 1.5) * 3.2, 0.0, -attack_sign * 1.8)
			elif i == 3:
				target = Vector3(0.0, 0.0, ball_pos.z - attack_sign * 9.0)
			else:
				continue
		else:
			continue
		_go(runner, target, 5.6, 2.0)
	for i in range(1, defend_team.size()):
		var defender: MatchPlayer = defend_team[i]
		if defender.is_goalkeeper or defender == ball_owner or defender == selected_player or defender == receiver_player:
			continue
		var target := defender.global_position
		if owner_is_attack:
			# Track goal-side and collapse on the likely second-ball zone.
			var threat: MatchPlayer
			var best_gap := INF
			for attacker: MatchPlayer in attack_team:
				if attacker.is_goalkeeper:
					continue
				var gap := _flat(attacker.global_position - ball_pos).length()
				if gap < best_gap:
					best_gap = gap
					threat = attacker
			if threat != null and i <= 7:
				target = threat.global_position + _flat(Vector3(0.0, 0.0, -attack_sign * FIELD_HALF_LENGTH) - threat.global_position).normalized() * 1.6
			elif i <= 9:
				target = Vector3((float(i) - 5.0) * 2.5, 0.0, ball_pos.z - attack_sign * 10.0)
			else:
				continue
		elif owner_is_defend:
			# Defending side has won it: nearest players counter-press while back line recovers.
			if i <= 2:
				target = ball_pos + Vector3(signf(defender.global_position.x - ball_pos.x) * 2.5, 0.0, 0.0)
			else:
				continue
		elif ball_airborne and in_attacking_third:
			# Attack the dropping ball, but keep goal-side body position.
			target = ball_pos + Vector3(signf(defender.global_position.x - ball_pos.x) * 1.4, 0.0, attack_sign * 1.2)
		elif ball_pos.y < 0.65 and in_attacking_third and i <= 4:
			target = ball_pos + Vector3((float(i) - 2.5) * 2.4, 0.0, attack_sign * 2.0)
		else:
			continue
		_go(defender, target, 5.8, 1.8)


func _take_restart(shoot: bool) -> void:
	var kind := restart_kind
	if kind == "CORNER" or kind == "KICK-IN" or kind == "GOAL KICK":
		setpiece_followup_kind = kind
		setpiece_followup_home = restart_home
		setpiece_followup_timer = 9.0 if kind == "CORNER" else (5.5 if kind == "KICK-IN" else 6.5)
	if restart_taker != null and is_instance_valid(restart_taker):
		for player: MatchPlayer in _all_players:
			player.collision_layer = 1
			player.collision_mask = 5
	restart_kind = ""
	restart_phase = ""
	restart_ball_held = false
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
	if kind == "PENALTY":
		var goal_z := FIELD_HALF_LENGTH + 1.8 if restart_home else -FIELD_HALF_LENGTH - 1.8
		var target := Vector3(clampf(ball.global_position.x * -0.28, -2.7, 2.7), 0.85, goal_z)
		var penalty_direction := (target - ball.global_position).normalized()
		restart_taker.play_action("shoot", 0.62)
		_kick(penalty_direction * lerpf(18.0, 27.0, power) + Vector3.UP * lerpf(1.1, 2.4, power))
	elif kind == "FREE KICK":
		var free_target := Vector3(clampf(ball.global_position.x * -0.32, -3.2, 3.2), 1.25, FIELD_HALF_LENGTH + 1.8 if restart_home else -FIELD_HALF_LENGTH - 1.8)
		var free_direction := (free_target - ball.global_position).normalized()
		if shoot:
			restart_taker.play_action("shoot", 0.58)
			_kick(free_direction * lerpf(17.0, 25.0, power) + Vector3.UP * lerpf(3.0, 6.5, power))
		else:
			_pass_ball()
	elif kind == "KICK-IN":
		var throw_direction := _flat(aim).normalized()
		if throw_direction.length_squared() < 0.01:
			throw_direction = Vector3(-signf(ball.global_position.x), 0.0, 0.0)
		var throw_power := power
		var throw_speed := lerpf(9.5, 17.0, throw_power) if not shoot else lerpf(14.0, 21.0, throw_power)
		var throw_lift := lerpf(3.8, 5.4, throw_power) if not shoot else lerpf(6.0, 8.2, throw_power)
		var thrower := restart_taker
		var hand_position := thrower.global_position + _facing(thrower) * 0.24 + Vector3.UP * 1.42
		ball.global_position = hand_position
		# Use a dedicated imported throw-in clip when the model provides one.
		# The fallback remains neutral rather than showing a misleading kick.
		if thrower._play_xbot_clip("throw_in", true):
			thrower._holding = true
			thrower.animation_action = "throw_in"
			thrower.action_time = 0.65
		_kick(throw_direction * throw_speed + Vector3.UP * throw_lift)
	elif kind == "CORNER" and (shoot or not restart_home):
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
	if restart_taker != null and is_instance_valid(restart_taker):
		for player: MatchPlayer in _all_players:
			player.collision_layer = 1
			player.collision_mask = 5
	restart_kind = ""
	restart_phase = ""
	restart_spot = Vector3.ZERO
	restart_ball_held = false
	spin = Vector3.ZERO
	lofted = false
	receiver_player = null
	ball_owner = null
	charging = ""
	ball.freeze = false
	last_touch_home = true
	super()
	for player: MatchPlayer in _all_players:
		player.set_physics_process(true)
		player.reset_state()
	smart_switch_pending = false
	_face_forward()
	_camera_focus_initialized = false
