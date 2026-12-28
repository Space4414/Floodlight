extends CharacterBody3D
class_name MatchPlayer
## Low-poly footballer: one shared skinned mesh per kit, 23 bones, code-driven animation and falls.

@export var move_speed: float = 6.2
@export var acceleration: float = 18.0
@export var turn_speed: float = 10.0
@export var sprint_multiplier: float = 1.55
@export var sprint_drain_per_second: float = 7.0
@export var stamina_recovery_per_second: float = 14.0

var stamina: float = 100.0
var sprinting: bool = false
var is_home_team: bool = true
var is_goalkeeper: bool = false
var is_user_controlled: bool = false
var formation_position: Vector3 = Vector3.ZERO
var move_direction: Vector3 = Vector3.ZERO
var ball: RigidBody3D

var animation_action: String = "idle"
var action_time: float = 0.0
var action_duration: float = 0.4
var gait_phase: float = 0.0
var model: Node3D
var body_skeleton: Skeleton3D
var xbot_animation_player: AnimationPlayer
var xbot_enabled: bool = false
var xbot_current_clip: String = ""
var xbot_recovering: bool = false
var xbot_recover_time: float = 0.0
var smart_motion_enabled: bool = true
var smart_motion_active: bool = false
var smart_motion_strength: float = 1.0
var _smart_overlay_bases: Dictionary = {}
var _smart_left_foot_planted: bool = false
var _smart_right_foot_planted: bool = false
var _smart_left_foot_anchor: Vector3 = Vector3.ZERO
var _smart_right_foot_anchor: Vector3 = Vector3.ZERO
var _smart_previous_speed: float = 0.0
var _smart_motion_accumulator: float = 0.0
var _animation_update_accumulator: float = 0.0
var _smart_bone_indices: Dictionary = {}

var is_ragdolled: bool = false
var down_time: float = 0.0
var down_duration: float = 1.0
var fall_axis := Vector3.RIGHT
var dive_side: float = 1.0
var gait_weight: float = 0.0
var idle_phase: float = 0.0

# LITE plays the same Mixamo moves, baked onto the 13-bone low-poly body.
static var lite_models := true
static var _baked := {}
var lite_mode := false
var _team_material: Material
var _hips := -1
var _clip_time := 0.0
var _clip_speed := 1.0
var _holding := false
var reaction_kind := ""
var reaction_time := 0.0
var reaction_duration := 0.0
var reaction_elapsed := 0.0

# Where each kick or tackle clip is joined, so contact matches the ball leaving.
const CLIP_START := {"soccer_penalty_kick": 0.6, "kick_soccerball": 0.05, "kick_up_soccerball": 0.1, "soccer_tackle": 0.35}
const CLIP_LOCK := {"soccer_tackle": 0.9, "goalkeeper_diving_save": 1.6, "goalkeeper_diving_save_(2)": 1.6}
# Low-poly bone -> Mixamo bone.
const BAKE_MAP := {"Pelvis": "Hips", "Spine": "Spine1", "Chest": "Spine2", "Neck": "Neck", "Head": "Head",
	"ClavL": "LeftShoulder", "ShoulderL": "LeftArm", "ArmL": "LeftArm", "ForeL": "LeftForeArm", "HandL": "LeftHand",
	"ClavR": "RightShoulder", "ShoulderR": "RightArm", "ArmR": "RightArm", "ForeR": "RightForeArm", "HandR": "RightHand",
	"ThighL": "LeftUpLeg", "ShinL": "LeftLeg", "FootL": "LeftFoot", "ToeL": "LeftToeBase",
	"ThighR": "RightUpLeg", "ShinR": "RightLeg", "FootR": "RightFoot", "ToeR": "RightToeBase"}
const BAKE_CLIPS := ["offensive_idle", "goalkeeper_idle", "goalkeeper_sidestep", "jog_forward", "jog_backward",
	"jog_strafe_left", "jog_strafe_right", "jog_forward_diagonal", "kick_soccerball", "soccer_penalty_kick",
	"kick_up_soccerball", "header_soccerball", "receive_soccerball", "soccer_tackle", "soccer_trip",
	"goalkeeper_diving_save", "goalkeeper_diving_save_(2)", "stall_soccerball", "fallen_idle", "standing_up"]

const MODEL_SCALE := 1.15
# Overall game speed. Lower is slower and more deliberate.
const PACE := 0.72
# name, parent, offset from parent (metres). Players face -Z.
const BONES := [
	# Core: pelvis, lower torso, chest, neck and head.
	["Pelvis", "", Vector3(0, 0.93, 0)],
	["Spine", "Pelvis", Vector3(0, 0.10, 0)],
	["Chest", "Spine", Vector3(0, 0.24, 0)],
	["Neck", "Chest", Vector3(0, 0.20, 0)],
	["Head", "Neck", Vector3(0, 0.08, 0)],
	# Left arm: clavicle, upper arm, forearm and hand.
	["ClavL", "Chest", Vector3(-0.18, 0.16, 0)],
	["ShoulderL", "ClavL", Vector3(-0.07, 0.03, 0)],
	["ArmL", "ShoulderL", Vector3.ZERO],
	["ForeL", "ArmL", Vector3(0, -0.29, 0)],
	["HandL", "ForeL", Vector3(0, -0.33, 0)],
	# Right arm.
	["ClavR", "Chest", Vector3(0.18, 0.16, 0)],
	["ShoulderR", "ClavR", Vector3(0.07, 0.03, 0)],
	["ArmR", "ShoulderR", Vector3.ZERO],
	["ForeR", "ArmR", Vector3(0, -0.29, 0)],
	["HandR", "ForeR", Vector3(0, -0.33, 0)],
	# Left leg: thigh, shin, foot and toe.
	["ThighL", "Pelvis", Vector3(-0.11, -0.05, 0)],
	["ShinL", "ThighL", Vector3(0, -0.41, 0)],
	["FootL", "ShinL", Vector3(0, -0.39, 0)],
	["ToeL", "FootL", Vector3(0, -0.04, -0.18)],
	# Right leg.
	["ThighR", "Pelvis", Vector3(0.11, -0.05, 0)],
	["ShinR", "ThighR", Vector3(0, -0.41, 0)],
	["FootR", "ShinR", Vector3(0, -0.39, 0)],
	["ToeR", "FootR", Vector3(0, -0.04, -0.18)]]
const SKINS := [Color(0.80, 0.58, 0.42), Color(0.62, 0.42, 0.29), Color(0.42, 0.27, 0.18)]

static var _mesh_cache := {}
static var _material: StandardMaterial3D
static var _xbot_material_cache := {}


func build_humanoid(team_material: Material) -> void:
	_team_material = team_material
	lite_mode = false
	xbot_enabled = false
	var shirt := (team_material as StandardMaterial3D).albedo_color
	if is_goalkeeper:
		shirt = Color(0.95, 0.75, 0.05) if is_home_team else Color(0.1, 0.75, 0.35)
	if not lite_models and _build_xbot(shirt):
		return
	var skin: Color = SKINS[absi(String(name).hash() + int(is_home_team)) % SKINS.size()]
	model = Node3D.new()
	model.name = "Model"
	model.scale = Vector3.ONE * MODEL_SCALE
	add_child(model)
	body_skeleton = Skeleton3D.new()
	body_skeleton.name = "HumanoidSkeleton"
	model.add_child(body_skeleton)
	for entry in BONES:
		var index := body_skeleton.add_bone(entry[0])
		if entry[1] != "":
			body_skeleton.set_bone_parent(index, body_skeleton.find_bone(entry[1]))
		body_skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, entry[2]))
	# Without this every bone stays at the feet.
	body_skeleton.reset_bone_poses()
	var key := shirt.to_html() + skin.to_html()
	if not _mesh_cache.has(key):
		_mesh_cache[key] = _build_mesh(shirt, skin)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _mesh_cache[key]
	body.skin = body_skeleton.create_skin_from_rest_transforms()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_skeleton.add_child(body)
	body.skeleton = NodePath("..")
	if lite_models:
		_bake_clips()
		lite_mode = not _baked.is_empty()
		if lite_mode:
			_play_xbot_clip("goalkeeper_idle" if is_goalkeeper else "offensive_idle", true)


