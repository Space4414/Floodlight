extends CharacterBody3D
class_name MatchPlayer
## Low-poly humanoid footballer with a procedural Skeleton3D rig and physics-led movement.

@export var move_speed: float = 6.2
@export var acceleration: float = 18.0
@export var turn_speed: float = 10.0
@export var sprint_multiplier: float = 1.55
@export var sprint_drain_per_second: float = 24.0
@export var stamina_recovery_per_second: float = 17.0

var stamina: float = 100.0
var sprinting: bool = false
var is_home_team: bool = true
var is_goalkeeper: bool = false
var is_user_controlled: bool = false
var formation_position: Vector3 = Vector3.ZERO
var move_direction: Vector3 = Vector3.ZERO
var ball: RigidBody3D

var animation_action: String = ""
var action_time: float = 0.0
var action_duration: float = 0.42
var gait_phase: float = 0.0
var impact_cooldown: float = 0.0
var body_skeleton: Skeleton3D
var bone_ids: Dictionary = {}
var shirt_material: Material
var shorts_material: Material
var skin_material: Material
var boot_material: Material
var root_collision_shape: CollisionShape3D
var ragdoll_simulator: PhysicalBoneSimulator3D
var ragdoll_bodies: Dictionary = {}
var is_ragdolled: bool = false
var ragdoll_time_remaining: float = 0.0
var ragdoll_recovery_velocity: Vector3 = Vector3.ZERO
var previous_horizontal_velocity: Vector3 = Vector3.ZERO
var dive_side: float = 1.0


func _ready() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			root_collision_shape = child as CollisionShape3D
			break


func build_humanoid(team_material: Material) -> void:
	shirt_material = team_material
	shorts_material = _make_material(Color(0.075, 0.09, 0.13))
	skin_material = _make_material(Color(0.72, 0.49, 0.34))
	boot_material = _make_material(Color(0.035, 0.04, 0.05))
	body_skeleton = Skeleton3D.new()
	body_skeleton.name = "HumanoidSkeleton"
	add_child(body_skeleton)
	_build_bones()
	_build_body_meshes()


func _build_bones() -> void:
	_add_bone("Root", "", Vector3.ZERO)
	_add_bone("Pelvis", "Root", Vector3(0, 0.91, 0))
	_add_bone("Spine", "Pelvis", Vector3(0, 0.24, 0))
	_add_bone("Head", "Spine", Vector3(0, 0.53, 0))
	_add_bone("ShoulderL", "Spine", Vector3(-0.22, 0.20, 0))
	_add_bone("ElbowL", "ShoulderL", Vector3(-0.29, -0.06, 0))
	_add_bone("HandL", "ElbowL", Vector3(-0.25, -0.03, 0))
	_add_bone("ShoulderR", "Spine", Vector3(0.22, 0.20, 0))
	_add_bone("ElbowR", "ShoulderR", Vector3(0.29, -0.06, 0))
	_add_bone("HandR", "ElbowR", Vector3(0.25, -0.03, 0))
	_add_bone("HipL", "Pelvis", Vector3(-0.12, -0.08, 0))
	_add_bone("KneeL", "HipL", Vector3(0, -0.42, 0))
	_add_bone("AnkleL", "KneeL", Vector3(0, -0.39, 0))
	_add_bone("FootL", "AnkleL", Vector3(0, -0.025, -0.11))
	_add_bone("HipR", "Pelvis", Vector3(0.12, -0.08, 0))
	_add_bone("KneeR", "HipR", Vector3(0, -0.42, 0))
	_add_bone("AnkleR", "KneeR", Vector3(0, -0.39, 0))
	_add_bone("FootR", "AnkleR", Vector3(0, -0.025, -0.11))


func _add_bone(bone_name: String, parent_name: String, rest_position: Vector3) -> void:
	var index := body_skeleton.add_bone(bone_name)
	if not parent_name.is_empty():
		body_skeleton.set_bone_parent(index, int(bone_ids[parent_name]))
	body_skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, rest_position))
	bone_ids[bone_name] = index


