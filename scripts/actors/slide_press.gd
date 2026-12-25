class_name SlidePress
extends RefCounted
## Remembers when sprint and crouch last went down, so two presses that land a moment apart
## count as one "sprint + crouch", whichever of the two got there first.

## Seconds since each went down. Endless while it is up.
var _crouch_age: float = INF
var _sprint_age: float = INF
## How fast the body was going when crouch went down. Crouching slows it straight away, so
## by the time a sprint key that is a moment late arrives, the speed that mattered is gone.
var _speed_at_crouch: float = 0.0


## Feed it every step: what is held now, and how fast the body is moving along the ground.
func note(crouch: bool, sprint: bool, speed: float, delta: float) -> void:
	if crouch and _crouch_age == INF:
		_speed_at_crouch = speed
	_crouch_age = _aged(_crouch_age, crouch, delta)
	_sprint_age = _aged(_sprint_age, sprint, delta)


## True on the step crouch went down.
func crouch_just_pressed() -> bool:
	return is_zero_approx(_crouch_age)


## True while both are held and went down within `window` seconds of each other, for
## `window` seconds after the second one landed.
func together(window: float) -> bool:
	if _crouch_age == INF or _sprint_age == INF:
		return false
	return absf(_crouch_age - _sprint_age) <= window and minf(_crouch_age, _sprint_age) <= window


## The speed a slide may be judged on: the speed now, or the speed crouch was pressed at.
func entry_speed(speed_now: float) -> float:
	return maxf(speed_now, _speed_at_crouch) if _crouch_age != INF else speed_now


func clear() -> void:
	_crouch_age = INF
	_sprint_age = INF
	_speed_at_crouch = 0.0


static func _aged(age: float, down: bool, delta: float) -> float:
	if not down:
		return INF
	return 0.0 if age == INF else age + delta
