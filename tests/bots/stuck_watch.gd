class_name StuckWatch
extends RefCounted
## Counts bodies that want to move and are not getting anywhere. A body is stuck when
## it has somewhere to walk to and, five seconds on, is under a metre from where it was.
## That is ground gained, not ground covered. A body that hops and sidesteps on the spot,
## or walks to and fro between two corners of a path, covers plenty of ground and gets
## nowhere: it counts. (Counting ground covered missed a bot that did that for 30 seconds.)
## A goal that moves starts the count again, so following somebody round does not count.
## It also counts bodies that are locked solid: the brain asks to move nearly all the
## time and the body hardly shifts at all. That catches a bot wedged in a gap while it
## is shooting or sidestepping, which has no path to be stuck on.

const STUCK_SECONDS := 5.0
const STUCK_DISTANCE := 1.0
## A goal that has moved this far is a new trip, and the five seconds start again.
const GOAL_MOVED_DISTANCE := 1.0
## Locked solid: asked to move for this share of a window and covered less than this.
const LOCKED_ASKING_SHARE := 0.8
const LOCKED_DISTANCE := 0.3

## How many five-second stretches a body spent stuck. Should stay at zero.
var count: int = 0
## How many five-second stretches a body spent locked solid. Should stay at zero.
var locked_count: int = 0
## One line for each: who, where and when.
var lines: PackedStringArray = []

## Where each body was, and where it was going, when its five seconds started.
var _window_from: Dictionary[int, Vector3] = {}
var _window_goal: Dictionary[int, Vector3] = {}
var _window_time: Dictionary[int, float] = {}
## Ground covered in the window, for the note: lots covered and none gained is a to-and-fro.
var _window_covered: Dictionary[int, float] = {}
var _last_position: Dictionary[int, Vector3] = {}
var _lock_position: Dictionary[int, Vector3] = {}
var _lock_time: Dictionary[int, float] = {}
var _lock_asking: Dictionary[int, float] = {}
var _lock_distance: Dictionary[int, float] = {}


## Call every physics frame while the match is being played. elapsed is only for the notes.
func advance(ctx: MatchContext, delta: float, elapsed: float) -> void:
	for combatant: Combatant in ctx.combatants.all():
		_watch_for_lock(combatant, delta, elapsed)
		_watch_for_progress(combatant, delta, elapsed)


## Five seconds at a time on one trip: how far the body is from where it started.
func _watch_for_progress(combatant: Combatant, delta: float, elapsed: float) -> void:
	var id: int = combatant.id
	var here: Vector3 = combatant.global_position
	var goal: Vector3 = combatant.navigator.goal()
	var same_trip: bool = (
		is_travelling(combatant)
		and _window_from.has(id)
		and goal.distance_to(_window_goal[id]) <= GOAL_MOVED_DISTANCE
	)
	if not same_trip:
		_window_from[id] = here
		_window_goal[id] = goal
		_window_time[id] = 0.0
		_window_covered[id] = 0.0
		_last_position[id] = here
		return
	_window_covered[id] += here.distance_to(_last_position[id])
	_last_position[id] = here
	_window_time[id] += delta
	if _window_time[id] < STUCK_SECONDS:
		return
	var gained: float = here.distance_to(_window_from[id])
	if gained < STUCK_DISTANCE:
		_note(combatant, elapsed, gained, _window_covered[id])
	_window_from[id] = here
	_window_time[id] = 0.0
	_window_covered[id] = 0.0


## True for a body that has somewhere to walk to and is not there yet. One standing
## still on purpose (holding a post, shooting, frozen for the countdown) is not.
static func is_travelling(combatant: Combatant) -> bool:
	return (
		combatant.status == Combatant.Status.IN_PLAY
		and combatant.navigator.is_active()
		and not combatant.navigator.arrived()
	)


## Five seconds at a time: how much of it the brain asked to move, and how far it got.
func _watch_for_lock(combatant: Combatant, delta: float, elapsed: float) -> void:
	var id: int = combatant.id
	var here: Vector3 = combatant.global_position
	if combatant.status != Combatant.Status.IN_PLAY or not _lock_position.has(id):
		_lock_position[id] = here
		_lock_time[id] = 0.0
		_lock_asking[id] = 0.0
		_lock_distance[id] = 0.0
		return
	_lock_distance[id] += here.distance_to(_lock_position[id])
	_lock_position[id] = here
	_lock_time[id] += delta
	if combatant.intent.move.length_squared() > 0.01:
		_lock_asking[id] += delta
	if _lock_time[id] < STUCK_SECONDS:
		return
	var asked: float = _lock_asking[id] / _lock_time[id]
	if asked >= LOCKED_ASKING_SHARE and _lock_distance[id] < LOCKED_DISTANCE:
		locked_count += 1
		lines.append(
			(
				"%s (id %d) locked solid at %s at t=%ds: asked to move %d%% of %ds, moved %.2f m"
				% [
					combatant.display_name,
					id,
					here.snapped(Vector3.ONE * 0.01),
					int(elapsed),
					int(100.0 * asked),
					int(STUCK_SECONDS),
					_lock_distance[id]
				]
			)
		)
	_lock_time[id] = 0.0
	_lock_asking[id] = 0.0
	_lock_distance[id] = 0.0


func _note(combatant: Combatant, elapsed: float, gained: float, covered: float) -> void:
	count += 1
	lines.append(
		(
			"%s (id %d) stuck at %s for %ds at t=%ds: gained %.1f m, covered %.1f m, heading for %s"
			% [
				combatant.display_name,
				combatant.id,
				combatant.global_position.snapped(Vector3.ONE * 0.1),
				int(STUCK_SECONDS),
				int(elapsed),
				gained,
				covered,
				combatant.navigator.goal().snapped(Vector3.ONE * 0.1)
			]
		)
	)
