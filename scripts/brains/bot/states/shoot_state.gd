class_name BotShootState
extends BotState
## Has a target in range: faces it, fires and keeps sidestepping so it isn't an easy mark.

## How long a bot stands in the open before it looks for cover differs by difficulty,
## so it is in BotProfile. The rest is how the sidestep and the duck feel, the same
## for every bot.
const STRAFE_MIN_SECONDS := 0.5
const STRAFE_MAX_SECONDS := 1.4
## Chance that a sidestep is a short stand-still instead.
const PAUSE_CHANCE := 0.2
const BACK_OFF_SPEED := 0.7
## A strafing bot moving slower than this has walked into something.
const BLOCKED_SPEED := 0.6
## Seconds between ducks for cover when paint keeps coming.
const DUCK_COOLDOWN_MIN := 1.5
const DUCK_COOLDOWN_MAX := 3.5
## Just back from cover and still loading: finish in the open instead of ducking again.
const RELOAD_DUCK_GAP := 1.5
## How far a bot looks for cover to pop in and out of once it has been in the open
## too long. A search radius for BotCover, which only has three to choose from.
const POP_COVER_RADIUS := 8.0
## A bot this near the spot its job gave it is "at its post".
const POST_RADIUS := 2.0

var _strafe: float = 1.0
var _strafe_left: float = 0.0
var _strafe_age: float = 0.0
var _duck_cooldown: float = 4.0
var _exposed_left: float = 2.0
## Who this bot was shooting at a frame ago.
var _target: Combatant


func enter() -> void:
	bb.motion.release()
	_strafe = 1.0 if bb.ctx.rng.randf() < 0.5 else -1.0
	_strafe_left = bb.ctx.rng.randf_range(STRAFE_MIN_SECONDS, STRAFE_MAX_SECONDS)
	_strafe_age = 0.0
	_duck_cooldown = bb.ctx.rng.randf_range(DUCK_COOLDOWN_MIN, DUCK_COOLDOWN_MAX)
	_exposed_left = _exposed_seconds()
	bb.cover_spot = BotCover.NO_COVER
	_target = bb.percept.best_target


func tick(delta: float) -> StringName:
	if not bb.percept.sees_target():
		return lost_target_key(_target)
	var target: Combatant = bb.percept.best_target
	_target = target
	if bb.needs_reload() and bb.now - bb.last_reposition_at > RELOAD_DUCK_GAP:
		return REPOSITION
	if not bb.in_range_loose(target):
		return APPROACH
	_exposed_left -= delta
	var shot_at: bool = bb.percept.under_fire and bb.now - bb.last_reposition_at > _duck_cooldown
	# A bot that is pressing stays out and keeps shooting. It only leaves to reload.
	if (shot_at or _exposed_left <= 0.0) and not bb.presses() and _found_cover(target):
		return REPOSITION
	bb.aim.track(target, bb.percept.target_part, delta, true)
	if bb.aim.has_shot():
		# Only a shot counts as having somebody to shoot at. Aiming at a target the
		# bot can't fire on (a teammate in the way) must not hold off the hunt.
		bb.coordinator.note_contact()
	_sidestep(target, delta)
	return STAY


## Looks for somewhere close to pop behind. With none, the bot fights on in the open.
func _found_cover(target: Combatant) -> bool:
	_exposed_left = _exposed_seconds()
	bb.last_reposition_at = bb.now
	bb.cover_spot = bb.cover.find(target.global_position, POP_COVER_RADIUS)
	return bb.cover_spot != BotCover.NO_COVER


## Nobody stands in the open for long: after this many seconds of shooting the bot
## looks for cover within a few steps and pops in and out of it.
func _exposed_seconds() -> float:
	return bb.ctx.rng.randf_range(bb.profile.exposed_seconds_min, bb.profile.exposed_seconds_max)


func _sidestep(target: Combatant, delta: float) -> void:
	_strafe_left -= delta
	_strafe_age += delta
	var walked_into_something: bool = (
		_strafe != 0.0 and _strafe_age > 0.3 and bb.body.mover.horizontal_speed() < BLOCKED_SPEED
	)
	if _strafe_left <= 0.0 or walked_into_something:
		_pick_strafe(walked_into_something)
	var forward: float = 0.0
	if bb.distance_to(target.global_position) < bb.too_close_distance():
		forward = -BACK_OFF_SPEED
	bb.intent.move = _clear_of_enemy_base(Vector2(_strafe, forward))
	# A bot that crouches at its post keeps low while it shoots from it. It also keeps
	# still, which is what a post is for: a steady shot. Paint coming close, or somebody
	# getting too near, and it moves like anyone else.
	if bb.role.wants_crouch() and bb.distance_to(bb.anchor) < POST_RADIUS:
		bb.intent.crouch = true
		if not bb.percept.under_fire and forward == 0.0:
			bb.intent.move = Vector2.ZERO


## A firefight at the edge of an enemy base must not drift into it: that is where
## their tagged players come back in. Sidestep the other way, or stand.
func _clear_of_enemy_base(move: Vector2) -> Vector2:
	if not bb.heads_into_enemy_base(move):
		return move
	_strafe = -_strafe
	var other_way := Vector2(_strafe, 0.0)
	return Vector2.ZERO if bb.heads_into_enemy_base(other_way) else other_way


func _pick_strafe(blocked: bool) -> void:
	_strafe_age = 0.0
	_strafe_left = bb.ctx.rng.randf_range(STRAFE_MIN_SECONDS, STRAFE_MAX_SECONDS)
	if blocked:
		_strafe = -_strafe
	elif bb.ctx.rng.randf() < PAUSE_CHANCE:
		_strafe = 0.0
		_strafe_left *= 0.5
	elif _strafe == 0.0:
		_strafe = 1.0 if bb.ctx.rng.randf() < 0.5 else -1.0
	else:
		_strafe = -_strafe
