class_name PathCommit
extends RefCounted
## Says how long a walker keeps the path it has before it asks for a fresh one.
## Usually that is a short wait, so a body pushed off its path soon finds its way again.
## But where two ways round are about the same length, a fresh path can point back the
## way the body just came, and the next one back again: it walks to and fro between two
## corners and gets nowhere. So each time a fresh path turns the body right round, the
## wait doubles. The body then stays on one of the two ways long enough to leave the
## spot where they tie.

const BASE_SECONDS := 0.4
const MAX_SECONDS := 3.2
## A fresh path whose first step points this far round from the old one is an about-face.
## This is the dot product of the two headings: -0.2 is a turn of a bit over 100 degrees.
const ABOUT_FACE_DOT := -0.2
## A goal that has moved this far is a new trip, and the wait starts short again.
const NEW_TRIP_DISTANCE := 3.0

## How many times a fresh path turned the body right round. For tests and tuning.
var about_faces: int = 0

var _seconds: float = BASE_SECONDS
var _trip_goal: Vector3 = Vector3.INF


## Seconds to keep the path the walker has now.
func seconds() -> float:
	return _seconds


## The walker stopped: the next trip starts with the short wait.
func reset() -> void:
	_seconds = BASE_SECONDS
	_trip_goal = Vector3.INF


## Call when the walker is given somewhere to go. A goal that only creeps (somebody
## being followed) is the same trip.
func note_goal(goal: Vector3) -> void:
	if _trip_goal == Vector3.INF or goal.distance_to(_trip_goal) > NEW_TRIP_DISTANCE:
		_trip_goal = goal
		_seconds = BASE_SECONDS


## Call each time a fresh path was asked for, with the flat heading the old path gave
## and the one the new path gives. Returns the seconds to keep the new one.
func note_fresh_path(before: Vector3, after: Vector3) -> float:
	if before != Vector3.ZERO and after != Vector3.ZERO and before.dot(after) < ABOUT_FACE_DOT:
		about_faces += 1
		_seconds = minf(_seconds * 2.0, MAX_SECONDS)
	return _seconds
