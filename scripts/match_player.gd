extends CharacterBody3D
class_name MatchPlayer
## Low-poly footballer: one shared skinned mesh per kit, 13 bones, code-driven animation and falls.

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
var is_ragdolled: bool = false
var down_time: float = 0.0
var down_duration: float = 1.0
var fall_axis := Vector3.RIGHT
var dive_side: float = 1.0

const MODEL_SCALE := 1.15
# Overall game speed. Lower is slower and more deliberate.
const PACE := 0.72
# name, parent, offset from parent (metres). Players face -Z.
const BONES := [
	["Pelvis", "", Vector3(0, 0.93, 0)], ["Spine", "Pelvis", Vector3(0, 0.10, 0)], ["Head", "Spine", Vector3(0, 0.52, 0)],
	["ArmL", "Spine", Vector3(-0.25, 0.43, 0)], ["ForeL", "ArmL", Vector3(0, -0.29, 0)],
	["ArmR", "Spine", Vector3(0.25, 0.43, 0)], ["ForeR", "ArmR", Vector3(0, -0.29, 0)],
	["ThighL", "Pelvis", Vector3(-0.11, -0.05, 0)], ["ShinL", "ThighL", Vector3(0, -0.41, 0)], ["FootL", "ShinL", Vector3(0, -0.39, 0)],
	["ThighR", "Pelvis", Vector3(0.11, -0.05, 0)], ["ShinR", "ThighR", Vector3(0, -0.41, 0)], ["FootR", "ShinR", Vector3(0, -0.39, 0)]]
const SKINS := [Color(0.80, 0.58, 0.42), Color(0.62, 0.42, 0.29), Color(0.42, 0.27, 0.18)]

static var _mesh_cache := {}
static var _material: StandardMaterial3D


func build_humanoid(team_material: Material) -> void:
	var shirt := (team_material as StandardMaterial3D).albedo_color
	if is_goalkeeper:
		shirt = Color(0.95, 0.75, 0.05) if is_home_team else Color(0.1, 0.75, 0.35)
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


func _bone_origin(bone_name: String) -> Vector3:
	return body_skeleton.get_bone_global_rest(body_skeleton.find_bone(bone_name)).origin