func uses_clips() -> bool:
	return xbot_enabled or lite_mode


func set_lite(enabled: bool) -> void:
	lite_models = enabled
	if model == null or lite_mode == enabled:
		return
	# Restore X Bot bone overrides before replacing its 65-bone skeleton with
	# the compact 21-bone model (or switching back in the opposite direction).
	_clear_smart_motion_overlay()
	remove_child(model)
	model.queue_free()
	xbot_animation_player = null
	xbot_current_clip = ""
	_holding = false
	build_humanoid(_team_material)


# Sample the original clips once; only rotations and hip height are kept.
func _bake_clips() -> void:
	if not _baked.is_empty():
		return
	var scene := (load("res://assets/players/floodlight_xbot.glb") as PackedScene).instantiate()
	var rig := _find_xbot_skeleton(scene)
	var player := _find_xbot_animation_player(scene)
	var turn := Quaternion(Vector3.UP, PI)
	var prefix := ""
	for candidate in ["", "floodlight_", "floodlight/"]:
		if player.has_animation(candidate + "offensive_idle"):
			prefix = candidate
	var hips := rig.find_bone("mixamorig_Hips")
	for clip in BAKE_CLIPS:
		if not player.has_animation(prefix + clip):
			continue
		var animation := player.get_animation(prefix + clip)
		var tracks := {}
		var height_track := -1
		for i in animation.get_track_count():
			var bone := rig.find_bone(String(animation.track_get_path(i).get_concatenated_subnames()))
			if animation.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				tracks[bone] = i
			elif animation.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == hips:
				height_track = i
		var frames: Array = []
		var count := int(animation.length * 20.0) + 1
		for frame in count:
			var t := minf(frame / 20.0, animation.length)
			var global: Array[Quaternion] = []
			for bone in rig.get_bone_count():
				var local := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
				if tracks.has(bone):
					local = animation.rotation_track_interpolate(tracks[bone], t)
				var parent := rig.get_bone_parent(bone)
				global.append(local if parent < 0 else global[parent] * local)
			var result := {}
			var pose: Array = []
			for entry in BONES:
				var bone := rig.find_bone("mixamorig_" + BAKE_MAP[entry[0]])
				var rest := rig.get_bone_global_rest(bone).basis.get_rotation_quaternion()
				var target := turn * (global[bone] * rest.inverse()) * turn.inverse()
				# Mixamo rests in a T-pose; the low-poly arms rest hanging down.
				if entry[0] in ["ArmL", "ForeL"]:
					target = target * Quaternion(Vector3.BACK, -PI * 0.5)
				elif entry[0] in ["ArmR", "ForeR"]:
					target = target * Quaternion(Vector3.BACK, PI * 0.5)
				result[entry[0]] = target
				pose.append(target if entry[1] == "" else (result[entry[1]] as Quaternion).inverse() * target)
			var height := rig.get_bone_rest(hips).origin.y
			if height_track >= 0:
				height = animation.position_track_interpolate(height_track, t).y
			pose.append(0.93 * height / rig.get_bone_rest(hips).origin.y)
			frames.append(pose)
		_baked[clip] = {"length": animation.length, "frames": frames}
	scene.free()


func _build_xbot(shirt: Color) -> bool:
	var packed := load("res://assets/players/floodlight_xbot.glb") as PackedScene
	if packed == null:
		return false
	var xbot_scene := packed.instantiate()
	var skeleton := _find_xbot_skeleton(xbot_scene)
	var player := _find_xbot_animation_player(xbot_scene)
	if skeleton == null or skeleton.get_bone_count() < 60 or player == null:
		xbot_scene.free()
		return false

	model = Node3D.new()
	model.name = "Model"
	model.scale = Vector3.ONE * MODEL_SCALE
	add_child(model)
	xbot_scene.name = "XBot"
	model.add_child(xbot_scene)
	# Mixamo faces +Z but players face -Z.
	xbot_scene.rotation.y = PI
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_hips = skeleton.find_bone("mixamorig_Hips")
	body_skeleton = skeleton
	_smart_bone_indices.clear()
	for bone_index in skeleton.get_bone_count():
		_smart_bone_indices[String(skeleton.get_bone_name(bone_index))] = bone_index
	xbot_animation_player = player
	xbot_enabled = true
	_tint_xbot_meshes(xbot_scene, shirt)
	_configure_xbot_animations()
	_play_xbot_clip("goalkeeper_idle" if is_goalkeeper else "offensive_idle", true)
	return true


func _find_xbot_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_xbot_skeleton(child)
		if found != null:
			return found
	return null


func _find_xbot_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_xbot_animation_player(child)
		if found != null:
			return found
	return null


func _tint_xbot_meshes(node: Node, shirt: Color) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var kit_color := shirt.darkened(0.58) if String(mesh_instance.name).to_lower().contains("joints") else shirt
			var material_key := kit_color.to_html()
			if not _xbot_material_cache.has(material_key):
				var new_material := StandardMaterial3D.new()
				new_material.albedo_color = kit_color
				new_material.roughness = 0.88
				_xbot_material_cache[material_key] = new_material
			var kit_material: Material = _xbot_material_cache[material_key]
			for surface in mesh_instance.mesh.get_surface_count():
				mesh_instance.set_surface_override_material(surface, kit_material)
	for child in node.get_children():
		_tint_xbot_meshes(child, shirt)


func _configure_xbot_animations() -> void:
	if xbot_animation_player == null:
		return
	for animation_name in xbot_animation_player.get_animation_list():
		var animation := xbot_animation_player.get_animation(animation_name)
		if animation == null:
			continue
		var clip := String(animation_name).to_lower()
		if clip.contains("idle") or clip.contains("jog_") or clip.contains("sidestep") or clip.contains("stall_soccerball"):
			animation.loop_mode = Animation.LOOP_LINEAR
		else:
			animation.loop_mode = Animation.LOOP_NONE


func _is_loop(clip: String) -> bool:
	return clip.contains("idle") and clip != "fallen_idle" or clip.contains("jog_") or clip.contains("sidestep") or clip.contains("stall_soccerball") or clip == "fallen_idle"


func _resolve_xbot_clip(clip_name: String) -> String:
	if lite_mode:
		return clip_name if _baked.has(clip_name) else ""
	if xbot_animation_player == null:
		return ""
	for candidate in [clip_name, "floodlight_" + clip_name, "floodlight/" + clip_name]:
		if xbot_animation_player.has_animation(candidate):
			return candidate
	return ""


func _play_xbot_clip(clip_name: String, restart: bool = false, start: float = 0.0) -> bool:
	var resolved := _resolve_xbot_clip(clip_name)
	if resolved.is_empty():
		return false
	if not restart and xbot_current_clip == resolved and _clip_running():
		return true
	var previous_clip := xbot_current_clip
	xbot_current_clip = resolved
	_clip_time = start
	_clip_speed = 1.0
	if not lite_mode:
		var blend := _xbot_transition_blend(previous_clip, resolved)
		xbot_animation_player.play(resolved, blend)
		if start > 0.0:
			xbot_animation_player.seek(start, false)
	return true


# Different motion families need different cross-fade windows. Quick action
# entries keep foot contact readable; locomotion changes blend more gently.
func _xbot_transition_blend(from_clip: String, to_clip: String) -> float:
	var from_name := from_clip.trim_prefix("floodlight_").trim_prefix("floodlight/")
	var to_name := to_clip.trim_prefix("floodlight_").trim_prefix("floodlight/")
	if from_name == to_name or from_name.is_empty():
		return 0.12
	var from_recovery := from_name in ["soccer_trip", "fallen_idle", "standing_up", "goalkeeper_diving_save", "goalkeeper_diving_save_(2)"]
	var to_recovery := to_name in ["soccer_trip", "fallen_idle", "standing_up", "goalkeeper_diving_save", "goalkeeper_diving_save_(2)"]
	if from_recovery or to_recovery:
		return 0.18
	var from_move := from_name.contains("jog_") or from_name.contains("sidestep") or from_name.contains("idle")
	var to_move := to_name.contains("jog_") or to_name.contains("sidestep") or to_name.contains("idle")
	if from_move and to_move:
		return 0.30
	if from_move and not to_move:
		return 0.13
	if not from_move and to_move:
		return 0.25
	return 0.16


