class_name HudBearing
extends RefCounted
## Works out where a place lies from the way a body faces.


## The turn from straight ahead to the place: 0 is in front, positive is to the right.
static func turn_to(body: Node3D, place: Vector3) -> float:
	var toward: Vector3 = place - body.global_position
	var facing: Basis = body.global_transform.basis
	return atan2(toward.dot(facing.x), toward.dot(-facing.z))


## The way an arrow at that turn points on screen, where up the screen is straight ahead.
static func on_screen(turn: float) -> Vector2:
	return Vector2(sin(turn), -cos(turn))
