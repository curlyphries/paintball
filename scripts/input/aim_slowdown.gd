class_name AimSlowdown
extends RefCounted
## Decides when the crosshair is near enough to a target to slow the stick down, and eases
## that slowdown in and out. It never moves the aim: no snapping, no pulling.
##
## This file is only the geometry and the easing. The caller picks who counts as a target
## and checks the line of sight, so a hidden enemy never slows the stick and gives itself away.

## How close to a body the crosshair has to be, in degrees.
const CONE_DEGREES := 2.5
## Targets further than this never slow the stick, in metres.
const MAX_RANGE := 45.0
const EASE_IN_SECONDS := 0.08
const EASE_OUT_SECONDS := 0.2
## Half the width of a body, in metres.
const BODY_RADIUS := 0.35
## The lowest part of a body that counts, in metres above its feet.
const BODY_FLOOR := 0.2

## 0 is full speed, 1 is fully slowed.
var _blend: float = 0.0


## Steps the easing and returns what to multiply stick look speed by this frame.
func advance(delta: float, on_target: bool, factor: float) -> float:
	if on_target:
		_blend = minf(_blend + delta / EASE_IN_SECONDS, 1.0)
	else:
		_blend = maxf(_blend - delta / EASE_OUT_SECONDS, 0.0)
	return multiplier(factor)


func multiplier(factor: float) -> float:
	return lerpf(1.0, factor, _blend)


func is_slowing() -> bool:
	return _blend > 0.0


func reset() -> void:
	_blend = 0.0


## The index of the body nearest the crosshair that is inside the cone and the range,
## or -1 if there is none. feet[i] is where body i stands and heights[i] is how tall it is.
static func pick(
	origin: Vector3, forward: Vector3, feet: PackedVector3Array, heights: PackedFloat32Array
) -> int:
	var best: int = -1
	var best_gap: float = deg_to_rad(CONE_DEGREES)
	for i: int in feet.size():
		var gap: float = angle_off(origin, forward, feet[i], heights[i])
		if gap <= best_gap:
			best_gap = gap
			best = i
	return best


## How far the crosshair is from touching a body, in radians. 0 means it is on the body.
## Returns a huge angle for a body that is behind the camera or out of range.
static func angle_off(origin: Vector3, forward: Vector3, feet: Vector3, height: float) -> float:
	var point: Vector3 = aim_point(origin, forward, feet, height)
	var to_point: Vector3 = point - origin
	var distance: float = to_point.length()
	if distance > MAX_RANGE or distance < 0.01 or to_point.dot(forward) <= 0.0:
		return TAU
	var angle: float = forward.normalized().angle_to(to_point)
	return maxf(angle - atan2(BODY_RADIUS, distance), 0.0)


## The spot on a body's centre line that is nearest to where the crosshair points.
static func aim_point(origin: Vector3, forward: Vector3, feet: Vector3, height: float) -> Vector3:
	var bottom: Vector3 = feet + Vector3.UP * BODY_FLOOR
	var top: Vector3 = feet + Vector3.UP * maxf(height, BODY_FLOOR)
	var far: Vector3 = origin + forward.normalized() * MAX_RANGE
	var nearest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
		bottom, top, origin, far
	)
	return nearest[0]