func _build_body_meshes() -> void:
	_add_capsule("Spine", "Torso", 0.72, 0.235, shirt_material, Vector3(0, 0.10, 0))
	_add_capsule("Pelvis", "Shorts", 0.34, 0.19, shorts_material, Vector3(0, -0.015, 0))
	_add_sphere("Head", "HeadMesh", 0.17, skin_material, Vector3(0, 0.035, 0))
	_add_capsule("Head", "Neck", 0.19, 0.075, skin_material, Vector3(0, -0.14, 0))
	_add_capsule("ShoulderL", "UpperArmL", 0.40, 0.085, shirt_material, Vector3(-0.14, -0.025, 0), Vector3(-1, -0.18, 0))
	_add_capsule("ElbowL", "ForearmL", 0.34, 0.068, skin_material, Vector3(-0.12, -0.015, 0), Vector3(-1, -0.12, 0))
	_add_sphere("HandL", "HandMeshL", 0.075, skin_material, Vector3.ZERO)
	_add_capsule("ShoulderR", "UpperArmR", 0.40, 0.085, shirt_material, Vector3(0.14, -0.025, 0), Vector3(1, -0.18, 0))
	_add_capsule("ElbowR", "ForearmR", 0.34, 0.068, skin_material, Vector3(0.12, -0.015, 0), Vector3(1, -0.12, 0))
	_add_sphere("HandR", "HandMeshR", 0.075, skin_material, Vector3.ZERO)
	_add_capsule("HipL", "ThighL", 0.48, 0.115, shorts_material, Vector3(0, -0.21, 0))
	_add_capsule("KneeL", "ShinL", 0.45, 0.083, skin_material, Vector3(0, -0.195, 0))
	_add_sphere("KneeL", "KneeJointL", 0.09, shorts_material, Vector3.ZERO)
	_add_boot("FootL")
	_add_capsule("HipR", "ThighR", 0.48, 0.115, shorts_material, Vector3(0, -0.21, 0))
	_add_capsule("KneeR", "ShinR", 0.45, 0.083, skin_material, Vector3(0, -0.195, 0))
	_add_sphere("KneeR", "KneeJointR", 0.09, shorts_material, Vector3.ZERO)
	_add_boot("FootR")


func _attach_to_bone(bone_name: String, node_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name + "Attachment"
	attachment.bone_name = bone_name
	body_skeleton.add_child(attachment)
	return attachment


func _add_capsule(bone_name: String, node_name: String, height: float, radius: float, material: Material, offset: Vector3, axis: Vector3 = Vector3.DOWN) -> void:
	var attachment := _attach_to_bone(bone_name, node_name)
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.1)
	var visual := MeshInstance3D.new()
	visual.name = node_name
	visual.mesh = mesh
	visual.material_override = material
	visual.position = offset
	if axis.length_squared() > 0.01:
		visual.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))
	attachment.add_child(visual)


func _add_sphere(bone_name: String, node_name: String, radius: float, material: Material, offset: Vector3) -> void:
	var attachment := _attach_to_bone(bone_name, node_name)
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var visual := MeshInstance3D.new()
	visual.name = node_name
	visual.mesh = mesh
	visual.material_override = material
	visual.position = offset
	attachment.add_child(visual)


func _add_boot(bone_name: String) -> void:
	var attachment := _attach_to_bone(bone_name, bone_name + "Boot")
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.17, 0.105, 0.29)
	var visual := MeshInstance3D.new()
	visual.name = "Boot"
	visual.mesh = mesh
	visual.material_override = boot_material
	visual.position = Vector3(0, -0.025, -0.055)
	attachment.add_child(visual)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material


func play_action(action: String, duration: float = 0.42) -> void:
	animation_action = action
	action_duration = maxf(0.12, duration)
	action_time = action_duration


func play_dive(direction: Vector3) -> void:
	dive_side = signf(direction.x) if absf(direction.x) > 0.08 else 1.0
	velocity.x += dive_side * 2.2
	play_action("dive", 0.64)


func start_ragdoll(impulse: Vector3, duration: float = 0.95) -> void:
	if is_ragdolled or body_skeleton == null:
		return
	is_ragdolled = true
	ragdoll_time_remaining = maxf(0.55, duration)
	ragdoll_recovery_velocity = Vector3(impulse.x, 0.0, impulse.z) * 0.12
	move_direction = Vector3.ZERO
	sprinting = false
	velocity = Vector3.ZERO
	if root_collision_shape != null:
		root_collision_shape.set_deferred("disabled", true)
	_create_ragdoll_simulator()
	call_deferred("_begin_ragdoll_simulation", impulse)