func _clip_running() -> bool:
	if lite_mode:
		return _is_loop(xbot_current_clip) or _clip_time < _xbot_clip_length(xbot_current_clip)
	return xbot_animation_player.is_playing()


func _xbot_clip_length(clip_name: String) -> float:
	var resolved := _resolve_xbot_clip(clip_name)
	if resolved.is_empty():
		return 0.0
	if lite_mode:
		return _baked[resolved].length
	return xbot_animation_player.get_animation(resolved).length


# Advances the pose. The body stays on its player: only the game moves it.
func _advance_clip(delta: float) -> void:
	_clip_time += delta * _clip_speed
	if not lite_mode:
		xbot_animation_player.advance(delta * _clip_speed)
		var rest := body_skeleton.get_bone_rest(_hips).origin
		var at := body_skeleton.get_bone_pose_position(_hips)
		body_skeleton.set_bone_pose_position(_hips, Vector3(rest.x, at.y, rest.z))
		return
	if not _baked.has(xbot_current_clip):
		return
	var data: Dictionary = _baked[xbot_current_clip]
	var time := fmod(_clip_time, data.length) if _is_loop(xbot_current_clip) else minf(_clip_time, data.length)
	var pose: Array = data.frames[mini(int(time * 20.0), data.frames.size() - 1)]
	# Exponential easing avoids a visible snap when switching the compact rig.
	var blend := 1.0 - exp(-delta * 13.5)
	for bone in BONES.size():
		body_skeleton.set_bone_pose_rotation(bone, body_skeleton.get_bone_pose_rotation(bone).slerp(pose[bone], blend))
	var height: float = body_skeleton.get_bone_pose_position(0).y
	body_skeleton.set_bone_pose_position(0, Vector3(0, lerpf(height, pose[BONES.size()], blend), 0))


func _xbot_action_clip(action: String) -> String:
	match action:
		"pass", "through_pass":
			return "kick_soccerball"
		"shoot":
			return "soccer_penalty_kick"
		"lob_pass", "lob_through":
			return "kick_up_soccerball"
		"volley":
			return "header_soccerball"
		"trap", "first_touch", "receive":
			return "receive_soccerball"
		"tackle":
			return "soccer_tackle"
		"slide":
			return "soccer_tackle"
		"dive":
			# The two saves dive to opposite sides.
			return "goalkeeper_diving_save_(2)" if dive_side > 0.0 else "goalkeeper_diving_save"
		"shield":
			return "stall_soccerball"
		"fall":
			return "fallen_idle"
		"recover":
			return "standing_up"
		_:
			return "offensive_idle"


func _animate_xbot(delta: float, can_sprint: bool) -> void:
	# Supporting players far from the ball need not evaluate 65-bone animation
	# tracks at 60 Hz. Their clips advance with accumulated time at 30 Hz;
	# selected players, keepers, nearby players and all active actions stay full-rate.
	if not is_user_controlled and not is_goalkeeper and animation_action == "idle" and is_instance_valid(ball):
		if global_position.distance_squared_to(ball.global_position) > 144.0:
			_animation_update_accumulator += delta
			if _animation_update_accumulator < (1.0 / 30.0):
				return
			delta = _animation_update_accumulator
			_animation_update_accumulator = 0.0
		else:
			_animation_update_accumulator = 0.0
	else:
		_animation_update_accumulator = 0.0
	_clear_smart_motion_overlay()
	_choose_clip(delta, can_sprint)
	_advance_clip(delta)
	_apply_smart_motion(delta)
	_apply_reaction_pose(delta)


# Short, event-driven gestures layered over the authored locomotion. The same
# pose offsets work on the full Mixamo rig and the baked low-poly skeleton.
func play_reaction(kind: String, duration: float = 1.4) -> void:
	if is_ragdolled or body_skeleton == null:
		return
	if kind not in ["celebrate", "frustrated", "appeal", "relief"]:
		return
	reaction_kind = kind
	reaction_duration = maxf(0.35, duration)
	reaction_time = reaction_duration
	reaction_elapsed = 0.0
	animation_action = "reaction"
	action_time = reaction_duration
	_holding = true


func _apply_reaction_pose(delta: float) -> void:
	if reaction_kind.is_empty() or body_skeleton == null or is_ragdolled:
		return
	reaction_elapsed += delta
	reaction_time = maxf(0.0, reaction_time - delta)
	if reaction_time <= 0.0:
		reaction_kind = ""
		if animation_action == "reaction":
			animation_action = "idle"
			action_time = 0.0
			_holding = false
		return
	var fade_in := clampf(reaction_elapsed / 0.16, 0.0, 1.0)
	var fade_out := clampf(reaction_time / 0.24, 0.0, 1.0)
	var strength := minf(fade_in, fade_out)
	var left_arm := "ArmL" if lite_mode else "mixamorig_LeftArm"
	var right_arm := "ArmR" if lite_mode else "mixamorig_RightArm"
	var left_forearm := "ForeL" if lite_mode else "mixamorig_LeftForeArm"
	var right_forearm := "ForeR" if lite_mode else "mixamorig_RightForeArm"
	var spine := "Spine" if lite_mode else "mixamorig_Spine"
	var head := "Head" if lite_mode else "mixamorig_Head"
	match reaction_kind:
		"celebrate":
			_smart_add_bone_rotation(left_arm, Quaternion(Vector3.RIGHT, -1.05 * strength) * Quaternion(Vector3.BACK, -0.18 * strength))
			_smart_add_bone_rotation(right_arm, Quaternion(Vector3.RIGHT, -1.05 * strength) * Quaternion(Vector3.BACK, 0.18 * strength))
			_smart_add_bone_rotation(left_forearm, Quaternion(Vector3.RIGHT, -0.28 * strength))
			_smart_add_bone_rotation(right_forearm, Quaternion(Vector3.RIGHT, -0.28 * strength))
			_smart_add_bone_rotation(spine, Quaternion(Vector3.RIGHT, 0.07 * strength))
		"frustrated":
			_smart_add_bone_rotation(left_arm, Quaternion(Vector3.BACK, -0.42 * strength))
			_smart_add_bone_rotation(right_arm, Quaternion(Vector3.BACK, 0.42 * strength))
			_smart_add_bone_rotation(left_forearm, Quaternion(Vector3.RIGHT, -0.72 * strength))
			_smart_add_bone_rotation(right_forearm, Quaternion(Vector3.RIGHT, -0.72 * strength))
			_smart_add_bone_rotation(spine, Quaternion(Vector3.RIGHT, 0.16 * strength))
			_smart_add_bone_rotation(head, Quaternion(Vector3.RIGHT, 0.22 * strength))
		"appeal":
			_smart_add_bone_rotation(left_arm, Quaternion(Vector3.BACK, -0.78 * strength))
			_smart_add_bone_rotation(right_arm, Quaternion(Vector3.BACK, 0.78 * strength))
			_smart_add_bone_rotation(left_forearm, Quaternion(Vector3.RIGHT, -0.18 * strength))
			_smart_add_bone_rotation(right_forearm, Quaternion(Vector3.RIGHT, -0.18 * strength))
			_smart_add_bone_rotation(head, Quaternion(Vector3.RIGHT, -0.08 * strength))
		"relief":
			_smart_add_bone_rotation(left_arm, Quaternion(Vector3.BACK, -0.30 * strength))
			_smart_add_bone_rotation(right_arm, Quaternion(Vector3.BACK, 0.30 * strength))
			_smart_add_bone_rotation(spine, Quaternion(Vector3.RIGHT, -0.06 * strength))


# A lightweight procedural pose layer. Mixamo supplies the broad motion while
# this layer continuously adjusts gaze, torso, arms and support-foot posture
# to the live ball and the player's actual velocity.
func _clear_smart_motion_overlay() -> void:
	if body_skeleton == null:
		_smart_overlay_bases.clear()
		return
	for bone_index in _smart_overlay_bases:
		var index := int(bone_index)
		if index >= 0 and index < body_skeleton.get_bone_count():
			body_skeleton.set_bone_pose_rotation(index, _smart_overlay_bases[bone_index])
	_smart_overlay_bases.clear()
	smart_motion_active = false


