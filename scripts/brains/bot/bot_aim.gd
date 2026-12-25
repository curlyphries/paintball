class_name BotAim
extends RefCounted
## Points a bot's marker. Leads a moving target, turns smoothly, wobbles by skill and
## decides when to pull the trigger. It writes the look and fire parts of the intent.

## How big the error is, how fast the marker turns and how long the bursts are differ
## by difficulty, so they are in BotProfile. The numbers here are the shape of the
## aiming itself (how the error drifts, what steadies it) and are the same for every bot.
const TURN_GAIN := 9.0
const WOBBLE_PITCH_SCALE := 0.4
const WOBBLE_FOLLOW := 5.0
## The error never gets wilder than this many deviations.
const WOBBLE_LIMIT := 2.5
## A new target takes this long to settle on, with this much extra error at first.
const SETTLE_SECONDS := 1.2
const SETTLE_EXTRA := 1.5
## Extra error while the bot itself is on the move.
const MOVING_EXTRA := 0.4
## A bot that is crouched and still shoots this much tighter.
const BRACED_FACTOR := 0.65
## Radians. Inside this the bot calls itself "on target" and may fire.
const FIRE_CONE := 0.1
## No shot if the line of fire passes this close to a teammate's body, in metres. A
## little more than half a body wide: geometry, not difficulty.
const TEAMMATE_CLEARANCE := 0.5
## Markers that fire faster than this are fired in bursts with a breath between.
const BURST_MARKER_INTERVAL := 0.3
## A ball that would pass well wide of the body is not fired at all: it could not have
## tagged anybody, it only empties the hopper. How wide is "well wide" differs by
## difficulty (BotProfile.wasted_ball_margin). The bot then waits as long as if it had
## fired it, so the balls that would hit, or only just miss, go no sooner than they
## always did. This changes how many balls a bot wastes, not how often it tags.
const BODY_HALF_WIDTH := 0.35
const BODY_HALF_HEIGHT := 0.6
## A target is never led by more flight than this, so a ball that will not get there does
## not swing the aim off across the map.
const MAX_LEAD_SECONDS := 3.0

## How many balls it has passed up because they would have gone well wide. For tests
## and tuning.
var balls_passed_up: int = 0

var _body: Combatant
var _ctx: MatchContext
var _profile: BotProfile
var _intent: CombatantIntent
var _accuracy: float = 0.55
var _used: bool = false
var _active: bool = false
var _base_yaw: float = 0.0
var _base_pitch: float = 0.0
var _error: Vector2 = Vector2.ZERO
var _error_goal: Vector2 = Vector2.ZERO
var _error_left: float = 0.0
var _settle_left: float = 0.0
var _target_id: int = -1
var _burst_left: float = 0.6
var _pause_left: float = 0.0
var _on_target: bool = false
var _firing: bool = false
## True while the bot has a shot it would take: lined up, allowed, nobody in the way.
## The trigger is only pulled for the part of that time the ball could land.
var _has_shot: bool = false
## Seconds the trigger stays off after a ball was passed up, as if it had been fired.
var _passed_up_left: float = 0.0


func setup(body: Combatant, ctx: MatchContext, profile: BotProfile, accuracy: float) -> void:
	_body = body
	_ctx = ctx
	_profile = profile
	_intent = body.intent
	_accuracy = accuracy


func begin_frame() -> void:
	_used = false
	_on_target = false


func end_frame() -> void:
	if not _used:
		_active = false
		_firing = false
		_has_shot = false


func on_target() -> bool:
	return _on_target


## True if the trigger was pulled this frame.
func is_firing() -> bool:
	return _used and _firing


## True if the bot had somebody it could shoot at this frame, whether or not the marker
## was pointing near enough to be worth a ball right then.
func has_shot() -> bool:
	return _used and _has_shot


