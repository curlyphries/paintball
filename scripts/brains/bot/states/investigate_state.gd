class_name BotInvestigateState
extends BotState
## Lost sight of someone, heard a shot or got a callout: goes to that spot and looks
## around. A bot on a short leash just turns to face it.

const LOOK_SECONDS := 4.0
const TRAVEL_SECONDS := 12.0
const SWEEP_ANGLE := 1.1
const SWEEP_SPEED := 1.5
## A newer lead this far from the old one is worth changing course for.
const NEW_LEAD_DISTANCE := 4.0
## Somebody who just stepped out of sight is watched for before the bot walks after
## them. They usually step back out, and walking up to cover is how you get tagged.
const WATCH_MIN_SECONDS := 2.0
const WATCH_MAX_SECONDS := 4.0

var _spot: Vector3 = Vector3.ZERO
var _looking: bool = false
var _timer: float = 0.0
var _look_yaw: float = 0.0
var _watch_left: float = 0.0
var _cover_checked: bool = false


func enter() -> void:
	_timer = 0.0
	_watch_left = 0.0
	_cover_checked = false
	if bb.push_now or bb.presses():
		# It has done its waiting behind cover already, or its side has the numbers.
		# Go and flush them out.
		bb.push_now = false
	elif bb.percept.has_last_known and not bb.percept.under_fire:
		_watch_left = bb.ctx.rng.randf_range(WATCH_MIN_SECONDS, WATCH_MAX_SECONDS)
	_set_spot(_freshest_lead())


func tick(delta: float) -> StringName:
	if engage_key() != STAY:
		return APPROACH
	if duck_key() != STAY:
		return REPOSITION
	if _watch_left > 0.0:
		return _watch(delta)
	_timer += delta
	if not _looking:
		_follow_newer_lead()
		_go(delta)
		return STAY
	bb.aim.face_yaw(_look_yaw + sin(_timer * SWEEP_SPEED) * SWEEP_ANGLE, delta)
	if _timer >= LOOK_SECONDS:
		bb.percept.forget()
		return OBJECTIVE
	return STAY


## They stepped out of sight. Get behind something if there is anything close and
## look again from there. Out in the open, keep the marker on the spot and wait.
func _watch(delta: float) -> StringName:
	if not _cover_checked:
		_cover_checked = true
		bb.cover_spot = bb.cover.find(_spot, DUCK_COVER_RADIUS)
		if bb.cover_spot != BotCover.NO_COVER:
			return REPOSITION
	_watch_left -= delta
	bb.aim.face(_spot, delta)
	return STAY


func _go(delta: float) -> void:
	bb.aim.relax(delta)
	var result: BotMotion.Result = bb.motion.travel(_spot, false, delta)
	if result != BotMotion.Result.MOVING or _timer >= TRAVEL_SECONDS:
		_start_looking()


func _start_looking() -> void:
	_looking = true
	_timer = 0.0
	_look_yaw = bb.intent.look_yaw


func _set_spot(lead: Vector3) -> void:
	_spot = bb.keep_out(lead)
	_looking = false
	# Paint coming in pulls anyone but a post-holder forward, however far it came from.
	var pulled: bool = bb.percept.under_fire and not (bb.role is DefenderRole)
	if not pulled and not bb.in_leash(_spot):
		# Too far from the post to go: stand and watch that way instead.
		_start_looking()
		_look_yaw = Navigator.yaw_toward(bb.body.global_position, lead)


func _freshest_lead() -> Vector3:
	if bb.percept.under_fire:
		return bb.percept.threat_position
	if bb.percept.has_lead():
		return bb.percept.lead_position()
	return bb.body.global_position


func _follow_newer_lead() -> void:
	if not bb.percept.has_lead():
		return
	var lead: Vector3 = bb.percept.lead_position()
	var age: float = (
		bb.percept.last_known_age if bb.percept.has_last_known else bb.percept.heard_age
	)
	if age < 0.5 and lead.distance_to(_spot) > NEW_LEAD_DISTANCE:
		_set_spot(lead)