func _smart_find_bone(bone_name: String) -> int:
	if _smart_bone_indices.has(bone_name):
		return int(_smart_bone_indices[bone_name])
	var index := body_skeleton.find_bone(bone_name)
	if index >= 0:
		_smart_bone_indices[bone_name] = index
	return index


func _smart_add_bone_rotation(bone_name: String, offset: Quaternion) -> void:
	var bone_index := _smart_find_bone(bone_name)
	if bone_index < 0:
		return
	if not _smart_overlay_bases.has(bone_index):
		_smart_overlay_bases[bone_index] = body_skeleton.get_bone_pose_rotation(bone_index)
	var current_rotation := body_skeleton.get_bone_pose_rotation(bone_index)
	body_skeleton.set_bone_pose_rotation(bone_index, current_rotation * offset)


func _smart_set_bone_rotation(bone_index: int, rotation: Quaternion) -> void:
	if not _smart_overlay_bases.has(bone_index):
		_smart_overlay_bases[bone_index] = body_skeleton.get_bone_pose_rotation(bone_index)
	body_skeleton.set_bone_pose_rotation(bone_index, rotation)


# CCD inverse kinematics for a two-joint leg chain. The Mixamo clip supplies
# the broad action; this solver adjusts hip/knee so the foot can reach a live
# target without moving the CharacterBody3D or changing ball physics.
func _smart_solve_leg_ik(upper_name: String, lower_name: String, foot_name: String, target_world: Vector3, strength: float) -> void:
	var upper := _smart_find_bone(upper_name)
	var lower := _smart_find_bone(lower_name)
	var foot := _smart_find_bone(foot_name)
	if upper < 0 or lower < 0 or foot < 0 or strength <= 0.001:
		return
	var target := body_skeleton.to_local(target_world)
	# Keep both CCD passes for every player so supporting-player foot
	# placement retains the same precision as the controlled player's pose.
	var iterations := 2
	for iteration in iterations:
		for joint_step in 2:
			var joint := lower if joint_step == 0 else upper
			var joint_position := body_skeleton.get_bone_global_pose(joint).origin
			var end_position := body_skeleton.get_bone_global_pose(foot).origin
			var from_joint := end_position - joint_position
			var to_target := target - joint_position
			if from_joint.length_squared() < 0.0001 or to_target.length_squared() < 0.0001:
				continue
			var delta_global := Quaternion(from_joint.normalized(), to_target.normalized())
			delta_global = Quaternion.IDENTITY.slerp(delta_global, clampf(strength, 0.0, 1.0))
			var parent := body_skeleton.get_bone_parent(joint)
			var parent_basis := Basis.IDENTITY if parent < 0 else body_skeleton.get_bone_global_pose(parent).basis
			var rest_basis := body_skeleton.get_bone_rest(joint).basis
			var local_delta := rest_basis.inverse() * parent_basis.inverse() * Basis(delta_global) * parent_basis * rest_basis
			var next_pose := local_delta.get_rotation_quaternion() * body_skeleton.get_bone_pose_rotation(joint)
			if not _smart_overlay_bases.has(joint):
				_smart_overlay_bases[joint] = body_skeleton.get_bone_pose_rotation(joint)
			body_skeleton.set_bone_pose_rotation(joint, next_pose)
			body_skeleton.force_update_all_bone_transforms()


# Lock each foot to the pitch during its stance phase. The anchors are
# captured in world space, then the two-joint solver keeps the foot still while
# the body passes over it. A short reach limit prevents extreme leg stretching.
func _smart_apply_gait_foot_lock(weight: float) -> void:
	var gait_clip := xbot_current_clip.to_lower()
	var is_locomotion := gait_clip.contains("jog_") or gait_clip.contains("sidestep")
	var speed := Vector2(velocity.x, velocity.z).length()
	if not is_locomotion or speed < 0.45 or animation_action != "idle":
		_smart_left_foot_planted = false
		_smart_right_foot_planted = false
		_smart_previous_speed = speed
		return
	var clip_length := _xbot_clip_length(xbot_current_clip)
	if clip_length <= 0.001:
		return
	var phase := fposmod(_clip_time / clip_length, 1.0)
	var left_stance := phase < 0.58
	var right_stance := phase >= 0.50
	var root_position := global_position
	var left_index := _smart_find_bone("mixamorig_LeftFoot")
	var right_index := _smart_find_bone("mixamorig_RightFoot")
	if left_index < 0 or right_index < 0:
		return
	var left_world := body_skeleton.to_global(body_skeleton.get_bone_global_pose(left_index).origin)
	var right_world := body_skeleton.to_global(body_skeleton.get_bone_global_pose(right_index).origin)
	if left_stance:
		if not _smart_left_foot_planted or _smart_left_foot_anchor.distance_to(root_position) > 0.92:
			_smart_left_foot_anchor = left_world
			_smart_left_foot_anchor.y = root_position.y + 0.055
			_smart_left_foot_planted = true
		var left_strength := clampf(weight * (0.78 + speed * 0.025), 0.0, 0.92)
		_smart_solve_leg_ik("mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", _smart_left_foot_anchor, left_strength)
	else:
		_smart_left_foot_planted = false
	if right_stance:
		if not _smart_right_foot_planted or _smart_right_foot_anchor.distance_to(root_position) > 0.92:
			_smart_right_foot_anchor = right_world
			_smart_right_foot_anchor.y = root_position.y + 0.055
			_smart_right_foot_planted = true
		var right_strength := clampf(weight * (0.78 + speed * 0.025), 0.0, 0.92)
		_smart_solve_leg_ik("mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot", _smart_right_foot_anchor, right_strength)
	else:
		_smart_right_foot_planted = false
	_smart_previous_speed = speed


