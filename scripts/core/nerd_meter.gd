class_name NerdMeter
extends RefCounted
## Works out the live numbers on the nerd stats panel from samples taken a few times a
## second: shots a second and hits as a share of shots, both over the last few seconds.

## How far back the two rates look.
const WINDOW_SECONDS := 5.0

## One entry per sample: x the time in seconds, y shots fired so far, z shots hit so far.
var _samples: Array[Vector3] = []


## Takes the player's running totals at a moment in time.
func sample(now_seconds: float, shots_fired: int, shots_hit: int) -> void:
	_samples.append(Vector3(now_seconds, float(shots_fired), float(shots_hit)))
	while _samples.size() > 2 and now_seconds - _samples[1].x >= WINDOW_SECONDS:
		_samples.pop_front()


func reset() -> void:
	_samples.clear()


## Shots a second over the window. 0 until there are two samples.
func shots_per_second() -> float:
	if _samples.size() < 2:
		return 0.0
	var first: Vector3 = _samples[0]
	var last: Vector3 = _samples[_samples.size() - 1]
	var seconds: float = last.x - first.x
	return 0.0 if seconds <= 0.0 else maxf(last.y - first.y, 0.0) / seconds


## Hits as a share of the shots fired in the window, 0 to 100. -1 if none were fired.
func accuracy_percent() -> float:
	if _samples.size() < 2:
		return -1.0
	var first: Vector3 = _samples[0]
	var last: Vector3 = _samples[_samples.size() - 1]
	var fired: float = last.y - first.y
	if fired <= 0.0:
		return -1.0
	return clampf((last.z - first.z) / fired * 100.0, 0.0, 100.0)


## Milliseconds one frame takes at a frame rate.
static func frame_ms(frames_per_second: float) -> float:
	return 0.0 if frames_per_second <= 0.0 else 1000.0 / frames_per_second


## Speed over the ground in metres a second: falling and jumping are left out.
static func ground_speed(velocity: Vector3) -> float:
	return Vector2(velocity.x, velocity.z).length()
