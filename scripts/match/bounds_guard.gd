class_name BoundsGuard
extends Node
## Catches anybody who has fallen off the map and puts them back at a spawn, so one gap
## in a wall can never take a player or a bot out of the match for good.

## Lower than any map floor goes.
const FLOOR_OF_THE_WORLD := -12.0
const CHECK_SECONDS := 0.5

## How many times somebody had to be rescued. The soak test reads it.
var rescue_count: int = 0

var _ctx: MatchContext
var _since_check: float = 0.0


func setup(ctx: MatchContext) -> void:
	_ctx = ctx


func _physics_process(delta: float) -> void:
	if _ctx == null:
		return
	_since_check += delta
	if _since_check < CHECK_SECONDS:
		return
	_since_check = 0.0
	for combatant: Combatant in _ctx.combatants.all():
		if combatant.is_locally_owned and combatant.global_position.y < FLOOR_OF_THE_WORLD:
			_rescue(combatant)


func _rescue(combatant: Combatant) -> void:
	rescue_count += 1
	push_warning("BoundsGuard: %s fell off the map and was put back" % combatant.display_name)
	var spot: Transform3D = Spawner.pick_spawn(_ctx, combatant)
	var yaw: float = Spawner.facing_from(_ctx, combatant, spot.origin, spot.basis.get_euler().y)
	if combatant.status != Combatant.Status.IN_PLAY:
		# Held or out: put them on solid ground and change nothing else. Someone who was
		# out stays out until the match brings them back in.
		combatant.teleport(spot.origin, yaw)
		return
	combatant.put_in_play(spot.origin, yaw)
	_ctx.events.combatant_back_in.emit(combatant.id, spot.origin)
