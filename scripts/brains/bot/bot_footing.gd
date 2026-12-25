class_name BotFooting
extends RefCounted
## Stops a bot walking off the edge of the world, or off the walkable mesh. Stepping
## down onto floor below is fine, like hopping off a crate. Stepping out into nothing is
## not: there is no way back. Nor is sidestepping into the gap between a boulder and a
## wall, where a body can lock solid: the mesh keeps clear of gaps like that, so a bot
## that stays on it does too.

const NO_FLOOR := Vector3.INF
const CHECK_SECONDS := 0.1
## How far ahead of its feet the bot looks for floor, in metres.
const LOOK_AHEAD := 1.4
## Floor further down than this doesn't count.
const MAX_DROP := 8.0
const PROBE_HEIGHT := 0.6
## A jump is checked for floor every this many metres, about a body's width, from the
## bot's feet to a step past where it would come down.
const JUMP_PROBE_STEP := 0.7
## Anything solid at this height stops a jump: it is higher than a jump lifts the feet.
const WALL_PROBE_HEIGHT := 1.2
## How far ahead of its feet the bot looks for walkable mesh, in metres. Shorter than
## the look for floor: the mesh stops 0.4 m short of every wall, and a bot has to be
## able to walk right along that edge.
const MESH_LOOK_AHEAD := 0.6
## A step a bot makes by hand (a sidestep, a dodge, backing off) may end this far off
## the mesh and no further, in metres. Tight on purpose: in the narrow end of a gap a
## body fits a long way past where the mesh stops.
const STEP_MESH_REACH := 0.1
## A bot following a path gets more room. A path runs right along the edge of the
## mesh round every corner, and a bot weaving along it leans over that edge all the time.
const PATH_MESH_REACH := 0.25
## A jump may come down a little short or long, so the mesh is checked this far either
## side of where it should land, in metres.
const LANDING_SLACK := 0.5
## A wall stops a body this far short of it: the body's own half width, in metres.
const BODY_RADIUS := 0.35
## A jump from a standstill carries about this share of the distance of one at a run.
const SHORT_JUMP_SHARE := 0.6

var _body: Combatant
var _timer: float = 0.0
var _blocked: bool = false
var _blocked_direction: Vector3 = Vector3.ZERO
var _blocked_on_path: bool = false


func setup(body: Combatant) -> void:
	_body = body


## Call last, once the intent is written. Cancels a step that would go off the edge.
## It keeps working in the air, so a bot that is already off the ground stops pushing
## out over nothing. on_path says the bot is walking a path this frame, not moving by hand.
func guard(intent: CombatantIntent, delta: float, on_path: bool = false) -> void:
	if intent.move.length_squared() < 0.01:
		_blocked = false
		return
	var direction: Vector3 = heading_of(intent)
	_timer -= delta
	if _timer <= 0.0 or direction.dot(_blocked_direction) < 0.5 or on_path != _blocked_on_path:
		_timer = CHECK_SECONDS
		var reach: float = PATH_MESH_REACH if on_path else STEP_MESH_REACH
		_blocked = not has_floor_ahead(direction) or steps_off_mesh(direction, reach)
		_blocked_direction = direction
		_blocked_on_path = on_path
	if _blocked:
		intent.move = Vector2.ZERO
		intent.sprint = false


## True if there is something to stand on a step ahead in a flat direction.
func has_floor_ahead(direction: Vector3) -> bool:
	return _has_floor_under(_body.global_position + direction * LOOK_AHEAD)


## True if a step in a flat direction would end more than reach off the walkable mesh.
## A bot that is off the mesh already (it hopped onto a crate, or was put somewhere
## odd) may still step toward it, so it can get back on, but never further from it.
func steps_off_mesh(direction: Vector3, reach: float = STEP_MESH_REACH) -> bool:
	var world: World3D = _body.get_world_3d()
	var here: Vector3 = _floor_under(_body.global_position)
	var ahead: Vector3 = _floor_under(_body.global_position + direction * MESH_LOOK_AHEAD)
	if here == NO_FLOOR or ahead == NO_FLOOR:
		# Nothing to stand on there at all: has_floor_ahead deals with that.
		return false
	var gap_ahead: float = Navigator.distance_off_mesh(world, ahead)
	if gap_ahead <= reach:
		return false
	return gap_ahead >= Navigator.distance_off_mesh(world, here)


