class_name MarkerMotion
extends RefCounted
## Works out how a held marker moves from one frame to the next: the kick of a shot, the
## lag behind a turn, the bob of a step, the lean of a sprint, the tuck of an aim and the
## lean of a reload. It only does the sums. MarkerModel moves the nodes.
##
## Distances are metres and angles radians. Everything is small and settles fast: the
## marker must never get in the way of the shot.

## One shot of normal strength throws the marker this far back and up, and tips the muzzle
## up by this much.
const KICK_BACK := 0.05
const KICK_UP := 0.012
const KICK_TILT := 0.1
## Shots in a row pile up to this many times one kick and no further.
const KICK_LIMIT := 1.5
## Share of the kick that is gone each second. Higher recovers faster.
const KICK_RECOVER := 15.0
## Sideways and up-down drift for each radian a second the view turns, and its limit.
const SWAY_PER_TURN := 0.012
const SWAY_LIMIT := 0.02
const SWAY_ROLL := 2.2
## How fast the drift catches up with the view.
const SWAY_SPEED := 12.0
## Height of the bob at walking pace, and how many radians of it a metre walked is.
const BOB_HEIGHT := 0.006
const BOB_PER_METRE := 2.1
const WALK_SPEED := 5.6
## Where sprinting carries the marker: down and across the body, muzzle low and turned in.
const SPRINT_SHIFT := Vector3(-0.05, -0.05, 0.03)
const SPRINT_TILT := Vector3(-0.3, 0.5, 0.12)
## Where aiming tucks it: in toward the middle, up a little and closer to the eye.
const AIM_SHIFT := Vector3(-0.07, 0.025, 0.06)
## While aiming, bob and sway are cut to this share so the sights hold still.
const AIM_STEADY := 0.3
const POSE_SPEED := 10.0
## How far the marker hangs back from a jump or a drop, for each metre a second.
const AIR_LAG := 0.004
const AIR_LIMIT := 0.03
## A reload leans the marker over and lowers it.
const RELOAD_SHIFT := Vector3(0.0, -0.07, 0.02)
const RELOAD_TILT := Vector3(0.16, 0.06, 0.3)
## The parts of a reload, as shares of its whole length.
const RELOAD_LEAN_BY := 0.14
const SLAP_AT := 0.8
const RELOAD_STRAIGHT_FROM := 0.84
## The slap that says it is loaded: a quick push down.
const SLAP_DROP := 0.022
const SLAP_RECOVER := 13.0
## Below this much of anything going on, the marker is at rest.
const STILL := 0.0005

## Where the marker is, measured from its resting place.
var shift: Vector3 = Vector3.ZERO
## How it is turned: x tips the muzzle up, y swings it to the holder's left, z rolls it.
var tilt: Vector3 = Vector3.ZERO

var _kick: float = 0.0
var _kick_roll: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _bob_angle: float = 0.0
var _bob_size: float = 0.0
var _sprint: float = 0.0
var _aim: float = 0.0
var _air: float = 0.0
var _reload_length: float = 0.0
var _reload_time: float = 0.0
var _slap: float = 0.0
var _shots: int = 0


## A shot went off. strength is 1 for a normal marker and more for one that kicks hard.
func fire(strength: float) -> void:
	_kick = minf(_kick + strength, KICK_LIMIT * maxf(strength, 1.0))
	_shots += 1
	# Every other shot rolls the other way, so a long burst shakes and does not drift.
	_kick_roll = (0.035 if _shots % 2 == 0 else -0.035) * strength


func start_reload(seconds: float) -> void:
	_reload_length = maxf(seconds, 0.05)
	_reload_time = 0.0


## The reload is over or was called off: everything goes straight back.
func end_reload() -> void:
	_reload_length = 0.0
	_reload_time = 0.0


func is_reloading() -> bool:
	return _reload_length > 0.0


## True once nothing is moving, so whoever is driving this can stop asking.
func is_still() -> bool:
	var moving: float = _kick + _slap + _sprint + _aim + _bob_size + _sway.length()
	return moving + absf(_air) < STILL and not is_reloading()


## Moves everything on by delta seconds. turn is how far the view turned this frame (right,
## up) in radians. speed is ground speed and climb is upward speed, in metres a second.
func step(
	delta: float,
	turn: Vector2,
	speed: float,
	climb: float,
	on_floor: bool,
	sprinting: bool,
	aiming: bool
) -> void:
	if delta <= 0.0:
		return
	_kick *= exp(-KICK_RECOVER * delta)
	_slap *= exp(-SLAP_RECOVER * delta)
	var blend: float = 1.0 - exp(-POSE_SPEED * delta)
	_sprint = lerpf(_sprint, 1.0 if sprinting and not aiming else 0.0, blend)
	_aim = lerpf(_aim, 1.0 if aiming else 0.0, blend)
	# The marker trails the view: turn right and it hangs left, look up and it hangs low.
	var wanted: Vector2 = -turn / delta * SWAY_PER_TURN
	_sway = _sway.lerp(wanted.limit_length(SWAY_LIMIT), 1.0 - exp(-SWAY_SPEED * delta))
	var pace: float = clampf(speed / WALK_SPEED, 0.0, 1.6) if on_floor else 0.0
	_bob_size = lerpf(_bob_size, pace, blend)
	_bob_angle = fposmod(_bob_angle + speed * BOB_PER_METRE * delta, TAU)
	var lag: float = 0.0 if on_floor else clampf(-climb * AIR_LAG, -AIR_LIMIT, AIR_LIMIT)
	_air = lerpf(_air, lag, blend)
	_compose(_step_reload(delta))


## Runs the reload on and returns how far the marker is leant over for it, 0 to 1.
func _step_reload(delta: float) -> float:
	if not is_reloading():
		return 0.0
	var before: float = _reload_time / _reload_length
	_reload_time = minf(_reload_time + delta, _reload_length)
	var done: float = _reload_time / _reload_length
	if before < SLAP_AT and done >= SLAP_AT:
		_slap = 1.0
	return (
		smoothstep(0.0, RELOAD_LEAN_BY, done) * (1.0 - smoothstep(RELOAD_STRAIGHT_FROM, 1.0, done))
	)


func _compose(reload_lean: float) -> void:
	var steady: float = lerpf(1.0, AIM_STEADY, _aim)
	var bob := Vector3(sin(_bob_angle) * BOB_HEIGHT * 0.8, -absf(cos(_bob_angle)) * BOB_HEIGHT, 0.0)
	shift = Vector3(_sway.x, _sway.y + _air, 0.0) * steady
	shift += bob * _bob_size * steady
	shift += Vector3(0.0, KICK_UP, KICK_BACK) * _kick
	shift += SPRINT_SHIFT * _sprint + AIM_SHIFT * _aim + RELOAD_SHIFT * reload_lean
	shift.y -= SLAP_DROP * _slap
	tilt = Vector3(KICK_TILT * _kick, 0.0, _kick_roll * _kick)
	tilt += Vector3(_sway.y, -_sway.x, _sway.x * SWAY_ROLL) * steady * 1.5
	tilt += SPRINT_TILT * _sprint + RELOAD_TILT * reload_lean
	tilt.x -= 0.06 * _slap
	tilt.z += sin(_bob_angle) * 0.012 * _bob_size * steady


## Where the marker should be drawn, measured from its resting place.
func pose() -> Transform3D:
	return Transform3D(Basis.from_euler(tilt), shift)