func _create_ragdoll_simulator() -> void:
	ragdoll_bodies.clear()
	ragdoll_simulator = PhysicalBoneSimulator3D.new()
	ragdoll_simulator.name = "RagdollSimulator"
	ragdoll_simulator.active = true
	body_skeleton.add_child(ragdoll_simulator)
	_add_ragdoll_capsule("Pelvis", 2, 3.8, 0.34, 0.17, Vector3.ZERO)
	_add_ragdoll_capsule("Spine", 2, 2.6, 0.58, 0.19, Vector3(0, 0.12, 0))
	_add_ragdoll_sphere("Head", 2, 0.8, 0.16, Vector3(0, 0.03, 0))
	_add_ragdoll_capsule("ShoulderL", 2, 0.75, 0.34, 0.075, Vector3(-0.14, -0.02, 0), Vector3(0, 0, PI * 0.5))
	_add_ragdoll_capsule("ElbowL", 3, 0.48, 0.29, 0.06, Vector3(-0.12, -0.01, 0), Vector3(0, 0, PI * 0.5))
	_add_ragdoll_sphere("HandL", 2, 0.18, 0.07, Vector3.ZERO)
	_add_ragdoll_capsule("ShoulderR", 2, 0.75, 0.34, 0.075, Vector3(0.14, -0.02, 0), Vector3(0, 0, -PI * 0.5))
	_add_ragdoll_capsule("ElbowR", 3, 0.48, 0.29, 0.06, Vector3(0.12, -0.01, 0), Vector3(0, 0, -PI * 0.5))
	_add_ragdoll_sphere("HandR", 2, 0.18, 0.07, Vector3.ZERO)
	_add_ragdoll_capsule("HipL", 2, 1.35, 0.42, 0.105, Vector3(0, -0.20, 0))
	_add_ragdoll_capsule("KneeL", 3, 0.82, 0.39, 0.078, Vector3(0, -0.19, 0))
	_add_ragdoll_sphere("AnkleL", 3, 0.20, 0.07, Vector3.ZERO)
	_add_ragdoll_box("FootL", 2, 0.22, Vector3(0.17, 0.10, 0.28), Vector3(0, -0.025, -0.08))
	_add_ragdoll_capsule("HipR", 2, 1.35, 0.42, 0.105, Vector3(0, -0.20, 0))
	_add_ragdoll_capsule("KneeR", 3, 0.82, 0.39, 0.078, Vector3(0, -0.19, 0))
	_add_ragdoll_sphere("AnkleR", 3, 0.20, 0.07, Vector3.ZERO)
	_add_ragdoll_box("FootR", 2, 0.22, Vector3(0.17, 0.10, 0.28), Vector3(0, -0.025, -0.08))


func _add_ragdoll_body(bone_name: String, joint_type: int, body_mass: float, shape: Shape3D, offset: Vector3, shape_rotation: Vector3 = Vector3.ZERO) -> void:
	var physical_bone := PhysicalBone3D.new()
	physical_bone.name = "Physical Bone " + bone_name
	physical_bone.set("bone_name", bone_name)
	physical_bone.joint_type = joint_type
	physical_bone.mass = body_mass
	physical_bone.friction = 0.82
	physical_bone.bounce = 0.0
	physical_bone.linear_damp = 1.8
	physical_bone.angular_damp = 3.0
	physical_bone.can_sleep = false
	physical_bone.collision_layer = 4
	physical_bone.collision_mask = 1
	ragdoll_simulator.add_child(physical_bone)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	collision.rotation = shape_rotation
	physical_bone.add_child(collision)
	ragdoll_bodies[bone_name] = physical_bone


func _add_ragdoll_capsule(bone_name: String, joint_type: int, body_mass: float, height: float, radius: float, offset: Vector3, shape_rotation: Vector3 = Vector3.ZERO) -> void:
	var shape := CapsuleShape3D.new()
	shape.height = height
	shape.radius = radius
	_add_ragdoll_body(bone_name, joint_type, body_mass, shape, offset, shape_rotation)


func _add_ragdoll_sphere(bone_name: String, joint_type: int, body_mass: float, radius: float, offset: Vector3) -> void:
	var shape := SphereShape3D.new()
	shape.radius = radius
	_add_ragdoll_body(bone_name, joint_type, body_mass, shape, offset)


