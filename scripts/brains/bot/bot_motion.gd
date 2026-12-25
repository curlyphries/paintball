class_name BotMotion
extends RefCounted
## Walks a bot to a goal through its Navigator and notices when it isn't getting there.
## It only ever writes the intent. A bot that can't get through hops straight on (that
## clears a kerb), then sidesteps each way, then reports BLOCKED so its state can pick
## somewhere else.

enum Result { MOVING, ARRIVED, BLOCKED }

const NO_GOAL := Vector3.INF
## How often progress is checked, and the least a walking bot gains in that time.
## Half a second: a jam is dealt with before anybody watching has time to notice it.
## It is ground gained (how far the bot is from where it was), not ground covered, so
## turning round and round on the spot is a jam too.
const WINDOW_SECONDS := 0.5
const STALL_DISTANCE := 0.25
## A slower check for the jam the quick one can't see: a bot that walks its path to and
## fro between two corners, a couple of metres each way. This long on the path and still
## this near where it started is a failed trip.
const NO_HEADWAY_SECONDS := 4.0
const NO_HEADWAY_DISTANCE := 1.0
const DODGE_SECONDS := 0.6
## Radians off the path a sidestep goes: mostly sideways, a little forward.
const DODGE_ANGLE := 1.25
const MAX_STALLS := 3
const HOP_SECONDS := 1.0
## The path ended this near a goal the Navigator calls unreachable: good enough. The
## goal is inside something, or it is where a shot came from, which is at eye height
## and reads as unreachable even with the bot standing right under it.
const CLOSE_ENOUGH := 4.0
## This long walking at a goal that has stayed put without getting there is a failed trip.
const GIVE_UP_SECONDS := 40.0
## A goal that has moved this far since the clock started is a target on the move, not
## a spot the bot is failing to reach, so the clock starts again.
const GOAL_MOVED_DISTANCE := 2.0
## Getting this much nearer the goal clears the stall count.
const PROGRESS_STEP := 1.5
## A goal that moves less than this is the same trip (a target that is walking).
const SAME_TRIP_DISTANCE := 8.0

var _body: Combatant
var _ctx: MatchContext
var _intent: CombatantIntent
var _footing: BotFooting
var _scratch := CombatantIntent.new()
var _goal: Vector3 = NO_GOAL
var _used: bool = false
## True on a frame the bot walked along its path, as against dodging or hopping by hand.
var _on_path: bool = false
var _goal_age: float = 0.0
## Where the goal was when the give-up clock last started.
var _clock_goal: Vector3 = NO_GOAL
var _path_yaw: float = 0.0
var _window_left: float = WINDOW_SECONDS
var _window_from: Vector3 = Vector3.ZERO
var _headway_left: float = NO_HEADWAY_SECONDS
var _headway_from: Vector3 = Vector3.ZERO
var _stalls: int = 0
var _best_distance: float = INF
var _dodge_left: float = 0.0
var _dodge_side: float = 1.0
## Radians off the path the dodge under way goes. Zero is the straight-on hop.
var _dodge_offset: float = 0.0
var _dodge_fails: int = 0
var _dodge_from: Vector3 = Vector3.ZERO
var _hop_left: float = 0.0
var _hopped: bool = false
var _spacing := BotSpacing.new()


func setup(body: Combatant, ctx: MatchContext, footing: BotFooting) -> void:
	_body = body
	_ctx = ctx
	_intent = body.intent
	_footing = footing
	_spacing.setup(body, ctx)
	# A coin toss, not the body's number: on a mirrored map the two teams' numbers are
	# not mirror images of each other, and neither side should lean one way.
	_dodge_side = 1.0 if ctx.rng.randf() < 0.5 else -1.0


func begin_frame() -> void:
	_used = false
	_on_path = false


## A frame with no travel means the trip is over, so the Navigator must not look busy.
func end_frame() -> void:
	if not _used:
		release()


func release() -> void:
	if _body.navigator.is_active():
		_body.navigator.stop()
	_goal = NO_GOAL


func is_travelling() -> bool:
	return _goal != NO_GOAL


## True if this frame's walking is along the path. False for a dodge, a hop or anything
## a state does by hand: those get a tighter check for stepping off the walkable mesh.
func is_following_path() -> bool:
	return _on_path


## Walks toward goal this frame. With keep_facing the bot keeps looking where its
## aim points and sidesteps along the path instead of turning to face it.
func travel(goal: Vector3, sprint: bool, delta: float, keep_facing: bool = false) -> Result:
	_used = true
	if _goal == NO_GOAL or goal.distance_to(_goal) > SAME_TRIP_DISTANCE:
		_begin_trip()
	if _clock_goal == NO_GOAL or goal.distance_to(_clock_goal) > GOAL_MOVED_DISTANCE:
		_clock_goal = goal
		_goal_age = 0.0
		_reset_headway()
	_goal = goal
	_goal_age += delta
	_body.navigator.go_to(goal)
	if _hop_left > 0.0:
		return _hop(delta, keep_facing)
	if _body.navigator.arrived():
		return _finish_or_hop(delta, keep_facing)
	if _goal_age > GIVE_UP_SECONDS or _has_made_no_headway(delta):
		return _give_up()
	if _dodge_left > 0.0:
		return _dodge(delta)
	_steer(delta, keep_facing)
	_on_path = true
	_intent.sprint = sprint
	_intent.move.x = clampf(_intent.move.x + _spacing.nudge(delta), -1.0, 1.0)
	return _watch(delta)


