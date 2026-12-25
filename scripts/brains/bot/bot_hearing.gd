class_name BotHearing
extends RefCounted
## What one bot hears: enemy shots, paint going past its head, and teammates calling
## out. It writes the "heard" and "under fire" parts of a BotPercept.

const NEAR_MISS_DISTANCE := 1.5
const NEAR_MISS_RANGE := 60.0
const UNDER_FIRE_SECONDS := 0.7
## A sound gives a rough direction, not a pin on the map: metres of error per metre away.
const HEARD_ERROR_PER_METRE := 0.12
const HEARD_ERROR_MAX := 5.0

## How far this bot will go to check a noise or a callout. The brain sets it from the role.
var respond_range: float = INF

var _body: Combatant
var _ctx: MatchContext
var _profile: BotProfile
var _coordinator: TeamCoordinator
var _percept: BotPercept
var _under_fire_left: float = 0.0
## Seconds the bot still remembers who shot at it.
var _threat_left: float = 0.0


func setup(
	body: Combatant,
	ctx: MatchContext,
	profile: BotProfile,
	coordinator: TeamCoordinator,
	percept: BotPercept
) -> void:
	_body = body
	_ctx = ctx
	_profile = profile
	_coordinator = coordinator
	_percept = percept
	_ctx.events.shot_fired.connect(_on_shot_fired)


func teardown() -> void:
	if _ctx != null and _ctx.events.shot_fired.is_connected(_on_shot_fired):
		_ctx.events.shot_fired.disconnect(_on_shot_fired)
	_body = null


func reset() -> void:
	_under_fire_left = 0.0
	_threat_left = 0.0


## Every frame: what was heard gets older and is forgotten in the end.
func tick(delta: float) -> void:
	_under_fire_left = maxf(_under_fire_left - delta, 0.0)
	_percept.under_fire = _under_fire_left > 0.0
	_threat_left = maxf(_threat_left - delta, 0.0)
	if _threat_left <= 0.0:
		_percept.threat_id = BotPercept.NOBODY
	if _percept.has_heard:
		_percept.heard_age += delta
		if _percept.heard_age > _profile.memory_seconds:
			_percept.has_heard = false


## Picks up a noise this bot was sent to check, or failing that a teammate's callout.
func listen_to_team() -> void:
	if _percept.sees_target():
		return
	var noise: Vector3 = _coordinator.intel.take_noise(_body.id)
	if noise != TeamIntel.NO_POSITION:
		_percept.set_heard(_with_bearing_error(noise))
		return
	if _percept.has_heard:
		return
	var reach: float = minf(_profile.hearing_range, respond_range)
	var callout: Vector3 = _coordinator.intel.take_callout(_body.id, _body.global_position, reach)
	if callout != TeamIntel.NO_POSITION:
		_percept.set_heard(callout)


func _on_shot_fired(
	shooter_id: int, _weapon_key: StringName, origin: Vector3, directions: PackedVector3Array
) -> void:
	if _body == null or not _body.is_in_play() or shooter_id == _body.id:
		return
	if _ctx.roster.team_of(shooter_id) == _body.team_id:
		return
	var chest: Vector3 = _body.chest_position()
	var distance: float = chest.distance_to(origin)
	if distance <= NEAR_MISS_RANGE and _passes_close(origin, directions, chest):
		_under_fire_left = UNDER_FIRE_SECONDS
		_percept.under_fire = true
		_percept.threat_position = origin
		_percept.threat_id = shooter_id
		_threat_left = _profile.memory_seconds
		_percept.set_heard(origin)
		# "Taking fire from over there" is as good as a sighting for the team.
		_coordinator.intel.report_enemy(_body.id, shooter_id, origin, _profile.callout_delay)
	elif distance <= minf(_profile.hearing_range, respond_range):
		_coordinator.intel.offer_noise(_body.id, origin, distance)


## You can't see a paintball coming, but you notice one going past your ear.
func _passes_close(origin: Vector3, directions: PackedVector3Array, chest: Vector3) -> bool:
	var to_me: Vector3 = chest - origin
	for direction: Vector3 in directions:
		var along: float = to_me.dot(direction)
		if along <= 0.0:
			continue
		if (to_me - direction * along).length() <= NEAR_MISS_DISTANCE:
			return true
	return false


func _with_bearing_error(position: Vector3) -> Vector3:
	var distance: float = _body.global_position.distance_to(position)
	var error: float = minf(distance * HEARD_ERROR_PER_METRE, HEARD_ERROR_MAX)
	var angle: float = _ctx.rng.randf_range(0.0, TAU)
	var offset: float = _ctx.rng.randf_range(0.0, error)
	return position + Vector3(cos(angle), 0.0, sin(angle)) * offset
