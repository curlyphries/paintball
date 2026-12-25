class_name BotRepositionState
extends BotState
## Out of paint, being shot at, or been in the open too long: ducks to the nearest
## spot the shooter can't see, reloads there, then steps back out to look again. If
## they have gone to ground too, it may go after them (how often is the difficulty's
## push_chance), so a fight ends in a tag and not in both sides wandering off.

enum Step { RUN, HIDE, PEEK }

## How long the bot stays tucked in is the difficulty's own number (hide_seconds in
## BotProfile): pop out, fire a burst, drop back, wait, pop out again. A bot still
## loading when that time is up gets this much longer and then steps out anyway.
const HIDE_GRACE_SECONDS := 0.7
const RUN_MAX_SECONDS := 1.6
const PEEK_MAX_SECONDS := 1.6
## Back at the firing spot, how long to look for them before giving up.
const PEEK_LOOK_SECONDS := 1.2
## With no cover in reach, back off this far instead, still facing the shooter.
const SIDESTEP_DISTANCE := 4.0
const COVER_RADIUS := 6.0
## Cover this close is backed into with the marker still up. Further, the bot turns and runs.
const BACK_IN_DISTANCE := 4.0
const OPEN_DODGE_SECONDS := 0.7

var _step: Step = Step.RUN
var _spot: Vector3 = Vector3.ZERO
var _fire_spot: Vector3 = Vector3.ZERO
var _threat: Vector3 = Vector3.ZERO
var _step_time: float = 0.0
var _hide_seconds: float = 1.0
var _has_cover: bool = false
var _back_in: bool = true
## Seconds spent looking from the firing spot. Negative while still walking to it.
var _looked_for: float = -1.0
## True if there was somebody real to hide from, not just a guess at where they might be.
var _has_threat: bool = false


func enter() -> void:
	bb.last_reposition_at = bb.now
	_fire_spot = bb.body.global_position
	_has_threat = bb.percept.sees_target() or bb.percept.under_fire or bb.percept.has_lead()
	_threat = _threat_position()
	_spot = bb.cover_spot
	bb.cover_spot = BotCover.NO_COVER
	if _spot == BotCover.NO_COVER:
		_spot = bb.cover.find(_threat, COVER_RADIUS)
	_has_cover = _spot != BotCover.NO_COVER
	if not _has_cover:
		_spot = _sidestep_spot()
	_spot = bb.keep_out(_spot)
	_back_in = not _has_cover or bb.distance_to(_spot) <= BACK_IN_DISTANCE
	_hide_seconds = bb.ctx.rng.randf_range(bb.profile.hide_seconds_min, bb.profile.hide_seconds_max)
	_begin(Step.RUN)


func exit() -> void:
	bb.last_reposition_at = bb.now


func tick(delta: float) -> StringName:
	_step_time += delta
	bb.intent.reload = true
	match _step:
		Step.RUN:
			return _run(delta)
		Step.HIDE:
			return _hide(delta)
	return _peek(delta)


func _begin(step: Step) -> void:
	_step = step
	_step_time = 0.0
	_looked_for = -1.0


func _run(delta: float) -> StringName:
	if _back_in:
		bb.aim.face(_threat, delta)
	else:
		bb.aim.relax(delta)
	var result: BotMotion.Result = bb.motion.travel(_spot, true, delta, _back_in)
	if result != BotMotion.Result.MOVING or _step_time >= RUN_MAX_SECONDS:
		_begin(Step.HIDE)
	return STAY


func _hide(delta: float) -> StringName:
	bb.aim.face(_threat, delta)
	var loaded: bool = not bb.needs_reload()
	if loaded and bb.percept.sees_target():
		# They came round the corner. No point hiding from someone who can see you.
		return SHOOT
	if not _has_cover:
		return _dodge_in_the_open(loaded)
	bb.intent.crouch = true
	if (loaded and _step_time >= _hide_seconds) or _step_time >= _longest_hide():
		_begin(Step.PEEK)
	return STAY


func _longest_hide() -> float:
	return bb.profile.hide_seconds_max + HIDE_GRACE_SECONDS


## Nothing to hide behind: keep moving from side to side until the marker is loaded.
func _dodge_in_the_open(loaded: bool) -> StringName:
	if loaded or _step_time >= _longest_hide():
		return OBJECTIVE
	var side: float = (
		1.0 if fmod(_step_time, OPEN_DODGE_SECONDS * 2.0) < OPEN_DODGE_SECONDS else -1.0
	)
	bb.intent.move = Vector2(side, 0.0)
	return STAY


## Steps back out to where the bot was shooting from, marker up, and looks.
func _peek(delta: float) -> StringName:
	if bb.percept.sees_target():
		return SHOOT
	bb.aim.face(_threat, delta)
	if _looked_for < 0.0:
		var result: BotMotion.Result = bb.motion.travel(_fire_spot, false, delta, true)
		if result != BotMotion.Result.MOVING or _step_time >= PEEK_MAX_SECONDS:
			_looked_for = 0.0
		return STAY
	_looked_for += delta
	return _push_or_move_on() if _looked_for >= PEEK_LOOK_SECONDS else STAY


## Nobody in sight from the firing spot. Go round after them, or get on with the job.
func _push_or_move_on() -> StringName:
	if not _has_threat:
		return OBJECTIVE
	# With the numbers on its side a bot that pushes at all always does.
	if not bb.presses() and bb.ctx.rng.randf() >= bb.profile.push_chance:
		return OBJECTIVE
	if not bb.in_leash(bb.keep_out(_threat)):
		# A bot holding a post does not leave it to go looking.
		return OBJECTIVE
	bb.percept.set_last_known(_threat)
	bb.push_now = true
	return INVESTIGATE


func _threat_position() -> Vector3:
	if bb.percept.sees_target():
		return bb.percept.best_target.global_position
	if bb.percept.under_fire:
		return bb.percept.threat_position
	if bb.percept.has_lead():
		return bb.percept.lead_position()
	return bb.body.global_position - bb.body.global_transform.basis.z * 10.0


func _sidestep_spot() -> Vector3:
	var here: Vector3 = bb.body.global_position
	var toward := Vector3(_threat.x - here.x, 0.0, _threat.z - here.z)
	if toward.length_squared() < 0.01:
		toward = Vector3.FORWARD
	var side: Vector3 = toward.normalized().cross(Vector3.UP)
	if bb.ctx.rng.randf() < 0.5:
		side = -side
	return here + side * SIDESTEP_DISTANCE - toward.normalized() * SIDESTEP_DISTANCE