func _apply_smart_motion(delta: float) -> void:
	if not smart_motion_enabled or body_skeleton == null or lite_mode or is_ragdolled:
		return
	# Keep critical actors at the full physics rate. Contextual overlays for
	# supporting players update at 30 Hz while their authored clips still play
	# every physics tick, cutting redundant skeleton work without losing motion.
	if not is_user_controlled and not is_goalkeeper and animation_action == "idle":
		_smart_motion_accumulator += delta
		if _smart_motion_accumulator < (1.0 / 30.0):
			return
		delta = _smart_motion_accumulator
		_smart_motion_accumulator = 0.0
	else:
		_smart_motion_accumulator = 0.0
	# Keep the full authored Mixamo animation on every player, but reserve the
	# expensive live pose/IK layer for players involved in the nearby play.
	# Goalkeepers and active actions always retain their contextual response.
	if not is_goalkeeper and not is_user_controlled and animation_action == "idle" and is_instance_valid(ball):
		if global_position.distance_squared_to(ball.global_position) > 144.0:
			_smart_left_foot_planted = false
			_smart_right_foot_planted = false
			return
	var weight := clampf(smart_motion_strength, 0.0, 1.0)
	if weight <= 0.001:
		return

	# Aim slightly ahead of a moving ball so players anticipate its path.
	var target_position := global_position + global_transform.basis * Vector3(0.0, 0.0, -1.0) * 8.0
	if is_instance_valid(ball):
		target_position = ball.global_position
		if ball is RigidBody3D:
			target_position += (ball as RigidBody3D).linear_velocity * 0.16
	var to_target := target_position - body_skeleton.global_position
	var target_distance := to_target.length()
	var target_local := Vector3(0.0, 0.0, 1.0)
	if target_distance > 0.05:
		target_local = body_skeleton.global_transform.basis.inverse() * to_target.normalized()

	var ball_attention := 1.0 - clampf(target_distance / 14.0, 0.0, 1.0)
	# Keep contextual upper-body motion broad, but reserve expensive leg IK for
	# players directly involved in the play or protecting a goal.
	var detailed_motion := is_user_controlled or is_goalkeeper or target_distance < 2.4 or animation_action != "idle"
	var gaze_yaw := clampf(atan2(target_local.x, target_local.z), -0.85, 0.85)
	var gaze_pitch := clampf(-atan2(target_local.y, Vector2(target_local.x, target_local.z).length()), -0.38, 0.38)
	var local_velocity := body_skeleton.global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var speed := Vector2(velocity.x, velocity.z).length()
	var forward_speed := clampf(local_velocity.z / 7.0, -1.0, 1.0)
	var lateral_speed := clampf(local_velocity.x / 6.0, -1.0, 1.0)
	var action_focus := 1.0 if animation_action in ["pass", "through_pass", "lob_pass", "lob_through", "shoot", "tackle", "slide", "trap", "receive", "dive"] else 0.55
	var challenge := ball_attention * action_focus * weight

	# Head, neck and torso share the tracking turn instead of snapping the face.
	_smart_add_bone_rotation("mixamorig_Spine", Quaternion(Vector3.UP, gaze_yaw * 0.10 * ball_attention * weight))
	_smart_add_bone_rotation("mixamorig_Spine2", Quaternion(Vector3.UP, gaze_yaw * 0.16 * ball_attention * weight) * Quaternion(Vector3.RIGHT, -forward_speed * 0.035 * weight))
	_smart_add_bone_rotation("mixamorig_Neck", Quaternion(Vector3.UP, gaze_yaw * 0.30 * ball_attention * weight))
	_smart_add_bone_rotation("mixamorig_Head", Quaternion(Vector3.UP, gaze_yaw * 0.48 * ball_attention * weight) * Quaternion(Vector3.RIGHT, gaze_pitch * 0.55 * weight))

	# Arms counterbalance cuts and open for challenges. Goalkeepers spread their
	# reach toward the predicted ball lane and raise it for high incoming balls.
	var arm_swing := clampf(forward_speed * 0.10, -0.13, 0.13)
	var arm_balance := lateral_speed * 0.12
	var keeper_reach := 0.0
	if is_goalkeeper:
		keeper_reach = clampf(target_local.x * 0.30, -0.28, 0.28) * ball_attention * weight
	var high_ball := clampf(target_local.y * 0.22, -0.12, 0.24) * ball_attention * weight if is_goalkeeper else 0.0
	_smart_add_bone_rotation("mixamorig_LeftArm", Quaternion(Vector3.RIGHT, -arm_swing - high_ball) * Quaternion(Vector3.BACK, -arm_balance - challenge * 0.10 - keeper_reach))
	_smart_add_bone_rotation("mixamorig_RightArm", Quaternion(Vector3.RIGHT, arm_swing - high_ball) * Quaternion(Vector3.BACK, arm_balance + challenge * 0.10 + keeper_reach))
	_smart_add_bone_rotation("mixamorig_LeftForeArm", Quaternion(Vector3.RIGHT, challenge * 0.08 - high_ball * 0.5))
	_smart_add_bone_rotation("mixamorig_RightForeArm", Quaternion(Vector3.RIGHT, challenge * 0.08 - high_ball * 0.5))

	# Procedural two-segment leg posture: hips aim the support leg at the ball,
	# knees flex as the contact point gets close, and ankles angle for a touch.
	# The authored kick/tackle clips remain responsible for the large motion.
	var close_reach := (1.0 - clampf(target_distance / 2.0, 0.0, 1.0)) * weight
	var action_is_kick := animation_action in ["pass", "through_pass", "lob_pass", "lob_through", "shoot", "volley"]
	var action_is_tackle := animation_action in ["tackle", "slide"]
	if detailed_motion and target_distance < 2.6 and speed < 5.2:
		var left_is_near := target_local.x < 0.0
		var support_hip := "mixamorig_LeftUpLeg" if left_is_near else "mixamorig_RightUpLeg"
		var support_knee := "mixamorig_LeftLeg" if left_is_near else "mixamorig_RightLeg"
		var support_foot := "mixamorig_LeftFoot" if left_is_near else "mixamorig_RightFoot"
		var foot_yaw := clampf(gaze_yaw * 0.20, -0.18, 0.18) * close_reach
		var knee_flex := clampf(0.10 + (1.0 - target_distance / 2.6) * 0.34, 0.10, 0.44) * weight
		_smart_add_bone_rotation(support_hip, Quaternion(Vector3.UP, foot_yaw) * Quaternion(Vector3.RIGHT, -clampf(target_local.y, -0.3, 0.5) * 0.10 * close_reach))
		_smart_add_bone_rotation(support_knee, Quaternion(Vector3.RIGHT, -knee_flex))
		_smart_add_bone_rotation(support_foot, Quaternion(Vector3.RIGHT, clampf(target_local.y * 0.18, -0.12, 0.12) * close_reach))

		# Plant the approaching foot at its current ground contact instead of
		# dragging it toward the ball. This reduces skating during a controlled
		# approach while leaving lifted swing-phase feet alone.
		if not action_is_kick and not action_is_tackle and target_distance < 1.85:
			var foot_name := "mixamorig_LeftFoot" if left_is_near else "mixamorig_RightFoot"
			var foot_index := _smart_find_bone(foot_name)
			var foot_world := body_skeleton.to_global(body_skeleton.get_bone_global_pose(foot_index).origin)
			if foot_world.y <= global_position.y + 0.38:
				var planted_world := foot_world
				planted_world.y = global_position.y + 0.055
				var ik_strength := (1.0 - clampf(target_distance / 1.85, 0.0, 1.0)) * weight * 0.72
				if left_is_near:
					_smart_solve_leg_ik("mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", planted_world, ik_strength)
				else:
					_smart_solve_leg_ik("mixamorig_RightUpLeg", "mixamorig_RightLeg", "mixamorig_RightFoot", planted_world, ik_strength)

	# During passes and shots, keep the non-kicking (left) foot beside the ball.
	# The target is grounded and slightly behind the ball so the player braces
	# before the authored right-foot swing reaches contact.
	if detailed_motion and action_is_kick and target_distance < 2.4 and is_instance_valid(ball):
		var forward := -global_transform.basis.z
		var support_target := ball.global_position - forward * 0.24 - global_transform.basis.x * 0.28
		support_target.y = global_position.y + 0.055
		var support_strength := (1.0 - clampf(target_distance / 2.4, 0.0, 1.0)) * weight * 0.76
		_smart_solve_leg_ik("mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot", support_target, support_strength)

	# Goalkeepers lower their centre of mass and widen their ready posture as
	# the ball enters the danger area, before a save action is triggered.
	if is_goalkeeper and target_distance < 7.0 and animation_action not in ["dive", "fall", "recover"]:
		var keeper_ready := (1.0 - clampf(target_distance / 7.0, 0.0, 1.0)) * weight
		var lateral_anticipation := clampf(target_local.x * 0.34, -0.30, 0.30) * keeper_ready
		var vertical_anticipation := clampf(target_local.y * 0.18, -0.10, 0.18) * keeper_ready
		_smart_add_bone_rotation("mixamorig_Hips", Quaternion(Vector3.RIGHT, -0.075 * keeper_ready) * Quaternion(Vector3.UP, -lateral_anticipation * 0.18))
		_smart_add_bone_rotation("mixamorig_Spine", Quaternion(Vector3.BACK, lateral_anticipation * 0.22) * Quaternion(Vector3.RIGHT, -vertical_anticipation * 0.20))
		_smart_add_bone_rotation("mixamorig_LeftUpLeg", Quaternion(Vector3.RIGHT, -0.13 * keeper_ready) * Quaternion(Vector3.BACK, -0.07 * keeper_ready))
		_smart_add_bone_rotation("mixamorig_RightUpLeg", Quaternion(Vector3.RIGHT, -0.13 * keeper_ready) * Quaternion(Vector3.BACK, 0.07 * keeper_ready))
		_smart_add_bone_rotation("mixamorig_LeftArm", Quaternion(Vector3.RIGHT, -vertical_anticipation) * Quaternion(Vector3.BACK, -lateral_anticipation))
		_smart_add_bone_rotation("mixamorig_RightArm", Quaternion(Vector3.RIGHT, -vertical_anticipation) * Quaternion(Vector3.BACK, lateral_anticipation))

	# Keep the support foot planted through each locomotion stance phase.
	if detailed_motion:
		_smart_apply_gait_foot_lock(weight)
	else:
		_smart_left_foot_planted = false
		_smart_right_foot_planted = false

	# Action-specific balance makes the same authored clips react to the
	# actual contest instead of playing as fixed canned gestures.
	if action_is_kick:
		_smart_add_bone_rotation("mixamorig_Hips", Quaternion(Vector3.RIGHT, -0.045 * weight) * Quaternion(Vector3.UP, gaze_yaw * 0.08 * weight))
		_smart_add_bone_rotation("mixamorig_LeftUpLeg", Quaternion(Vector3.RIGHT, 0.08 * weight))
	elif action_is_tackle and target_distance < 3.0:
		var reach := (1.0 - clampf(target_distance / 3.0, 0.0, 1.0)) * weight
		var lead_leg := "mixamorig_RightUpLeg" if target_local.x >= 0.0 else "mixamorig_LeftUpLeg"
		var lead_knee := "mixamorig_RightLeg" if target_local.x >= 0.0 else "mixamorig_LeftLeg"
		_smart_add_bone_rotation("mixamorig_Hips", Quaternion(Vector3.RIGHT, -0.10 * reach) * Quaternion(Vector3.UP, gaze_yaw * 0.12 * reach))
		_smart_add_bone_rotation(lead_leg, Quaternion(Vector3.RIGHT, -0.20 * reach))
		_smart_add_bone_rotation(lead_knee, Quaternion(Vector3.RIGHT, -0.16 * reach))
		_smart_add_bone_rotation("mixamorig_Spine", Quaternion(Vector3.RIGHT, 0.12 * reach))
		_smart_add_bone_rotation("mixamorig_LeftArm", Quaternion(Vector3.BACK, -0.16 * reach))
		_smart_add_bone_rotation("mixamorig_RightArm", Quaternion(Vector3.BACK, 0.16 * reach))
		_smart_add_bone_rotation("mixamorig_LeftForeArm", Quaternion(Vector3.RIGHT, -0.10 * reach))
		_smart_add_bone_rotation("mixamorig_RightForeArm", Quaternion(Vector3.RIGHT, -0.10 * reach))
	elif animation_action == "shield" and target_distance < 2.8:
		var brace := (1.0 - clampf(target_distance / 2.8, 0.0, 1.0)) * weight
		var protect_side := -1.0 if target_local.x < 0.0 else 1.0
		_smart_add_bone_rotation("mixamorig_Hips", Quaternion(Vector3.RIGHT, -0.12 * brace) * Quaternion(Vector3.UP, -gaze_yaw * 0.18 * brace))
		_smart_add_bone_rotation("mixamorig_Spine", Quaternion(Vector3.RIGHT, -0.08 * brace) * Quaternion(Vector3.UP, -gaze_yaw * 0.10 * brace))
		_smart_add_bone_rotation("mixamorig_LeftArm", Quaternion(Vector3.BACK, -0.28 * brace * protect_side))
		_smart_add_bone_rotation("mixamorig_RightArm", Quaternion(Vector3.BACK, 0.28 * brace * protect_side))
		_smart_add_bone_rotation("mixamorig_LeftForeArm", Quaternion(Vector3.RIGHT, -0.18 * brace))
		_smart_add_bone_rotation("mixamorig_RightForeArm", Quaternion(Vector3.RIGHT, -0.18 * brace))
		_smart_add_bone_rotation("mixamorig_LeftUpLeg", Quaternion(Vector3.RIGHT, -0.12 * brace) * Quaternion(Vector3.BACK, -0.08 * brace))
		_smart_add_bone_rotation("mixamorig_RightUpLeg", Quaternion(Vector3.RIGHT, -0.12 * brace) * Quaternion(Vector3.BACK, 0.08 * brace))

	smart_motion_active = not _smart_overlay_bases.is_empty()