func _begin_trip() -> void:
	_clock_goal = NO_GOAL
	_stalls = 0
	_dodge_fails = 0
	_dodge_left = 0.0
	_hop_left = 0.0
	_hopped = false
	_best_distance = INF
	_path_yaw = _intent.look_yaw
	_reset_window()
	_reset_headway()


func _reset_window() -> void:
	_window_left = WINDOW_SECONDS
	_window_from = _body.global_position


func _reset_headway() -> void:
	_headway_left = NO_HEADWAY_SECONDS
	_headway_from = _body.global_position


func _steer(delta: float, keep_facing: bool) -> void:
	if not keep_facing:
		_body.navigator.steer(_intent, delta)
		_path_yaw = _intent.look_yaw
		return
	_scratch.look_yaw = _path_yaw
	_body.navigator.steer(_scratch, delta)
	_path_yaw = _scratch.look_yaw
	_move_along(_path_yaw, _scratch.move.y)


## Writes "walk this way" into the intent whichever way the body is facing.
func _move_along(heading_yaw: float, speed: float) -> void:
	var off: float = angle_difference(_intent.look_yaw, heading_yaw)
	_intent.move = Vector2(-sin(off), cos(off)) * speed


## The Navigator says the trip is done. If no path led to the goal and the bot is
## nowhere near it, the bot is on a navmesh island (a crate top) or the goal is.
func _finish_or_hop(delta: float, keep_facing: bool) -> Result:
	var navigator: Navigator = _body.navigator
	if navigator.is_reachable() or navigator.distance_left() <= CLOSE_ENOUGH:
		_goal = NO_GOAL
		return Result.ARRIVED
	if _hopped:
		return _give_up()
	_hopped = true
	_hop_left = HOP_SECONDS
	_jump_if_safe(Navigator.yaw_toward(_body.global_position, _goal))
	return _hop(delta, keep_facing)


## Walks straight at the goal for a moment, which gets a bot down off a crate.
func _hop(delta: float, keep_facing: bool) -> Result:
	_hop_left -= delta
	var heading: float = Navigator.yaw_toward(_body.global_position, _goal)
	if not keep_facing:
		_intent.look_yaw = lerp_angle(_intent.look_yaw, heading, clampf(8.0 * delta, 0.0, 1.0))
	_move_along(heading, 1.0)
	if _hop_left <= 0.0:
		_reset_window()
	return Result.MOVING


func _dodge(delta: float) -> Result:
	_dodge_left -= delta
	_move_along(_path_yaw + _dodge_offset, 1.0)
	if _dodge_left > 0.0:
		return Result.MOVING
	_reset_window()
	if BotField.flat_distance(_body.global_position, _dodge_from) >= STALL_DISTANCE:
		return Result.MOVING
	if _dodge_offset == 0.0:
		# Hopping straight on did not clear it. Go round.
		_start_dodge(_dodge_side * DODGE_ANGLE)
		return Result.MOVING
	# That side is walled off too. Try the other once, then give up.
	_dodge_fails += 1
	if _dodge_fails >= 2:
		return _give_up()
	_dodge_side = -_dodge_side
	_start_dodge(_dodge_side * DODGE_ANGLE)
	return Result.MOVING


## Starts a moment of walking offset radians off the path, with a hop if there is
## walkable floor to land on.
func _start_dodge(offset: float) -> void:
	_dodge_offset = offset
	_dodge_left = DODGE_SECONDS
	_dodge_from = _body.global_position
	_jump_if_safe(_path_yaw + offset)


## A hop gets a bot over a kerb or down off a crate, but a jump can't be stopped half
## way, so there has to be floor where it comes down, and floor it can walk on from:
## the walkable mesh, not the top of a planting bed. Without it the bot just walks,
## and BotFooting stops that at the edge.
func _jump_if_safe(heading_yaw: float) -> void:
	_intent.jump = _footing.can_jump_toward(BotFooting.direction_for(heading_yaw))


## True once the bot has spent four seconds on this trip, dodges and all, and is back
## where it started. A hop will not mend that: the state has to pick somewhere else.
func _has_made_no_headway(delta: float) -> bool:
	_headway_left -= delta
	if _headway_left > 0.0:
		return false
	var gained: float = _body.global_position.distance_to(_headway_from)
	_reset_headway()
	return gained < NO_HEADWAY_DISTANCE


func _watch(delta: float) -> Result:
	_window_left -= delta
	if _window_left > 0.0:
		return Result.MOVING
	var moved: float = BotField.flat_distance(_body.global_position, _window_from)
	_reset_window()
	if moved >= STALL_DISTANCE:
		var left: float = _body.navigator.distance_left()
		if left < _best_distance - PROGRESS_STEP:
			_best_distance = left
			_stalls = 0
			_dodge_fails = 0
		return Result.MOVING
	_stalls += 1
	if _stalls > MAX_STALLS:
		return _give_up()
	# The first time, hop straight on: most jams are a kerb, a lip or the foot of a ramp.
	_start_dodge(0.0 if _stalls == 1 else _dodge_side * DODGE_ANGLE)
	return Result.MOVING


func _give_up() -> Result:
	_body.navigator.stop()
	_goal = NO_GOAL
	_intent.move = Vector2.ZERO
	return Result.BLOCKED