## Aims at a target this frame and fires if allowed, lined up and safe.
func track(target: Combatant, part: BotPercept.Part, delta: float, may_fire: bool) -> void:
	_claim()
	if target.id != _target_id:
		_target_id = target.id
		_settle_left = SETTLE_SECONDS
	_settle_left = maxf(_settle_left - delta, 0.0)
	# The wait after a passed-up ball runs down whether or not there is a shot to take,
	# the same as a marker that really fired gets ready again between bursts.
	_passed_up_left = maxf(_passed_up_left - delta, 0.0)
	var eye: Vector3 = _body.eye_position()
	var point: Vector3 = aim_point(target, part)
	var want_yaw: float = Navigator.yaw_toward(eye, point)
	var want_pitch: float = asin(clampf((point - eye).normalized().y, -1.0, 1.0))
	_turn(want_yaw, want_pitch, delta)
	_wobble(delta)
	_intent.look_yaw = _base_yaw + _error.x
	_intent.look_pitch = clampf(_base_pitch + _error.y, -Mover.PITCH_LIMIT, Mover.PITCH_LIMIT)
	_on_target = (
		absf(angle_difference(_base_yaw, want_yaw)) < FIRE_CONE
		and absf(_base_pitch - want_pitch) < FIRE_CONE
	)
	var in_burst: bool = _burst(delta)
	_has_shot = (
		may_fire and _on_target and in_burst and _ctx.is_playing() and line_is_clear(eye, point)
	)
	_firing = _has_shot and _pull_or_pass(eye.distance_to(point), want_yaw, want_pitch)
	_intent.fire = _firing


## The bot has a shot. True if it should pull the trigger for it. A ball that would go
## well wide is passed up instead, and the trigger then stays off for as long as the
## marker would have taken to be ready again, so passing balls up never lets a bot
## wait for its aim to come good and fire sooner than it could have.
func _pull_or_pass(distance: float, want_yaw: float, want_pitch: float) -> bool:
	if _passed_up_left > 0.0:
		return false
	if _could_land(distance, want_yaw, want_pitch):
		return true
	var mount: WeaponMount = _body.weapon_mount
	if mount.can_fire():
		# This is the ball that would have gone now. Skip it and wait for the next.
		balls_passed_up += 1
		_passed_up_left = mount.current.fire_interval * mount.fire_interval_mult
	return false


## True if a ball fired the way the marker points right now would pass through the
## target or close by it. distance is how far off the target is.
func _could_land(distance: float, want_yaw: float, want_pitch: float) -> bool:
	var def: WeaponDef = _body.weapon_mount.current
	var slack: float = _profile.wasted_ball_margin
	slack += 0.0 if def == null else def.spread * distance
	var across: float = absf(angle_difference(want_yaw, _intent.look_yaw)) * distance
	var up_or_down: float = absf(_intent.look_pitch - want_pitch) * distance
	return across <= BODY_HALF_WIDTH + slack and up_or_down <= BODY_HALF_HEIGHT + slack


## Turns to look at a spot. No wobble and no shooting.
func face(point: Vector3, delta: float) -> void:
	var eye: Vector3 = _body.eye_position()
	var to_point: Vector3 = point - eye
	if Vector2(to_point.x, to_point.z).length_squared() < 0.04:
		return
	face_yaw(Navigator.yaw_toward(eye, point), delta)


func face_yaw(yaw: float, delta: float) -> void:
	_claim()
	_turn(yaw, 0.0, delta)
	_intent.look_yaw = _base_yaw
	_intent.look_pitch = _base_pitch


## Brings the marker back to level while the bot is just walking.
func relax(delta: float) -> void:
	_intent.look_pitch = lerpf(_intent.look_pitch, 0.0, clampf(6.0 * delta, 0.0, 1.0))


## Where to point to hit a target: ahead of it if it is moving, and above it by however
## much the marker in hand lobs its paintballs over that distance.
func aim_point(target: Combatant, part: BotPercept.Part) -> Vector3:
	var point: Vector3 = BotPercept.part_position(target, part)
	var def: WeaponDef = _body.weapon_mount.current
	if def == null or def.muzzle_speed <= 0.0:
		return point
	var eye: Vector3 = _body.eye_position()
	var flight: float = minf(Ballistics.flight_time(def, eye.distance_to(point)), MAX_LEAD_SECONDS)
	var drift := Vector3(target.velocity.x, 0.0, target.velocity.z)
	point += drift * flight * _profile.lead_factor
	return Ballistics.aim_point(def, eye, point)


