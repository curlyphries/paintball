class_name TeamCoordinator
extends RefCounted
## One team's captain. Hands out posts and routes so two bots never share one, and
## changes bots' jobs when the score runs away or a round goes quiet. What the team
## knows about the enemy is kept in its TeamIntel.

const NOBODY := -1
## How the score moves bots between jobs. These are rules of the match, the same at
## every difficulty: how long a team waits before it goes hunting is in BotProfile.
const STANCE_SECONDS := 10.0
const STANCE_LEAD := 3
const MAX_STANCE_SHIFTS := 2
## A team this many bodies up on the other side has the numbers. So has any team with
## two or more against the last one standing.
const NUMBERS_EDGE := 2
## In a mode played in rounds, both teams press once this share of the round's clock
## has gone. A round should end with somebody tagged, not with the clock.
const PRESS_AFTER_SHARE := 0.4

var team_id: int = TeamRoster.NO_TEAM
## Sightings and noises the team's bots have passed on.
var intel := TeamIntel.new()

var _ctx: MatchContext
## Seconds of quiet before the hunt, from the match's difficulty.
var _hunt_quiet_seconds: float = 0.0
## Whether this difficulty sends everybody hunting once a round is running out.
var _hunts_late_in_round: bool = true
var _now: float = 0.0
var _last_frame: int = -1
var _stance_left: float = STANCE_SECONDS
var _idle_for: float = 0.0
var _hunting: bool = false
var _kinds: Dictionary[int, BotRoleDef.Kind] = {}
var _acting: Dictionary[int, BotRoleDef.Kind] = {}
## "pool:index" to the bot that holds it.
var _claims: Dictionary[String, int] = {}


func _init(ctx: MatchContext, p_team_id: int) -> void:
	_ctx = ctx
	team_id = p_team_id
	var profile: BotProfile = _ctx.catalog.bot_profile(_ctx.options.bot_profile_key)
	_hunt_quiet_seconds = profile.hunt_quiet_seconds
	_hunts_late_in_round = profile.hunts_late_in_round
	intel.max_helpers = profile.helpers
	if _ctx.events != null:
		_ctx.events.combatant_tagged.connect(_on_tagged)


## The captain for a team, made the first time anyone asks.
static func for_team(ctx: MatchContext, p_team_id: int) -> TeamCoordinator:
	var existing: TeamCoordinator = ctx.coordinators.get(p_team_id, null) as TeamCoordinator
	if existing != null:
		return existing
	var created := TeamCoordinator.new(ctx, p_team_id)
	ctx.coordinators[p_team_id] = created
	return created


## Every bot on the team calls this each frame. Only the first call in a frame counts.
func advance(delta: float, frame: int) -> void:
	if frame == _last_frame:
		return
	_last_frame = frame
	_now += delta
	_count_quiet(delta)
	intel.advance(delta)
	_stance_left -= delta
	if _stance_left <= 0.0:
		_stance_left = STANCE_SECONDS
		check_stance()


func now() -> float:
	return _now


## Seconds of quiet that send this team hunting.
func hunt_quiet_seconds() -> float:
	return _hunt_quiet_seconds


func register(bot_id: int, kind: BotRoleDef.Kind) -> void:
	_kinds[bot_id] = kind


func unregister(bot_id: int) -> void:
	_kinds.erase(bot_id)
	_acting.erase(bot_id)
	release(bot_id)


## The job a bot should be doing right now, which the score can change.
func acting_kind(bot_id: int, base_kind: BotRoleDef.Kind) -> BotRoleDef.Kind:
	return _acting.get(bot_id, base_kind)


## Takes the first index in order that nobody else holds. Returns -1 if all are taken.
func claim_first_free(bot_id: int, pool: StringName, order: Array[int]) -> int:
	for index: int in order:
		var holder: int = _claims.get(_claim_key(pool, index), NOBODY)
		if holder == NOBODY or holder == bot_id:
			release(bot_id, pool)
			_claims[_claim_key(pool, index)] = bot_id
			return index
	return -1


func holder_of(pool: StringName, index: int) -> int:
	return _claims.get(_claim_key(pool, index), NOBODY)


## Gives up what a bot holds. With no pool named, everything it holds.
func release(bot_id: int, pool: StringName = &"") -> void:
	var prefix: String = "" if pool == &"" else "%s:" % pool
	for key: String in _claims.keys():
		if _claims[key] == bot_id and key.begins_with(prefix):
			_claims.erase(key)


## A bot came back into play, so it gets to pick a fresh post or route.
func on_back_in_play(bot_id: int) -> void:
	release(bot_id)


