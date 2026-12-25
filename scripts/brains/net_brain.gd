class_name NetBrain
extends Brain
## Drives a body from network state. It moves the body itself because the real
## position is decided on somebody else's machine.

const INTERP_SPEED := 15.0

var _target_position: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _crouch: bool = false
var _has_state: bool = false


func attach(p_body: Combatant) -> void:
	super.attach(p_body)
	_target_position = p_body.global_position
	_target_yaw = p_body.rotation.y


func drives_transform() -> bool:
	return true


## The match moved the body (a new round, a respawn). Aim for there, not last round's spot.
func on_placed(yaw: float) -> void:
	_target_position = body.global_position
	_target_yaw = yaw
	_target_pitch = 0.0


## Latest state from the owner of this body.
func apply_state(position: Vector3, yaw: float, pitch: float, crouch: bool) -> void:
	# A big jump means a respawn. Snap instead of sliding across the map.
	if not _has_state or position.distance_to(_target_position) > 6.0:
		body.global_position = position
		body.reset_physics_interpolation()
	_has_state = true
	_target_position = position
	_target_yaw = yaw
	_target_pitch = pitch
	_crouch = crouch


func think(delta: float, intent: CombatantIntent) -> void:
	var blend: float = clampf(INTERP_SPEED * delta, 0.0, 1.0)
	var before: Vector3 = body.global_position
	body.global_position = before.lerp(_target_position, blend)
	body.rotation.y = lerp_angle(body.rotation.y, _target_yaw, blend)
	# Keep the velocity honest so the animator and bot aim-leading still work.
	body.velocity = (body.global_position - before) / maxf(delta, 0.0001)
	intent.look_yaw = body.rotation.y
	intent.look_pitch = lerpf(intent.look_pitch, _target_pitch, blend)
	intent.crouch = _crouch
