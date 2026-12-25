class_name OutWatch
extends RefCounted
## Decides what the local player's camera looks at while they are out. First it holds on
## whoever tagged them, so they see where it came from. Then, if nobody comes back until the
## next round, it follows a teammate who is still in play, not the player's own frozen back.

const FACE_SHOOTER_SECONDS := 0.8
const FACE_SHOOTER_PITCH := -0.08

var _ctx: MatchContext
var _body: Combatant
var _hold_left: float = 0.0
var _shooter_yaw: float = 0.0
var _watched_id: int = -1


func setup(ctx: MatchContext, body: Combatant) -> void:
	_ctx = ctx
	_body = body


func on_tagged(shooter_id: int) -> void:
	_hold_left = FACE_SHOOTER_SECONDS
	_shooter_yaw = _body.rotation.y
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	if shooter != null:
		_shooter_yaw = Navigator.yaw_toward(_body.global_position, shooter.global_position)


## Call every physics frame while the body is out.
func advance(delta: float) -> void:
	_hold_left = maxf(_hold_left - delta, 0.0)
	if not _follows_teammates():
		_set_watched(-1)
		return
	var current: Combatant = _ctx.combatants.find(_watched_id)
	if current == null or not current.is_in_play():
		cycle(1)


## True for the first moment after being tagged, while the view holds on the shooter.
func is_facing_shooter() -> bool:
	return _hold_left > 0.0


func shooter_yaw() -> float:
	return _shooter_yaw


## The body the camera should ride on: a teammate being watched, or the player's own.
func anchor() -> Combatant:
	var watched: Combatant = _ctx.combatants.find(_watched_id)
	return watched if watched != null else _body


## Moves to the next (or previous) teammate still in play.
func cycle(step: int) -> void:
	var mates: Array[Combatant] = []
	for mate: Combatant in _ctx.combatants.on_team(_body.team_id):
		if mate != _body and mate.is_in_play():
			mates.append(mate)
	if mates.is_empty():
		_set_watched(-1)
		return
	var index: int = 0
	for i: int in mates.size():
		if mates[i].id == _watched_id:
			index = posmod(i + step, mates.size())
	_set_watched(mates[index].id)


## True while the view is riding with teammates until the next round, which is when the
## step buttons move between them.
func is_riding() -> bool:
	return _follows_teammates()


func stop() -> void:
	_hold_left = 0.0
	_set_watched(-1)


func _follows_teammates() -> bool:
	return (
		_hold_left <= 0.0
		and _body.status == Combatant.Status.OUT
		and _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE
	)


func _set_watched(id: int) -> void:
	_watched_id = id
	_ctx.spectating_id = id
