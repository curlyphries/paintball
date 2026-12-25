class_name ShotGate
extends RefCounted
## Decides whether a shot another machine reports is flown here. A marker can't fire
## from where its body isn't, faster than it fires, or more paintballs than it holds.

## Metres between the claimed origin and where the shooter's eyes are drawn here.
const ORIGIN_SLACK := 3.0
## A shooter may be this much quicker than the marker's own rate, because the two
## machines' clocks and the trip between them are never quite even.
const RATE_SLACK := 0.8
## Shots that arrive in a clump after a hiccup on the line are let through, up to this
## many seconds' worth of fire. Past that the clump is somebody flooding.
const BURST_SECONDS := 0.5

## Why the last refused shot was refused. For the tests.
var last_refusal: String = ""

## Shooter id to the earliest time its next shot is due, in seconds.
var _next_due: Dictionary[int, float] = {}


## True if the shot may be flown. now is in seconds and only ever compared with itself.
func allows(
	shooter: Combatant, def: WeaponDef, origin: Vector3, pellet_count: int, now: float
) -> bool:
	if not shooter.is_in_play():
		return _refuse("the shooter is not in play")
	if pellet_count != def.pellets:
		return _refuse("%d paintballs from a marker that fires %d" % [pellet_count, def.pellets])
	if origin.distance_to(shooter.eye_position()) > ORIGIN_SLACK:
		return _refuse("fired from somewhere the shooter isn't")
	var due: float = _next_due.get(shooter.id, 0.0)
	if due - now > BURST_SECONDS:
		return _refuse("faster than the marker fires")
	_next_due[shooter.id] = maxf(due, now) + def.fire_interval * RATE_SLACK
	return true


func _refuse(why: String) -> bool:
	last_refusal = why
	return false
