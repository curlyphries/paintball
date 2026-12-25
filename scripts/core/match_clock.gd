class_name MatchClock
extends RefCounted
## Counts a match down. Something else calls advance() each frame while play is live.

signal second_ticked(seconds_left: int)
signal expired

var seconds_left: float = 0.0
var limited: bool = false
var _last_whole: int = -1
var _expired: bool = false


## limit_seconds of 0 means the match has no clock.
func start(limit_seconds: int) -> void:
	limited = limit_seconds > 0
	seconds_left = float(limit_seconds)
	_last_whole = -1
	_expired = false


func advance(delta: float) -> void:
	if not limited or _expired:
		return
	seconds_left = maxf(seconds_left - delta, 0.0)
	var whole: int = ceili(seconds_left)
	if whole != _last_whole:
		_last_whole = whole
		second_ticked.emit(whole)
	if seconds_left <= 0.0:
		_expired = true
		expired.emit()


func has_expired() -> bool:
	return _expired


static func format(seconds: int) -> String:
	var clamped: int = maxi(seconds, 0)
	@warning_ignore("integer_division")
	return "%02d:%02d" % [clamped / 60, clamped % 60]