## True if a jump in a flat direction has floor under all of it and comes down on the
## walkable mesh. A jump carries a body much further than the one step has_floor_ahead
## looks, and can't be cancelled half way. Floor is not enough: the top of a planting
## bed or a crate is floor, and a bot that lands there has no path to anywhere.
func can_jump_toward(direction: Vector3) -> bool:
	# A wall in the way stops the jump short, so only the ground this side of it matters.
	var reach: float = _clear_run(direction, jump_reach() + LOOK_AHEAD)
	var distance: float = JUMP_PROBE_STEP
	while distance < reach + JUMP_PROBE_STEP:
		if not _has_floor_under(_body.global_position + direction * minf(distance, reach)):
			return false
		distance += JUMP_PROBE_STEP
	return lands_on_mesh(direction)


## True if a jump in a flat direction stays over the walkable mesh. A body standing on
## the mesh must have mesh under the whole jump, because a jump from a standstill comes
## down shorter than one at a run. A body that is off the mesh already (up on a crate)
## only needs mesh where it comes down, so it can hop back onto the floor. A wall in
## the way moves the landing to just this side of the wall.
func lands_on_mesh(direction: Vector3) -> bool:
	var world: World3D = _body.get_world_3d()
	var here: Vector3 = _body.global_position
	var landing: float = jump_reach()
	var wall: float = _clear_run(direction, landing + LANDING_SLACK + BODY_RADIUS) - BODY_RADIUS
	var last: float = clampf(landing + LANDING_SLACK, 0.0, maxf(wall, 0.0))
	var first: float = JUMP_PROBE_STEP
	var under: Vector3 = _floor_under(here)
	if under == NO_FLOOR or not Navigator.is_on_mesh(world, under):
		first = landing * SHORT_JUMP_SHARE
	var along: float = minf(first, last)
	while true:
		var floor_spot: Vector3 = _floor_under(here + direction * along)
		if floor_spot == NO_FLOOR or not Navigator.is_on_mesh(world, floor_spot):
			return false
		if along >= last:
			return true
		along = minf(along + JUMP_PROBE_STEP * 0.5, last)
	return true


## How far a jump from flat ground carries the body at the speed it is going, in metres.
func jump_reach() -> float:
	var mover: Mover = _body.mover
	var air_seconds: float = 2.0 * Mover.JUMP_VELOCITY / Mover.GRAVITY
	return maxf(mover.current_speed(), mover.horizontal_speed()) * air_seconds


## A flat direction for a world yaw, the way Navigator.yaw_toward measures it.
static func direction_for(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## How far the body could travel in a flat direction before something too tall to
## jump stops it, up to limit.
func _clear_run(direction: Vector3, limit: float) -> float:
	var from: Vector3 = _body.global_position + Vector3.UP * WALL_PROBE_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(
		from, from + direction * limit, PhysicsLayers.WORLD
	)
	var hit: Dictionary = _body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return limit
	var where: Vector3 = hit["position"]
	return from.distance_to(where)


func _has_floor_under(spot: Vector3) -> bool:
	return _floor_under(spot) != NO_FLOOR


## The floor straight below a spot, or NO_FLOOR if there is none within MAX_DROP.
func _floor_under(spot: Vector3) -> Vector3:
	var from: Vector3 = spot + Vector3.UP * PROBE_HEIGHT
	var to: Vector3 = from + Vector3.DOWN * (MAX_DROP + PROBE_HEIGHT)
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	var hit: Dictionary = _body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return NO_FLOOR
	var where: Vector3 = hit["position"]
	return where


## Which way the intent would carry the body, flat on the ground.
static func heading_of(intent: CombatantIntent) -> Vector3:
	var yaw: float = intent.look_yaw
	var forward: Vector3 = direction_for(yaw)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return (right * intent.move.x + forward * intent.move.y).normalized()