func _xbot_movement_threshold(current_clip: String) -> float:
	var current_name := current_clip.trim_prefix("floodlight_").trim_prefix("floodlight/")
	var was_locomoting := current_name.contains("jog_") or current_name.contains("sidestep")
	return 0.22 if was_locomoting else 0.36


func _choose_clip(delta: float, can_sprint: bool) -> void:
	if action_time > 0.0:
		action_time = maxf(0.0, action_time - delta)
		if action_time > 0.0:
			return
	animation_action = "idle"
	# Standing still, a move plays through to its end; running cuts into the jog.
	if _holding and _clip_running() and Vector2(velocity.x, velocity.z).length() < 0.6:
		return
	_holding = false

	var local_velocity := global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var speed := Vector2(velocity.x, velocity.z).length()
	# Hysteresis prevents idle/jog flicker when momentum settles around zero.
	var movement_threshold := _xbot_movement_threshold(xbot_current_clip)
	var clip := "goalkeeper_idle" if is_goalkeeper else "offensive_idle"
	if speed > movement_threshold:
		var forward := -local_velocity.z
		var lateral := local_velocity.x
		if forward < -1.0:
			clip = "jog_backward"
		elif absf(lateral) > absf(forward) * 1.25:
			clip = "jog_strafe_left" if lateral < 0.0 else "jog_strafe_right"
		elif forward > 0.8 and absf(lateral) > 1.4:
			clip = "jog_forward_diagonal"
		else:
			clip = "jog_forward" if not is_goalkeeper else "goalkeeper_sidestep"
	if _resolve_xbot_clip(clip) != xbot_current_clip or not _clip_running():
		_play_xbot_clip(clip)
	var target_clip_speed := clampf(speed / 4.6, 0.78, 1.42 if can_sprint else 1.12) if speed > movement_threshold else 1.0
	_clip_speed = move_toward(_clip_speed, target_clip_speed, delta * 3.2)


func _update_xbot_fall(delta: float) -> void:
	_clear_smart_motion_overlay()
	down_time -= delta
	velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	_advance_clip(delta)
	if down_time > 0.0:
		return
	if not xbot_recovering:
		xbot_recovering = true
		down_time = maxf(0.4, _xbot_clip_length("standing_up"))
		_play_xbot_clip("standing_up", true)
	else:
		reset_state()


func _bone_origin(bone_name: String) -> Vector3:
	return body_skeleton.get_bone_global_rest(body_skeleton.find_bone(bone_name)).origin


