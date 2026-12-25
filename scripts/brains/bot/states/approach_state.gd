class_name BotApproachState
extends BotState
## Has a target that is too far away: closes in to where its marker is good, keeping
## its eyes on them.

## Beyond this many times the shooting range the bot just runs. Inside it, it may fire.
const FIRE_RANGE_FACTOR := 1.1
## After finding the way blocked, don't try walking to a target again for this long.
const BLOCKED_SECONDS := 3.0
## Nobody walks straight at a marker: the bot weaves from side to side as it closes.
const WEAVE_AMOUNT := 0.7
const WEAVE_SPEED := 2.6

var _weave_time: float = 0.0
## Who this bot was closing in on a frame ago.
var _target: Combatant


func enter() -> void:
	_weave_time = bb.ctx.rng.randf_range(0.0, TAU)
	_target = bb.percept.best_target


func tick(delta: float) -> StringName:
	if not bb.percept.sees_target():
		return lost_target_key(_target)
	var target: Combatant = bb.percept.best_target
	_target = target
	if bb.in_range(target):
		return SHOOT
	if not bb.can_chase(target):
		return OBJECTIVE
	var distance: float = bb.distance_to(target.global_position)
	var near: bool = distance <= bb.shoot_range() * FIRE_RANGE_FACTOR
	bb.aim.track(target, bb.percept.target_part, delta, near)
	var result: BotMotion.Result = bb.motion.travel(
		bb.approach_point(target), not near, delta, true
	)
	if result == BotMotion.Result.MOVING:
		_weave_time += delta * WEAVE_SPEED
		var weave: float = sin(_weave_time) * WEAVE_AMOUNT
		bb.intent.move.x = clampf(bb.intent.move.x + weave, -1.0, 1.0)
		return STAY
	# As close as this bot is going to get. Fight from here if that is any use.
	bb.no_chase_until = bb.now + BLOCKED_SECONDS
	if distance <= bb.profile.engage_range:
		bb.hold_ground()
		return SHOOT
	return OBJECTIVE
