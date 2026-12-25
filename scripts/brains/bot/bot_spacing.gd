class_name BotSpacing
extends RefCounted
## Keeps teammates from walking inside each other. Bodies pass through each other, so
## bots on the same path would stack up into one. A small sideways push keeps them apart.

const DISTANCE := 0.9
const PUSH := 0.35
const CHECK_SECONDS := 0.2

var _body: Combatant
var _ctx: MatchContext
var _nudge: float = 0.0
var _check_left: float = 0.0


func setup(body: Combatant, ctx: MatchContext) -> void:
	_body = body
	_ctx = ctx


## How far to lean right (or left, if negative) this frame, to add to the intent's move.x.
func nudge(delta: float) -> float:
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_SECONDS
		_nudge = _find_nudge()
	return _nudge


func _find_nudge() -> float:
	var here: Vector3 = _body.global_position
	var right: Vector3 = _body.global_transform.basis.x
	for mate: Combatant in _ctx.combatants.on_team(_body.team_id):
		if mate == _body or not mate.is_in_play():
			continue
		var apart := Vector3(here.x - mate.global_position.x, 0.0, here.z - mate.global_position.z)
		if apart.length() > DISTANCE:
			continue
		var side: float = apart.dot(right)
		if absf(side) < 0.05:
			side = 1.0 if _body.id > mate.id else -1.0
		return signf(side) * PUSH
	return 0.0