## A bot on the team is shooting at somebody. The team is not short of targets.
func note_contact() -> void:
	_idle_for = 0.0


## True while this team should press: stop popping in and out of cover and go and
## finish it. That is when it has the numbers, and late in a round for both teams.
func is_pressing() -> bool:
	return has_the_numbers() or _round_is_running_out()


func _round_is_running_out() -> bool:
	if _ctx.clock == null or not _ctx.config.uses_rounds() or not _ctx.clock.limited:
		return false
	var whole: float = float(_ctx.config.round_seconds)
	return whole > 0.0 and _ctx.clock.seconds_left <= whole * (1.0 - PRESS_AFTER_SHARE)


## True while this team has clearly more bodies in play than the other side: two or
## more up, or anybody at all against their last one. A team that knows it has the
## numbers presses, so the end of a round is a push and not a long game of hide and seek.
func has_the_numbers() -> bool:
	if not _ctx.config.is_team_mode():
		return false
	var theirs: int = _ctx.combatants.enemies_of_team(team_id).size()
	if theirs == 0:
		return false
	var ours: int = 0
	for mate: Combatant in _ctx.combatants.on_team(team_id):
		if mate.is_in_play():
			ours += 1
	return ours >= theirs + NUMBERS_EDGE or (theirs == 1 and ours >= 2)


## True once the team has had nobody to shoot at for a while although somebody is in
## play to shoot at. It then goes looking, and keeps at it until it tags somebody or
## there is nobody left to find. Without this a round stalls with both sides hiding,
## and somebody who sits in their own base is never bothered.
func is_hunting() -> bool:
	# Late in a round everybody goes looking, shots or no shots: two bots trading paint
	# in one corner must not keep the rest of the team at their posts till the clock.
	# Not on a difficulty that says no to it (Easy): there bots only hunt after a quiet.
	var late: bool = _hunts_late_in_round and _round_is_running_out()
	return _ctx.config.is_team_mode() and (_hunting or late)


## Whether a bot doing this kind of job joins the hunt. Where tagged players come
## back, somebody still minds the base. Where they don't, everybody goes.
func hunts(kind: BotRoleDef.Kind) -> bool:
	if _ctx.rules != null and _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return true
	return kind != BotRoleDef.Kind.DEFENDER and kind != BotRoleDef.Kind.OVERWATCH


## A new round: nothing known about the other side any more.
func on_round_started() -> void:
	_idle_for = 0.0
	_hunting = false
	intel.clear()


## Ahead by three: a roamer covers the base. Behind by three: a defender goes hunting.
## A runaway lead (six) shifts a second bot, so the team that is winning sits back
## on its lead and the other side gets room to come back out.
func check_stance() -> void:
	_acting.clear()
	if not _ctx.config.is_team_mode():
		return
	var lead: int = _ctx.scores.team_points(team_id) - _best_enemy_points()
	@warning_ignore("integer_division")
	var shifts: int = mini(absi(lead) / STANCE_LEAD, MAX_STANCE_SHIFTS)
	if lead > 0:
		_shift(BotRoleDef.Kind.ROAMER, BotRoleDef.Kind.DEFENDER, shifts)
	else:
		_shift(BotRoleDef.Kind.DEFENDER, BotRoleDef.Kind.ROAMER, shifts)


## Quiet only counts while somebody on the other side is in play. A team that is all
## out and waiting to come back is not hiding, and hunting it would be camping it: the
## hunt stops, and the count starts again when the first of them is back in.
func _count_quiet(delta: float) -> void:
	if _ctx.combatants.enemies_of_team(team_id).is_empty():
		_idle_for = 0.0
		_hunting = false
		return
	if _ctx.is_playing():
		_idle_for += delta
	if _idle_for >= _hunt_quiet_seconds:
		_hunting = true


func _on_tagged(_victim_id: int, shooter_id: int, _position: Vector3) -> void:
	if _ctx.roster.team_of(shooter_id) == team_id:
		# Got one. The hunt is over until things go quiet again.
		_idle_for = 0.0
		_hunting = false


func _shift(from: BotRoleDef.Kind, to: BotRoleDef.Kind, count: int) -> void:
	var ids: Array[int] = []
	ids.assign(_kinds.keys())
	ids.sort()
	var left: int = count
	for bot_id: int in ids:
		if left > 0 and _kinds[bot_id] == from:
			_acting[bot_id] = to
			left -= 1


func _best_enemy_points() -> int:
	var best: int = 0
	for other: int in _ctx.roster.team_ids():
		if other != team_id:
			best = maxi(best, _ctx.scores.team_points(other))
	return best


static func _claim_key(pool: StringName, index: int) -> String:
	return "%s:%d" % [pool, index]
