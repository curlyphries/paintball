class_name Ballistics
extends RefCounted
## How a paintball flies: it falls by its marker's drop and loses speed to its marker's
## drag. The thing that moves the paintballs, the bots that aim them and the hold-over
## marks on the HUD all ask here, so they always agree.

## Below this much drag the ball is treated as never slowing down.
const NO_DRAG := 0.0001
## Tries at the launch angle. Each one aims above the target by what the last one fell short.
const SOLVE_PASSES := 14
## The steepest launch the solver will hand back, in radians. Past it a ball only comes
## down shorter.
const MAX_LAUNCH := 0.78
## Flight time handed back for somewhere the ball can never get to.
const NEVER := 99.0


## The ball's velocity after delta seconds of falling and slowing. Exact for any delta.
static func velocity_after(velocity: Vector3, def: WeaponDef, delta: float) -> Vector3:
	if def.drag < NO_DRAG:
		return velocity + Vector3.DOWN * def.drop * delta
	var keep: float = exp(-def.drag * delta)
	var sink: float = def.drop / def.drag
	return Vector3(velocity.x * keep, (velocity.y + sink) * keep - sink, velocity.z * keep)


## How far the ball moves in delta seconds, starting at this velocity. Exact for any delta.
static func travel(velocity: Vector3, def: WeaponDef, delta: float) -> Vector3:
	if def.drag < NO_DRAG:
		return velocity * delta + Vector3.DOWN * 0.5 * def.drop * delta * delta
	var sink: float = def.drop / def.drag
	var glide: float = (1.0 - exp(-def.drag * delta)) / def.drag
	return Vector3(
		velocity.x * glide, (velocity.y + sink) * glide - sink * delta, velocity.z * glide
	)


## Seconds to cover metres of level ground when the ball leaves at speed along the ground.
## NEVER if the air stops it first.
static func seconds_to(def: WeaponDef, metres: float, speed: float) -> float:
	if speed <= 0.0:
		return NEVER
	if def.drag < NO_DRAG:
		return metres / speed
	var left: float = 1.0 - def.drag * metres / speed
	return NEVER if left <= 0.0 else -log(left) / def.drag


## Seconds a ball fired level takes to get metres away. What a bot leads a runner by.
static func flight_time(def: WeaponDef, metres: float) -> float:
	return seconds_to(def, metres, def.muzzle_speed)


## Metres the ball has fallen below the line it left on, after this many seconds.
static func fall_after(def: WeaponDef, seconds: float) -> float:
	if def.drag < NO_DRAG:
		return 0.5 * def.drop * seconds * seconds
	var sink: float = def.drop / def.drag
	return sink * seconds - sink * (1.0 - exp(-def.drag * seconds)) / def.drag


## Metres a ball fired level has fallen by the time it is metres away. The number the
## nerd stats show: 0.1 is flat, 3 is a lob.
static func drop_at(def: WeaponDef, metres: float) -> float:
	return fall_after(def, flight_time(def, metres))


## The angle to tip the marker up by, in radians, so the ball comes down on a spot metres
## away over level ground and height metres above the muzzle. The low arc, never the high one.
static func launch_pitch(def: WeaponDef, metres: float, height: float) -> float:
	if metres <= 0.01 or def.muzzle_speed <= 0.0:
		return atan2(height, maxf(metres, 0.01))
	var pitch: float = atan2(height, metres)
	for _pass: int in SOLVE_PASSES:
		var seconds: float = seconds_to(def, metres, def.muzzle_speed * cos(pitch))
		var wanted: float = atan2(height + fall_after(def, minf(seconds, NEVER)), metres)
		pitch = minf(wanted, MAX_LAUNCH)
	return pitch


## Where to point from eye so the ball lands on target: straight above it, by the hold-over.
static func aim_point(def: WeaponDef, eye: Vector3, target: Vector3) -> Vector3:
	var metres: float = Vector2(target.x - eye.x, target.z - eye.z).length()
	if metres <= 0.01:
		return target
	var pitch: float = launch_pitch(def, metres, target.y - eye.y)
	return Vector3(target.x, eye.y + metres * tan(pitch), target.z)