func _build_mesh(shirt: Color, skin: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shorts := shirt.darkened(0.6)
	var dark := Color(0.06, 0.05, 0.05)
	_part(st, "Pelvis", Vector3(0, -0.10, 0), Vector3(0, 0.12, 0), 0.17, 0.16, shorts)
	_part(st, "Spine", Vector3(0, 0, 0), Vector3(0, 0.48, 0), 0.155, 0.23, shirt)
	_part(st, "Head", Vector3(0, -0.06, 0), Vector3(0, 0.05, 0), 0.06, 0.06, skin)
	_part(st, "Head", Vector3(0, 0.02, 0), Vector3(0, 0.14, 0), 0.09, 0.135, skin)
	_part(st, "Head", Vector3(0, 0.14, 0), Vector3(0, 0.23, 0), 0.135, 0.10, skin)
	_part(st, "Head", Vector3(0, 0.19, 0.02), Vector3(0, 0.27, 0.02), 0.14, 0.08, dark)
	for side in ["L", "R"]:
		_part(st, "Arm" + side, Vector3(0, 0.03, 0), Vector3(0, -0.14, 0), 0.085, 0.07, shirt)
		_part(st, "Arm" + side, Vector3(0, -0.14, 0), Vector3(0, -0.30, 0), 0.058, 0.05, skin)
		_part(st, "Fore" + side, Vector3(0, 0, 0), Vector3(0, -0.25, 0), 0.052, 0.038, skin)
		_part(st, "Fore" + side, Vector3(0, -0.25, 0), Vector3(0, -0.33, 0), 0.05, 0.035, skin)
		_part(st, "Thigh" + side, Vector3(0, 0.02, 0), Vector3(0, -0.23, 0), 0.105, 0.09, shorts)
		_part(st, "Thigh" + side, Vector3(0, -0.23, 0), Vector3(0, -0.42, 0), 0.078, 0.062, skin)
		_part(st, "Shin" + side, Vector3(0, 0.01, 0), Vector3(0, -0.39, 0), 0.072, 0.05, shirt)
		_part(st, "Foot" + side, Vector3(0, -0.02, 0.07), Vector3(0, -0.04, -0.18), 0.075, 0.055, dark)
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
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
	is_ragdolled = true
	sprinting = false


func reset_state() -> void:
	is_ragdolled = false
	stamina = 100.0
	action_time = 0.0
	animation_action = "idle"
	if model:
		model.basis = Basis.from_scale(Vector3.ONE * MODEL_SCALE)
		model.position = Vector3.ZERO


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
	if model == null:
		return
	body_skeleton.reset_bone_poses()
	_tilt(Vector3.RIGHT, 0.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	var run := clampf(speed / 6.2, 0.0, 1.0)
	gait_phase = fmod(gait_phase + delta * (2.0 + speed * 1.5), TAU * 4.0)
	var swing := sin(gait_phase)
	var stride := run * (1.0 if can_sprint else 0.7)
	# Base layer: idle, jog or sprint, so kicks blend on top of the run.
	_pose("ThighL", swing * stride)
	_pose("ThighR", -swing * stride)
	_pose("ShinL", -(0.15 + maxf(0.0, cos(gait_phase)) * 1.5) * run)
	_pose("ShinR", -(0.15 + maxf(0.0, -cos(gait_phase)) * 1.5) * run)
	_pose("ArmL", -swing * stride, -0.12)
	_pose("ArmR", swing * stride, 0.12)
	_pose("ForeL", 0.25 + run * 1.0)
	_pose("ForeR", 0.25 + run * 1.0)
	_pose("Spine", -run * (0.30 if can_sprint else 0.12))
	var bob := absf(cos(gait_phase)) * 0.06 * run + sin(gait_phase) * 0.008 * (1.0 - run)
	body_skeleton.set_bone_pose_position(0, Vector3(0, 0.93 + bob, 0))
	if is_goalkeeper and run < 0.2:
		_pose("ArmL", 0.5, -0.7)
		_pose("ArmR", 0.5, 0.7)
		_pose("ThighL", 0.35, -0.12)
		_pose("ThighR", 0.35, 0.12)
		_pose("ShinL", -0.6)
		_pose("ShinR", -0.6)
		body_skeleton.set_bone_pose_position(0, Vector3(0, 0.85, 0))
	if action_time <= 0.0:
		animation_action = "sprint" if can_sprint and run > 0.1 else ("jog" if run > 0.1 else "idle")
		return
	action_time = maxf(0.0, action_time - delta)
	_animate_action(1.0 - action_time / action_duration)


func _animate_action(t: float) -> void:
	var arc := sin(t * PI)
	match animation_action:
		"pass", "shoot":
			var force := 1.0 if animation_action == "shoot" else 0.6
			var hip := lerpf(0.0, -0.9, t / 0.15) if t < 0.15 else (lerpf(-0.9, 1.6, (t - 0.15) / 0.35) if t < 0.5 else lerpf(1.6, 0.0, (t - 0.5) / 0.5))
			_pose("ThighR", hip * force)
			_pose("ShinR", -1.4 * force * clampf(1.0 - t / 0.45, 0.0, 1.0))
			_pose("ThighL", 0.0)
			_pose("ShinL", -0.2 * arc)
			_pose("Spine", 0.2 * arc * force - 0.1)
			_pose("ArmL", 0.9 * arc, -0.9 * arc)
			_pose("ArmR", -0.8 * arc, 0.5 * arc)
		"trap":
			_pose("ThighR", 0.7 * arc, 0.2 * arc)
			_pose("ShinR", -0.8 * arc)
		"tackle":
			_pose("ThighR", 1.1 * arc)
			_pose("ShinR", -0.2)
			_pose("Spine", -0.4 * arc)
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
