class_name OwnBodySync
extends RefCounted
## Follows the host while it runs this machine's own body. That happens when this machine
## went quiet for a while (a browser tab left in the background) and the host put a bot in
## the body. Taking the host's word here is what lets the two agree again, and agreeing is
## what makes the host hand the body back.

## Closer than this the body is left where the player has it.
const SNAP_METRES := 1.5

var _ctx: MatchContext


func setup(ctx: MatchContext) -> void:
	_ctx = ctx


## One row of the host's bots message that is about this machine's own body.
func follow_state(body: Combatant, entry: Dictionary) -> void:
	if not body.is_locally_owned:
		return
	var position: Vector3 = entry["position"]
	if body.global_position.distance_to(position) > SNAP_METRES:
		body.global_position = position
		body.velocity = Vector3.ZERO
		body.reset_physics_interpolation()
	if not _ctx.is_playing() or body.status == Combatant.Status.HOLD:
		return
	var out: bool = entry["out"]
	if out and body.is_in_play():
		# Nobody is named as the shooter: the host has already counted this tag.
		_ctx.tags.apply_tag(body.id, -1, body.chest_position())
	elif not out and body.status == Combatant.Status.OUT:
		_put_back(body, position, entry["yaw"])


## The host brought this machine's body back into play while it was running it.
func follow_back_in(body: Combatant, entry: Dictionary) -> void:
	if body.is_locally_owned and body.status == Combatant.Status.OUT:
		_put_back(body, entry["position"], entry["yaw"])


func _put_back(body: Combatant, position: Vector3, yaw: float) -> void:
	body.put_in_play(position, yaw)
	_ctx.events.combatant_back_in.emit(body.id, position)
