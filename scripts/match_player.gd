extends CharacterBody3D
class_name MatchPlayer
## Lightweight footballer body used by the prototype match.
@export var move_speed: float = 6.2
@export var acceleration: float = 18.0
@export var turn_speed: float = 10.0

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

	var target_velocity := desired * move_speed
	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	if desired.length_squared() > 0.01:
		var target_angle := atan2(-desired.x, -desired.z)
		rotation.y = rotate_toward(rotation.y, target_angle, turn_speed * delta)
	move_and_slide()