## False if a teammate in play is in the way of a shot from the eye to the aim point.
## Measured in three dimensions against the whole standing body, so a teammate on a
## platform above or below the line of fire does not hold the shot.
func line_is_clear(eye: Vector3, point: Vector3) -> bool:
	var length: float = eye.distance_to(point)
	if length < 0.01:
		return true
	var direction: Vector3 = (point - eye) / length
	for mate: Combatant in _ctx.combatants.on_team(_body.team_id):
		if mate == _body or not mate.is_in_play():
			continue
		var feet: Vector3 = mate.global_position
		var tall: float = Mover.CROUCH_HEIGHT if mate.mover.is_crouching else Mover.STAND_HEIGHT
		var nearest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
			eye, point, feet, feet + Vector3.UP * tall
		)
		var along: float = (nearest[0] - eye).dot(direction)
		# Beside or behind the shooter, or past the target: not in the way.
		if along <= 0.0 or along >= length:
			continue
		if nearest[0].distance_to(nearest[1]) <= TEAMMATE_CLEARANCE:
			return false
	return true


## First aim frame after doing something else: start from where the body looks now,
## and already off by this bot's usual error. A marker just brought up is not dead on.
func _claim() -> void:
	_used = true
	if _active:
		return
	_active = true
	_base_yaw = _intent.look_yaw
	_base_pitch = _intent.look_pitch
	_settle_left = maxf(_settle_left, SETTLE_SECONDS * 0.5)
	_new_error()
	_error = _error_goal
	_pause_left = 0.0
	_burst_left = _burst_seconds()


func _turn(want_yaw: float, want_pitch: float, delta: float) -> void:
	var skill: float = 0.7 + 0.6 * _accuracy
	var yaw_off: float = angle_difference(_base_yaw, want_yaw)
	var yaw_step: float = minf(_profile.turn_rate * skill, absf(yaw_off) * TURN_GAIN + 0.4) * delta
	_base_yaw += clampf(yaw_off, -yaw_step, yaw_step)
	var pitch_off: float = want_pitch - _base_pitch
	var pitch_step: float = (
		minf(_profile.turn_rate * skill, absf(pitch_off) * TURN_GAIN + 0.4) * delta
	)
	_base_pitch += clampf(pitch_off, -pitch_step, pitch_step)


## A slow drift around the true aim, not a jitter: bigger for a worse shot, a fresh
## target and a bot that is running. Most misses are near misses.
func _wobble(delta: float) -> void:
	_error_left -= delta
	# The aim is not re-rolled mid-burst: a burst lands together or misses together.
	# That goes for a burst whose balls are being held back as wasted, too.
	if _error_left <= 0.0 and not _has_shot:
		_new_error()
	_error = _error.lerp(_error_goal, clampf(WOBBLE_FOLLOW * delta, 0.0, 1.0))


func _new_error() -> void:
	_error_left = _ctx.rng.randf_range(0.3, 0.7)
	var size: float = (1.0 - _accuracy) * _profile.aim_error
	size *= 1.0 + SETTLE_EXTRA * (_settle_left / SETTLE_SECONDS)
	if _body.mover.horizontal_speed() > 1.0:
		size *= 1.0 + MOVING_EXTRA
	elif _body.mover.is_crouching:
		size *= BRACED_FACTOR
	var limit: float = size * WOBBLE_LIMIT
	_error_goal = Vector2(
		clampf(_ctx.rng.randfn(0.0, size), -limit, limit),
		clampf(_ctx.rng.randfn(0.0, size), -limit, limit) * WOBBLE_PITCH_SCALE
	)


## Fast markers are fired in short bursts. Each burst is a fresh try at the aim.
func _burst(delta: float) -> bool:
	var def: WeaponDef = _body.weapon_mount.current
	if def == null or def.fire_interval >= BURST_MARKER_INTERVAL:
		return true
	if _pause_left > 0.0:
		_pause_left -= delta
		if _pause_left <= 0.0:
			_new_error()
		return false
	_burst_left -= delta
	if _burst_left <= 0.0:
		_pause_left = _ctx.rng.randf_range(_profile.burst_pause_min, _profile.burst_pause_max)
		_burst_left = _burst_seconds()
		return false
	return true


func _burst_seconds() -> float:
	return _ctx.rng.randf_range(_profile.burst_seconds_min, _profile.burst_seconds_max)
