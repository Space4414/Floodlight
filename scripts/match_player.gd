extends CharacterBody3D
class_name MatchPlayer
## Lightweight footballer body used by the prototype match.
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


func _physics_process(delta: float) -> void:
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
