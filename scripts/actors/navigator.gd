class_name Navigator
extends Node
## Path-following for a Combatant. The only script that talks to NavigationAgent3D.
## It doesn't move anything. It tells the caller which way to walk.

const ARRIVE_DISTANCE := 0.8
## A spot on the floor this near the walkable mesh, across and up or down, is on it. The
## mesh stops 0.4 m short of every wall and edge, and a body's middle never gets nearer a
## wall than 0.35 m, so anywhere a body can stand on walkable floor is inside this.
const MESH_REACH := 0.25
const MESH_HEIGHT_REACH := 0.6

var _body: CharacterBody3D
var _agent: NavigationAgent3D
var _goal: Vector3 = Vector3.ZERO
var _active: bool = false
var _repath_left: float = 0.0
## Which way the path led a frame ago, flat on the ground.
var _heading: Vector3 = Vector3.ZERO
var _commit := PathCommit.new()


func bind(body: CharacterBody3D, agent: NavigationAgent3D) -> void:
	_body = body
	_agent = agent
	# Tight, so a body follows the path round corners instead of cutting them into a wall.
	_agent.path_desired_distance = 0.3
	_agent.target_desired_distance = ARRIVE_DISTANCE


func go_to(position: Vector3) -> void:
	if _active and position.distance_squared_to(_goal) < 0.25:
		return
	_goal = position
	_active = true
	_agent.target_position = position
	_commit.note_goal(position)
	_repath_left = _commit.seconds()


func stop() -> void:
	_active = false
	_heading = Vector3.ZERO
	_commit.reset()


## How many times a fresh path turned the body right round on its way. For tests and tuning.
func about_faces() -> int:
	return _commit.about_faces


func is_active() -> bool:
	return _active


func goal() -> Vector3:
	return _goal


func arrived() -> bool:
	if not _active:
		return true
	return (
		_flat_distance(_body.global_position, _goal) <= ARRIVE_DISTANCE
		or _agent.is_navigation_finished()
	)


## False when no walking path leads to the goal (it is on a ledge or island of its own).
func is_reachable() -> bool:
	if not _active:
		return true
	# Compared flat: a goal at eye height above walkable floor is still reachable.
	return _flat_distance(_agent.get_final_position(), _goal) <= ARRIVE_DISTANCE


func distance_left() -> float:
	if not _active:
		return 0.0
	return _flat_distance(_body.global_position, _goal)


## World-space unit vector toward the next corner of the path, flat on the ground.
## Zero when there is nowhere to go.
func direction(delta: float) -> Vector3:
	if not _active or arrived():
		return Vector3.ZERO
	_repath_left -= delta
	var fresh: bool = _repath_left <= 0.0
	if fresh:
		_agent.target_position = _goal
	var heading: Vector3 = _heading_to_next_corner()
	if fresh:
		# A fresh path that points back the way the body came is kept for longer, so
		# two ways round that tie can't have it walking to and fro between them.
		_repath_left = _commit.note_fresh_path(_heading, heading)
	_heading = heading
	return heading


func _heading_to_next_corner() -> Vector3:
	var next: Vector3 = _agent.get_next_path_position()
	var flat := Vector3(next.x - _body.global_position.x, 0.0, next.z - _body.global_position.z)
	if flat.length_squared() < 0.0004:
		flat = Vector3(_goal.x - _body.global_position.x, 0.0, _goal.z - _body.global_position.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO


## Writes "walk toward the goal, facing the way you walk" into an intent.
## Returns true while still travelling.
func steer(intent: CombatantIntent, delta: float, turn_speed: float = 8.0) -> bool:
	var heading: Vector3 = direction(delta)
	if heading == Vector3.ZERO:
		intent.move = Vector2.ZERO
		return false
	var wanted_yaw: float = atan2(-heading.x, -heading.z)
	intent.look_yaw = lerp_angle(intent.look_yaw, wanted_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	# Slow down while turning hard so corners are walked, not skated.
	var facing: float = cos(angle_difference(intent.look_yaw, wanted_yaw))
	intent.move = Vector2(0.0, clampf(facing, 0.25, 1.0))
	return true


## True if a spot on the floor is on the walkable mesh, where paths can start and end.
## False for the top of a crate or a planting bed: floor to stand on, but no way to
## walk on from it. A world with no mesh at all has nothing to be off, so it says true.
static func is_on_mesh(world: World3D, floor_spot: Vector3) -> bool:
	return distance_off_mesh(world, floor_spot) <= MESH_REACH


## How far a spot on the floor is from the walkable mesh, in metres. Zero on it, and
## zero in a world with no mesh at all. Measured flat when the mesh is at the spot's
## own height, and through the air when it is a floor above or below.
static func distance_off_mesh(world: World3D, floor_spot: Vector3) -> float:
	var nav_map: RID = world.navigation_map
	if NavigationServer3D.map_get_iteration_id(nav_map) == 0 or not _has_mesh(nav_map):
		return 0.0
	var nearest: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, floor_spot)
	if absf(nearest.y - floor_spot.y) <= MESH_HEIGHT_REACH:
		return _flat_distance(nearest, floor_spot)
	return nearest.distance_to(floor_spot)


static func _has_mesh(nav_map: RID) -> bool:
	for region: RID in NavigationServer3D.map_get_regions(nav_map):
		if NavigationServer3D.region_get_bounds(region).has_surface():
			return true
	return false


static func yaw_toward(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
