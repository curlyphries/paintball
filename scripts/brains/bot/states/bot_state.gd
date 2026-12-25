class_name BotState
extends RefCounted
## One thing a bot can be doing. tick returns the key of the state to switch to, or
## STAY. States read the blackboard and its percept. They never cast rays.

const STAY := &""
const HOLD := &"hold"
const OBJECTIVE := &"objective"
const APPROACH := &"approach"
const SHOOT := &"shoot"
const REPOSITION := &"reposition"
const INVESTIGATE := &"investigate"
const OUT := &"out"
## How far a bot will go for cover when paint starts flying, and how soon it may again.
const DUCK_COVER_RADIUS := 6.0
const DUCK_GAP_SECONDS := 2.5

var bb: BotBlackboard


func setup(p_bb: BotBlackboard) -> void:
	bb = p_bb


## One of each state, keyed by name, all sharing a blackboard.
static func create_all(p_bb: BotBlackboard) -> Dictionary[StringName, BotState]:
	var states: Dictionary[StringName, BotState] = {
		HOLD: BotHoldState.new(),
		OBJECTIVE: BotJobState.new(),
		APPROACH: BotApproachState.new(),
		SHOOT: BotShootState.new(),
		REPOSITION: BotRepositionState.new(),
		INVESTIGATE: BotInvestigateState.new(),
		OUT: BotOutState.new(),
	}
	for key: StringName in states:
		states[key].setup(p_bb)
	return states


func enter() -> void:
	pass


func tick(_delta: float) -> StringName:
	return STAY


func exit() -> void:
	pass


## SHOOT or APPROACH if there is a spotted enemy this bot should take on, else STAY.
func engage_key() -> StringName:
	if not bb.percept.sees_target():
		return STAY
	var target: Combatant = bb.percept.best_target
	if bb.in_range(target):
		return SHOOT
	if bb.can_chase(target):
		return APPROACH
	if bb.percept.under_fire and bb.distance_to(target.global_position) <= bb.profile.engage_range:
		# Too far to like and not allowed to close in, but they started it.
		bb.hold_ground()
		return SHOOT
	return STAY


## Where to go when the enemy this bot was on is no longer a target. One that stepped
## out of sight is worth a look. One that was tagged is gone in a puff of paint: there
## is nothing to go and look at, so the bot gets on with its job.
func lost_target_key(target: Combatant) -> StringName:
	if is_instance_valid(target) and not target.is_in_play():
		bb.percept.has_last_known = false
		return OBJECTIVE
	return INVESTIGATE


## REPOSITION if paint just went past and there is cover close by, else STAY.
func duck_key() -> StringName:
	if not bb.percept.under_fire or bb.now - bb.last_reposition_at < DUCK_GAP_SECONDS:
		return STAY
	if bb.presses():
		# Pressing: no ducking. Go and find whoever is shooting.
		return STAY
	# Counts as a try either way, so a bot in the open doesn't search every frame.
	bb.last_reposition_at = bb.now
	bb.cover_spot = bb.cover.find(bb.percept.threat_position, DUCK_COVER_RADIUS)
	return REPOSITION if bb.cover_spot != BotCover.NO_COVER else STAY