func _add_ragdoll_box(bone_name: String, joint_type: int, body_mass: float, size: Vector3, offset: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_ragdoll_body(bone_name, joint_type, body_mass, shape, offset)


func _begin_ragdoll_simulation(impulse: Vector3) -> void:
	if not is_instance_valid(ragdoll_simulator):
		return
	ragdoll_simulator.physical_bones_start_simulation()
	await get_tree().physics_frame
	var torso := ragdoll_bodies.get("Spine") as PhysicalBone3D
	if torso != null and torso.get_bone_id() >= 0:
		torso.apply_central_impulse(impulse)


func _finish_ragdoll() -> void:
	if ragdoll_simulator != null and is_instance_valid(ragdoll_simulator):
		ragdoll_simulator.physical_bones_stop_simulation()
		ragdoll_simulator.queue_free()
	ragdoll_simulator = null
	ragdoll_bodies.clear()
	is_ragdolled = false
	if root_collision_shape != null:
		root_collision_shape.set_deferred("disabled", false)
	body_skeleton.reset_bone_poses()
	velocity = ragdoll_recovery_velocity
	play_action("get_up", 0.58)


func _physics_process(delta: float) -> void:
	if is_ragdolled:
		ragdoll_time_remaining -= delta
		if ragdoll_time_remaining <= 0.0:
			_finish_ragdoll()
		return
	var desired := move_direction
	desired.y = 0.0
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	var can_sprint := sprinting and desired.length_squared() > 0.01 and stamina > 0.0
	var effective_speed := move_speed * (sprint_multiplier if can_sprint else 1.0)
	if can_sprint:
		stamina = maxf(0.0, stamina - sprint_drain_per_second * delta)
	else:
		stamina = minf(100.0, stamina + stamina_recovery_per_second * delta)
	var target_velocity := desired * effective_speed
	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * (1.25 if can_sprint else 1.0) * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	if desired.length_squared() > 0.01:
		var target_angle := atan2(-desired.x, -desired.z)
		rotation.y = rotate_toward(rotation.y, target_angle, turn_speed * delta)
	move_and_slide()
	_update_collision_reactions(delta)
	_update_humanoid_animation(delta, can_sprint)


func _update_collision_reactions(delta: float) -> void:
	impact_cooldown = maxf(0.0, impact_cooldown - delta)
	if impact_cooldown > 0.0:
		return
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var other := collision.get_collider() as MatchPlayer
		if other == null or other.is_ragdolled:
			continue
		var impact_speed := (velocity - other.velocity).length()
		if impact_speed > 4.0:
			var away_from_attacker := -collision.get_normal()
			var impulse := away_from_attacker * clampf(impact_speed * 0.52, 1.8, 4.2) + Vector3.UP * 1.0
			other.start_ragdoll(impulse, 0.92)
			impact_cooldown = 0.68
			return


func _update_humanoid_animation(delta: float, can_sprint: bool) -> void:
	if body_skeleton == null or is_ragdolled:
		return
	for bone_index in body_skeleton.get_bone_count():
		body_skeleton.set_bone_pose_rotation(bone_index, Quaternion())
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := horizontal_speed > 0.28
	var has_ball := ball != null and global_position.distance_to(ball.global_position) < 1.35
	if action_time > 0.0:
		action_time = maxf(0.0, action_time - delta)
		_animate_action()
		return
	animation_action = "sprint" if can_sprint and moving else ("dribble" if has_ball and moving else ("jog" if moving else "idle"))
	gait_phase += delta * (10.5 if can_sprint else (7.6 if moving else 2.0))
	var stride := 0.0
	var knee_bend := 0.0
	var arm_swing := 0.0
	if animation_action == "sprint":
		stride = 0.78
		knee_bend = 0.82
		arm_swing = 0.66
	elif animation_action == "dribble":
		stride = 0.42
		knee_bend = 0.58
		arm_swing = 0.34
	elif animation_action == "jog":
		stride = 0.52
		knee_bend = 0.52
		arm_swing = 0.42
	var left_cycle := sin(gait_phase)
	var right_cycle := sin(gait_phase + PI)
	_pose("HipL", Vector3.RIGHT, left_cycle * stride)
	_pose("HipR", Vector3.RIGHT, right_cycle * stride)
	_pose("KneeL", Vector3.RIGHT, maxf(0.0, cos(gait_phase)) * knee_bend)
	_pose("KneeR", Vector3.RIGHT, maxf(0.0, cos(gait_phase + PI)) * knee_bend)
	_pose("ShoulderL", Vector3.RIGHT, -left_cycle * arm_swing)
	_pose("ShoulderR", Vector3.RIGHT, -right_cycle * arm_swing)
	_pose("ElbowL", Vector3.RIGHT, -0.12 - maxf(0.0, -left_cycle) * 0.22)
	_pose("ElbowR", Vector3.RIGHT, -0.12 - maxf(0.0, -right_cycle) * 0.22)
	var local_velocity := global_transform.basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	var forward_lean := clampf(local_velocity.z * 0.026, -0.20, 0.16)
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var lateral_acceleration := (horizontal_velocity - previous_horizontal_velocity) / maxf(delta, 0.001)
	previous_horizontal_velocity = horizontal_velocity
	var balance_lean := clampf(-lateral_acceleration.x * 0.018, -0.18, 0.18)
	var side_lean := clampf(-local_velocity.x * 0.025 + balance_lean, -0.22, 0.22)
	_pose("Spine", Vector3.RIGHT, forward_lean + (0.025 * sin(gait_phase * 2.0) if not moving else 0.0))
	_pose("Spine", Vector3.FORWARD, side_lean)
	_pose("Head", Vector3.FORWARD, -side_lean * 0.35)
	if animation_action == "dribble":
		_pose("AnkleL", Vector3.RIGHT, maxf(0.0, sin(gait_phase * 2.0)) * 0.18)
		_pose("AnkleR", Vector3.RIGHT, maxf(0.0, sin(gait_phase * 2.0 + PI)) * 0.18)


func _animate_action() -> void:
	var progress := 1.0 - action_time / action_duration
	var swing := sin(clampf(progress, 0.0, 1.0) * PI)
	_pose("ShoulderL", Vector3.RIGHT, -0.12)
	_pose("ShoulderR", Vector3.RIGHT, -0.12)
	if animation_action == "pass" or animation_action == "shoot":
		var power := 1.0 if animation_action == "shoot" else 0.72
		_pose("HipR", Vector3.RIGHT, -swing * 1.65 * power)
		_pose("KneeR", Vector3.RIGHT, swing * 0.82)
		_pose("HipL", Vector3.RIGHT, 0.22 * swing)
		_pose("Spine", Vector3.RIGHT, -0.18 - swing * 0.16)
		_pose("ShoulderL", Vector3.RIGHT, 0.62)
		_pose("ShoulderR", Vector3.RIGHT, -0.78)
	elif animation_action == "tackle":
		_pose("Spine", Vector3.RIGHT, -0.48 * swing)
		_pose("Spine", Vector3.FORWARD, 0.18)
		_pose("HipR", Vector3.RIGHT, -0.75 * swing)
		_pose("HipL", Vector3.RIGHT, 0.30 * swing)
		_pose("ShoulderL", Vector3.RIGHT, -0.65)
		_pose("ShoulderR", Vector3.RIGHT, -0.65)
	elif animation_action == "impact":
		_pose("Spine", Vector3.FORWARD, sin(progress * PI * 2.0) * 0.28)
		_pose("Spine", Vector3.RIGHT, -0.24 * swing)
		_pose("ShoulderL", Vector3.RIGHT, 0.52 * swing)
		_pose("ShoulderR", Vector3.RIGHT, 0.52 * swing)
	elif animation_action == "dive":
		_pose("Spine", Vector3.FORWARD, dive_side * 0.72 * swing)
		_pose("Spine", Vector3.RIGHT, -0.16 * swing)
		_pose("ShoulderL", Vector3.RIGHT, -0.48 * swing)
		_pose("ShoulderR", Vector3.RIGHT, -0.48 * swing)
		_pose("ShoulderL", Vector3.FORWARD, dive_side * 0.65 * swing)
		_pose("ShoulderR", Vector3.FORWARD, dive_side * 0.65 * swing)
		_pose("HipL", Vector3.FORWARD, -dive_side * 0.22 * swing)
		_pose("HipR", Vector3.FORWARD, -dive_side * 0.22 * swing)
	elif animation_action == "get_up":
		_pose("Spine", Vector3.RIGHT, -0.38 * swing)
		_pose("ShoulderL", Vector3.RIGHT, 0.48 * swing)
		_pose("ShoulderR", Vector3.RIGHT, 0.48 * swing)
		_pose("HipL", Vector3.RIGHT, 0.28 * swing)
		_pose("HipR", Vector3.RIGHT, 0.28 * swing)


func _pose(bone_name: String, axis: Vector3, angle: float) -> void:
	if bone_ids.has(bone_name):
		body_skeleton.set_bone_pose_rotation(int(bone_ids[bone_name]), Quaternion(axis, angle))