func _build_mesh(shirt: Color, skin: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shorts := shirt.darkened(0.6)
	var dark := Color(0.06, 0.05, 0.05)
	_part(st, "Pelvis", Vector3(0, -0.10, 0), Vector3(0, 0.12, 0), 0.17, 0.16, shorts)
	# Keep the core lean and athletic instead of using the oversized barrel torso.
	_part(st, "Spine", Vector3(0, 0, 0), Vector3(0, 0.26, 0), 0.13, 0.15, shirt)
	_part(st, "Chest", Vector3(0, -0.02, 0), Vector3(0, 0.24, 0), 0.15, 0.17, shirt)
	_part(st, "Neck", Vector3(0, -0.03, 0), Vector3(0, 0.10, 0), 0.055, 0.065, skin)
	_part(st, "Head", Vector3(0, -0.06, 0), Vector3(0, 0.05, 0), 0.06, 0.06, skin)
	_part(st, "Head", Vector3(0, 0.02, 0), Vector3(0, 0.14, 0), 0.09, 0.135, skin)
	_part(st, "Head", Vector3(0, 0.14, 0), Vector3(0, 0.23, 0), 0.135, 0.10, skin)
	_part(st, "Head", Vector3(0, 0.19, 0.02), Vector3(0, 0.27, 0.02), 0.14, 0.08, dark)
	for side in ["L", "R"]:
		var shoulder_sign := -1.0 if side == "L" else 1.0
		_part(st, "Clav" + side, Vector3.ZERO, Vector3(shoulder_sign * 0.07, 0, 0), 0.065, 0.058, shirt)
		# Rounded shoulder cap follows its own upper-arm pivot instead of the torso.
		_part(st, "Shoulder" + side, Vector3(0, 0.04, 0), Vector3(0, -0.09, 0), 0.09, 0.075, shirt)
		_part(st, "Arm" + side, Vector3(0, 0.03, 0), Vector3(0, -0.14, 0), 0.082, 0.07, shirt)
		_part(st, "Arm" + side, Vector3(0, -0.14, 0), Vector3(0, -0.30, 0), 0.058, 0.05, skin)
		_part(st, "Fore" + side, Vector3(0, 0, 0), Vector3(0, -0.25, 0), 0.052, 0.038, skin)
		_part(st, "Fore" + side, Vector3(0, -0.25, 0), Vector3(0, -0.33, 0), 0.05, 0.035, skin)
		_part(st, "Hand" + side, Vector3(0, 0, 0), Vector3(0, -0.07, 0.025), 0.045, 0.038, skin)
		_part(st, "Thigh" + side, Vector3(0, 0.02, 0), Vector3(0, -0.23, 0), 0.105, 0.09, shorts)
		_part(st, "Thigh" + side, Vector3(0, -0.23, 0), Vector3(0, -0.42, 0), 0.078, 0.062, skin)
		_part(st, "Shin" + side, Vector3(0, 0.01, 0), Vector3(0, -0.39, 0), 0.072, 0.05, shirt)
		_part(st, "Foot" + side, Vector3(0, -0.02, 0.07), Vector3(0, -0.04, -0.18), 0.075, 0.055, dark)
		_part(st, "Toe" + side, Vector3.ZERO, Vector3(0, 0, -0.10), 0.055, 0.035, dark)
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	st.set_material(_material)
	return st.commit()


# A six-sided tapered segment, fully weighted to one bone.
func _part(st: SurfaceTool, bone_name: String, from: Vector3, to: Vector3, r_from: float, r_to: float, color: Color) -> void:
	var bone := body_skeleton.find_bone(bone_name)
	var origin := _bone_origin(bone_name)
	var a := origin + from
	var b := origin + to
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.UP).normalized()
	var v := axis.cross(u)
	for i in 6:
		var d0 := u * cos(TAU * i / 6.0) + v * sin(TAU * i / 6.0)
		var d1 := u * cos(TAU * (i + 1) / 6.0) + v * sin(TAU * (i + 1) / 6.0)
		var normal := (d0 + d1).normalized()
		_tri(st, bone, color, a + d0 * r_from, b + d0 * r_to, b + d1 * r_to, normal)
		_tri(st, bone, color, a + d0 * r_from, b + d1 * r_to, a + d1 * r_from, normal)
		_tri(st, bone, color, a, a + d0 * r_from, a + d1 * r_from, -axis)
		_tri(st, bone, color, b, b + d0 * r_to, b + d1 * r_to, axis)


func _tri(st: SurfaceTool, bone: int, color: Color, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	# Godot treats clockwise triangles as front faces.
	var points := [a, c, b] if (b - a).cross(c - a).dot(normal) > 0.0 else [a, b, c]
	for point: Vector3 in points:
		st.set_color(color)
		st.set_normal(normal)
		st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
		st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		st.add_vertex(point)


func play_action(action: String, duration: float = 0.42) -> void:
	if is_ragdolled:
		return
	animation_action = action
	action_duration = maxf(0.12, duration)
	if uses_clips():
		var clip := _xbot_action_clip(action)
		var start: float = CLIP_START.get(clip, 0.0)
		if _play_xbot_clip(clip, true, start):
			_holding = true
			action_duration = CLIP_LOCK.get(clip, clampf(_xbot_clip_length(clip) - start, 0.12, 0.6))
	action_time = action_duration


func play_dive(direction: Vector3) -> void:
	var local := global_transform.basis.inverse() * direction
	dive_side = 1.0 if local.x >= 0.0 else -1.0
	velocity += Vector3(direction.x, 0.0, direction.z).normalized() * 4.5
	play_action("dive", 0.75)


# Knockdown: the body topples in the direction of the hit, slides, then gets up.
func start_ragdoll(impulse: Vector3, duration: float = 0.95) -> void:
	if is_ragdolled or model == null:
		return
	var local := global_transform.basis.inverse() * Vector3(impulse.x, 0.0, impulse.z)
	if local.length() < 0.1:
		local = Vector3.BACK
	fall_axis = Vector3.UP.cross(local.normalized()).normalized()
	velocity = Vector3(impulse.x, 0.0, impulse.z)
	down_duration = maxf(0.8, duration)
	down_time = down_duration
	action_time = 0.0
	xbot_recovering = false
	xbot_recover_time = 0.0
	is_ragdolled = true
	sprinting = false
	if uses_clips():
		down_time = maxf(0.8, _xbot_clip_length("soccer_trip"))
		_play_xbot_clip("soccer_trip", true)


func reset_state() -> void:
	_clear_smart_motion_overlay()
	reaction_kind = ""
	reaction_time = 0.0
	reaction_duration = 0.0
	reaction_elapsed = 0.0
	is_ragdolled = false
	xbot_recovering = false
	xbot_recover_time = 0.0
	stamina = 100.0
	action_time = 0.0
	animation_action = "idle"
	if model:
		model.basis = Basis.from_scale(Vector3.ONE * MODEL_SCALE)
		model.position = Vector3.ZERO
	_holding = false
	if uses_clips():
		_play_xbot_clip("goalkeeper_idle" if is_goalkeeper else "offensive_idle", true)


func apply_replay_animation(clip_name: String, clip_time: float) -> void:
	if not uses_clips():
		return
	var resolved := _resolve_xbot_clip(clip_name)
	if resolved.is_empty():
		return
	xbot_current_clip = resolved
	_clip_time = maxf(0.0, clip_time)
	_clip_speed = 1.0
	if lite_mode:
		var data: Dictionary = _baked[resolved]
		var sample_time := fposmod(_clip_time, data.length) if _is_loop(resolved) else minf(_clip_time, data.length)
		var frames: Array = data.frames
		var pose: Array = frames[mini(int(sample_time * 20.0), frames.size() - 1)]
		for bone in BONES.size():
			body_skeleton.set_bone_pose_rotation(bone, pose[bone])
		body_skeleton.set_bone_pose_position(0, Vector3(0.0, pose[BONES.size()], 0.0))
		return
	if xbot_animation_player.current_animation != resolved:
		xbot_animation_player.play(resolved, 0.0)
	xbot_animation_player.seek(minf(_clip_time, _xbot_clip_length(resolved)), true)
	xbot_animation_player.advance(0.0)


func _physics_process(delta: float) -> void:
	if is_ragdolled:
		_update_fall(delta)
		return
	var desired := move_direction
	desired.y = 0.0
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	var can_sprint := sprinting and desired.length_squared() > 0.01 
	var effective_speed := move_speed * PACE * (lerpf(1.3, sprint_multiplier, clampf(stamina / 40.0, 0.0, 1.0)) if can_sprint else 1.0)
	if can_sprint:
		stamina = maxf(0.0, stamina - sprint_drain_per_second * delta)
	else:
		stamina = minf(100.0, stamina + stamina_recovery_per_second * delta)
	var target_velocity := desired * effective_speed
	# Momentum: speed builds gradually, braking is quicker, sharp turns cost pace.
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration * 0.4
	if target_velocity.length() < flat.length() - 0.5:
		rate = acceleration * 0.75
	elif flat.length() > 3.0 and flat.angle_to(target_velocity) > 1.2:
		rate = acceleration * 0.55
		target_velocity *= 0.45
	flat = flat.move_toward(target_velocity, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	if desired.length_squared() > 0.01:
		var target_angle := atan2(-desired.x, -desired.z)
		rotation.y = rotate_toward(rotation.y, target_angle, turn_speed * lerpf(1.2, 0.65, clampf(flat.length() / 8.0, 0.0, 1.0)) * delta)
	move_and_slide()
	_animate(delta, can_sprint)


func _update_fall(delta: float) -> void:
	if uses_clips():
		_update_xbot_fall(delta)
		return
	down_time -= delta
	velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()
	var elapsed := down_duration - down_time
	var falling := clampf(elapsed / 0.3, 0.0, 1.0)
	var amount := minf(falling * falling, clampf(down_time / 0.4, 0.0, 1.0))
	_tilt(fall_axis, 1.5 * amount)
	body_skeleton.reset_bone_poses()
	var flail := sin(elapsed * 11.0) * clampf(1.0 - elapsed, 0.0, 1.0)
	_pose("ArmL", 0.8 * amount + flail, -1.1 * amount)
	_pose("ArmR", 0.8 * amount - flail, 1.1 * amount)
	_pose("ThighL", 0.5 * amount + flail * 0.5)
	_pose("ShinL", -0.9 * amount)
	_pose("ThighR", 0.2 * amount - flail * 0.5)
	_pose("ShinR", -0.4 * amount)
	if down_time <= 0.0:
		reset_state()


func _tilt(axis: Vector3, angle: float) -> void:
	model.basis = Basis(axis, angle).scaled(Vector3.ONE * MODEL_SCALE)
	model.position.y = 0.2 * sin(clampf(angle, 0.0, PI * 0.5))


# Rotations: +x swings a limb forward, z swings it sideways.
func _pose(bone_name: String, x: float, z: float = 0.0) -> void:
	var bone := body_skeleton.find_bone(bone_name)
	body_skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.BACK, z) * Quaternion(Vector3.RIGHT, x))


