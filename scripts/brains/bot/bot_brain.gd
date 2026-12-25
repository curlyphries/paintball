class_name BotBrain
extends Brain
## A computer player. Senses, picks a state, and lets that state write the intent.
## The thinking is in the files beside this one: perception, states, roles, aim.

## A state may hand straight on to another, but not for ever in one frame.
const MAX_SWITCHES_PER_FRAME := 4
## However long its leash, a bot won't cross the map for a noise or a callout.
const MAX_RESPOND_RANGE := 20.0

var _ctx: MatchContext
var _profile: BotProfile
var _role_def: BotRoleDef
var _bb: BotBlackboard
var _perception: BotPerception
var _states: Dictionary[StringName, BotState] = {}
var _state: BotState
var _state_key: StringName = BotState.HOLD
var _acting_kind: BotRoleDef.Kind = BotRoleDef.Kind.ROAMER
var _weapon_chosen: bool = false
var _hunting: bool = false


func configure(ctx: MatchContext, profile: BotProfile, role: BotRoleDef) -> void:
	_ctx = ctx
	_profile = profile
	_role_def = role


func attach(p_body: Combatant) -> void:
	super.attach(p_body)
	body.weapon_mount.fire_interval_mult = _profile.fire_interval_mult
	_bb = BotBlackboard.new()
	_bb.setup(_ctx, body, _profile, _role_def)
	_bb.coordinator.register(body.id, _role_def.kind)
	_perception = BotPerception.new()
	_perception.setup(body, _ctx, _profile, _bb.coordinator, _bb.reaction, _bb.percept)
	_take_job(_role_def.kind, false)
	_states = BotState.create_all(_bb)
	_state_key = BotState.HOLD
	_state = _states[_state_key]
	_state.enter()


func detach() -> void:
	if _perception != null:
		_perception.teardown()
	if _bb != null:
		_bb.coordinator.unregister(body.id)
	super.detach()


func think(delta: float, intent: CombatantIntent) -> void:
	if _bb == null:
		return
	_bb.now += delta
	intent.stop()
	intent.crouch = false
	_bb.coordinator.advance(delta, Engine.get_physics_frames())
	_bb.motion.begin_frame()
	_bb.aim.begin_frame()
	if _ctx.is_playing():
		if body.status == Combatant.Status.IN_PLAY:
			_refresh_role()
			_perception.tick(delta)
		_run_state(delta)
	else:
		# Between rounds and once the match is over there is nothing to do: stand
		# still, look at nothing (no rays) and let the marker drop.
		_bb.aim.relax(delta)
	var on_path: bool = _bb.motion.is_following_path()
	_bb.motion.end_frame()
	_bb.aim.end_frame()
	_bb.footing.guard(intent, delta, on_path)
	_choose_weapon(intent)


func on_status_changed(status: Combatant.Status) -> void:
	if _bb == null:
		return
	match status:
		Combatant.Status.OUT:
			_perception.reset()
			_bb.role.release(_bb)
			_switch_to(BotState.OUT)
		Combatant.Status.HOLD:
			_bb.coordinator.on_round_started()
			_perception.reset()
			_bb.role.release(_bb)
			_switch_to(BotState.HOLD)
		Combatant.Status.IN_PLAY:
			_enter_play()


## The body was put somewhere new, so any trip it was on is over.
func on_placed(_yaw: float) -> void:
	if _bb != null:
		_bb.motion.release()


## What the debug overlay shows above this bot.
func debug_role() -> String:
	return "" if _bb == null else _bb.role.label()


func debug_state() -> StringName:
	if _ctx != null and _state_key != BotState.OUT and not _ctx.is_playing():
		# Nothing runs while the round is not live, whatever it was doing before.
		return BotState.HOLD
	return _state_key


## True while the bot is standing at the spot its job gave it: a post, a stop on a route.
func debug_at_post() -> bool:
	if debug_state() != BotState.OBJECTIVE:
		return false
	return (_state as BotJobState).is_waiting()


## The numbers the bot is running on right now: its current job's, which are not the
## ones it started with if the captain has moved it.
func debug_role_def() -> BotRoleDef:
	return null if _bb == null else _bb.role.def


## How far the bot will go to check a noise or a callout right now, in metres.
func debug_respond_range() -> float:
	return 0.0 if _perception == null else _perception.hearing.respond_range


func debug_target_name() -> String:
	if _bb == null or not _bb.percept.sees_target():
		return ""
	return _bb.percept.best_target.display_name


func _enter_play() -> void:
	# The body has just been put somewhere new. Start clean.
	_bb.motion.release()
	_bb.hold_ground_until = 0.0
	_bb.no_chase_until = 0.0
	if _bb.spawn_position == Vector3.ZERO or not _ctx.map.has_base(body.team_id):
		_bb.spawn_position = body.global_position
	_bb.anchor = body.global_position
	if _state_key == BotState.OUT:
		_perception.reset()
		_bb.coordinator.on_back_in_play(body.id)
		_bb.role.release(_bb)
		_switch_to(BotState.OBJECTIVE)


func _run_state(delta: float) -> void:
	for switch: int in MAX_SWITCHES_PER_FRAME:
		var next: StringName = _state.tick(delta)
		if next == BotState.STAY or next == _state_key:
			return
		_switch_to(next)


func _switch_to(key: StringName) -> void:
	if key == _state_key or not _states.has(key):
		return
	_state.exit()
	_state_key = key
	_state = _states[key]
	_state.enter()


## The captain may have moved this bot to another job, because of the score or
## because nobody has had anyone to shoot at and it is time to go looking.
func _refresh_role() -> void:
	var kind: BotRoleDef.Kind = _bb.coordinator.acting_kind(body.id, _role_def.kind)
	var hunting: bool = _bb.coordinator.is_hunting() and _bb.coordinator.hunts(kind)
	if kind == _acting_kind and hunting == _hunting:
		return
	_bb.role.release(_bb)
	_take_job(kind, hunting)


## Puts the bot on a job with that job's own numbers, not the ones it started with: a
## roamer made defender gets the defender's short leash and crouch, a defender sent
## out gets the roamer's leash and sprint. How far it answers a noise follows the leash.
func _take_job(kind: BotRoleDef.Kind, hunting: bool) -> void:
	_acting_kind = kind
	_hunting = hunting
	if hunting:
		_bb.role = HunterRole.new()
		_bb.role.setup(HunterRole.make_def(_ctx.catalog, _role_def))
	else:
		_bb.role = BotRole.create(kind, BotRole.def_for(_ctx.catalog, kind, _role_def))
	_perception.hearing.respond_range = minf(_bb.role.def.chase_distance, MAX_RESPOND_RANGE)


## Bots carry the marker their job calls for. Asked for once, when play first starts.
func _choose_weapon(intent: CombatantIntent) -> void:
	if _weapon_chosen or body.status != Combatant.Status.IN_PLAY:
		return
	_weapon_chosen = true
	intent.weapon_key = _role_def.preferred_weapon