func _animate(delta: float, can_sprint: bool) -> void:
	if model == null or body_skeleton == null:
		return
	if uses_clips():
		_animate_xbot(delta, can_sprint)
		return
	body_skeleton.reset_bone_poses()
	_tilt(Vector3.RIGHT, 0.0)

	# Read movement in the player's facing space. This lets the same gait
	# naturally handle forward running, backpedalling and lateral movement.
	var local_velocity := global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var speed := Vector2(velocity.x, velocity.z).length()
	var movement := clampf(speed / 1.4, 0.0, 1.0)
	gait_weight = move_toward(gait_weight, movement, delta * 5.5)
	idle_phase = fmod(idle_phase + delta * 1.7, TAU)
	var forward := clampf(-local_velocity.z / 6.5, -1.0, 1.0)
	var lateral := clampf(local_velocity.x / 5.5, -1.0, 1.0)
	var sprint_weight := clampf((speed - move_speed * PACE * 0.72) / 2.8, 0.0, 1.0) if can_sprint else 0.0
	var cadence := lerpf(3.0, 8.8, clampf(speed / 8.5, 0.0, 1.0))
	gait_phase = fmod(gait_phase + delta * cadence, TAU)
	var swing := sin(gait_phase)
	var lift := maxf(0.0, cos(gait_phase))
	var stride := gait_weight * lerpf(0.58, 1.0, sprint_weight)
	var direction_sign := -1.0 if forward < -0.12 else 1.0
	var side_step := absf(lateral) * gait_weight

	# Locomotion layer: different stride length and posture for walk, jog,
	# sprint and reverse movement, with lateral footwork for jockeying.
	var left_swing := swing * stride * direction_sign + lateral * 0.22 * gait_weight
	var right_swing := -swing * stride * direction_sign + lateral * 0.22 * gait_weight
	_pose("ThighL", left_swing)
	_pose("ThighR", right_swing)
	_pose("ShinL", -(0.12 + maxf(0.0, lift * direction_sign) * 1.35) * gait_weight)
	_pose("ShinR", -(0.12 + maxf(0.0, -lift * direction_sign) * 1.35) * gait_weight)
	_pose("ArmL", -left_swing * 0.82 - lateral * 0.12, -0.10 - side_step * 0.12)
	_pose("ArmR", -right_swing * 0.82 - lateral * 0.12, 0.10 - side_step * 0.12)
	_pose("ForeL", 0.18 + gait_weight * 0.62)
	_pose("ForeR", 0.18 + gait_weight * 0.62)

	# Lean into acceleration and turns. The head counterbalances the torso
	# slightly to keep the silhouette readable from the broadcast camera.
	var forward_lean := clampf(forward, -0.45, 1.0) * (0.10 + sprint_weight * 0.22)
	var side_lean := -lateral * 0.16 * gait_weight
	_pose("Spine", -forward_lean, side_lean)
	_pose("Head", forward_lean * 0.22, -side_lean * 0.35)
	var bob := absf(cos(gait_phase * 2.0)) * 0.045 * gait_weight
	var breathing := sin(idle_phase) * 0.012 * (1.0 - gait_weight)
	body_skeleton.set_bone_pose_position(0, Vector3(0.0, 0.93 + bob + breathing, 0.0))

	# Goalkeepers hold a compact ready stance while stationary, but use the
	# same locomotion layer when moving across the goal.
	if is_goalkeeper and speed < 1.0:
		var ready_bob := sin(idle_phase * 1.8) * 0.018
		_pose("ArmL", 0.42 + ready_bob, -0.62)
		_pose("ArmR", 0.42 + ready_bob, 0.62)
		_pose("ThighL", 0.28, -0.10)
		_pose("ThighR", 0.28, 0.10)
		_pose("ShinL", -0.52)
		_pose("ShinR", -0.52)
		body_skeleton.set_bone_pose_position(0, Vector3(0.0, 0.87 + ready_bob, 0.0))

	if action_time <= 0.0:
		animation_action = "sprint" if sprint_weight > 0.5 else ("jog" if gait_weight > 0.15 else "idle")
		return
	action_time = maxf(0.0, action_time - delta)
	_animate_action(1.0 - action_time / action_duration)


func _animate_action(t: float) -> void:
	var arc := sin(t * PI)
	match animation_action:
		"pass", "shoot", "lob_pass", "through_pass", "lob_through", "volley":
			var is_shot := animation_action == "shoot" or animation_action == "volley"
			var force := 1.0 if is_shot else 0.62
			var lift := 0.42 if animation_action == "lob_pass" or animation_action == "lob_through" or animation_action == "volley" else 0.0
			var backswing := smoothstep(0.0, 0.34, t)
			var follow_through := 1.0 - smoothstep(0.34, 1.0, t)
			var hip := lerpf(-0.82, 1.55 + lift, backswing) * follow_through
			_pose("ThighR", hip * force)
			_pose("ShinR", -1.25 * force * follow_through)
			_pose("ThighL", -0.12 * arc)
			_pose("ShinL", -0.22 * arc)
			_pose("Spine", 0.16 * arc * force - 0.08, -0.12 * arc)
			_pose("ArmL", 0.82 * arc, -0.82 * arc)
			_pose("ArmR", -0.72 * arc, 0.42 * arc)
		"trap", "first_touch", "receive":
			var cushion := sin(t * PI)
			_pose("ThighR", 0.58 * cushion, 0.12 * cushion)
			_pose("ShinR", -0.92 * cushion)
			_pose("Spine", -0.12 * cushion)
			_pose("ArmL", 0.28 * cushion, -0.32 * cushion)
			_pose("ArmR", 0.28 * cushion, 0.32 * cushion)
		"tackle":
			_pose("ThighR", 1.1 * arc)
			_pose("ShinR", -0.2)
			_pose("Spine", -0.4 * arc)
			_pose("ArmL", 0.55 * arc, -0.55 * arc)
			_pose("ArmR", 0.55 * arc, 0.55 * arc)
		"slide":
			var low := minf(1.0, arc * 1.8)
			_tilt(Vector3.RIGHT, 1.15 * low)
			_pose("ThighR", 0.45 * low)
			_pose("ThighL", 0.1)
			_pose("ShinL", -1.5 * low)
			_pose("ShinR", 0.0)
			_pose("ArmL", -0.6 * low, -0.8)
			_pose("ArmR", -0.6 * low, 0.8)
		"dive":
			var stretch := minf(1.0, arc * 1.7)
			_tilt(Vector3.FORWARD, dive_side * 1.35 * stretch)
			_pose("ArmL", 0.0, -2.9 * stretch)
			_pose("ArmR", 0.0, 2.9 * stretch)
			_pose("ThighL", 0.0, -0.3 * stretch)
			_pose("ThighR", 0.0, 0.3 * stretch)
		"shield":
			var brace := sin(t * PI)
			_pose("Spine", -0.32 * brace)
			_pose("ThighL", 0.24 * brace, -0.18)
			_pose("ThighR", 0.24 * brace, 0.18)
			_pose("ArmL", 0.42 * brace, -0.8 * brace)
			_pose("ArmR", 0.42 * brace, 0.8 * brace)
