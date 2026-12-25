class_name MapContract
extends RefCounted
## Everything a match needs to know about a map: bases, posts, routes, spawns.
## Built once from the loaded map. If a map has no team markers yet, bases are
## worked out from its plain spawn points so it is still playable.

const FREE_SPAWN_GROUP := "spawn_point"
const DERIVED_BASE_RADIUS := 4.0

var _base_centers: Dictionary[int, Vector3] = {}
var _base_radius: Dictionary[int, float] = {}
var _base_spawns: Dictionary[int, Array] = {}
var _defend_points: Dictionary[int, Array] = {}
var _routes: Dictionary[int, Array] = {}
var _free_spawns: Array[Vector3] = []
var _derived: bool = false


static func from_map(map_root: Node, team_count: int) -> MapContract:
	var contract := MapContract.new()
	contract._collect(map_root)
	if contract._base_centers.size() < team_count:
		# Hand-placed bases are kept. Only the missing ones are guessed.
		contract._derive_bases(team_count)
	return contract


## True if the bases were guessed from spawn points instead of placed by hand.
func is_derived() -> bool:
	return _derived


func has_base(team_id: int) -> bool:
	return _base_centers.has(team_id)


func base_position(team_id: int) -> Vector3:
	return _base_centers.get(team_id, Vector3.ZERO)


func base_radius(team_id: int) -> float:
	return _base_radius.get(team_id, DERIVED_BASE_RADIUS)


func is_in_base(team_id: int, position: Vector3) -> bool:
	if not _base_centers.has(team_id):
		return false
	var center: Vector3 = _base_centers[team_id]
	return Vector2(position.x - center.x, position.z - center.z).length() <= base_radius(team_id)


func base_spawns(team_id: int) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if _base_spawns.has(team_id):
		result.assign(_base_spawns[team_id])
	return result


func defend_points(team_id: int) -> Array[DefendPoint]:
	var result: Array[DefendPoint] = []
	if _defend_points.has(team_id):
		result.assign(_defend_points[team_id])
	return result


func patrol_routes(team_id: int) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	if _routes.has(team_id):
		result.assign(_routes[team_id])
	return result


func free_spawns() -> Array[Vector3]:
	return _free_spawns.duplicate()


## The enemy base nearest to a team, used when a bot has nothing better to do.
func enemy_base_position(team_id: int) -> Vector3:
	for other: int in _base_centers:
		if other != team_id:
			return _base_centers[other]
	return base_position(team_id)


## The team ids that have a base, lowest first.
func base_team_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_base_centers.keys())
	ids.sort()
	return ids


func base_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for team_id: int in base_team_ids():
		result.append(_base_centers[team_id])
	return result


## The middle of the map: halfway between the bases, or the middle of the spawn points.
func middle() -> Vector3:
	var points: Array[Vector3] = base_positions()
	if points.is_empty():
		points = _free_spawns
	if points.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for point: Vector3 in points:
		sum += point
	return sum / float(points.size())


func _collect(node: Node) -> void:
	if node is TeamBase:
		var base := node as TeamBase
		_base_centers[base.team_id] = base.global_position
		_base_radius[base.team_id] = base.radius
		_base_spawns[base.team_id] = base.spawn_transforms()
	elif node is DefendPoint:
		var point := node as DefendPoint
		if not _defend_points.has(point.team_id):
			_defend_points[point.team_id] = []
		_defend_points[point.team_id].append(point)
	elif node is PatrolRoute:
		var route := node as PatrolRoute
		var stops := PackedVector3Array(route.stops())
		if stops.size() >= 2:
			if not _routes.has(route.team_id):
				_routes[route.team_id] = []
			_routes[route.team_id].append(stops)
	elif node is Node3D and node.is_in_group(FREE_SPAWN_GROUP):
		_free_spawns.append((node as Node3D).global_position)
	for child: Node in node.get_children():
		_collect(child)


## Splits the plain spawn points into one cluster per team along the map's long axis.
func _derive_bases(team_count: int) -> void:
	_derived = true
	if _free_spawns.is_empty() or team_count <= 0:
		return
	var min_corner: Vector3 = _free_spawns[0]
	var max_corner: Vector3 = _free_spawns[0]
	for spawn: Vector3 in _free_spawns:
		min_corner = min_corner.min(spawn)
		max_corner = max_corner.max(spawn)
	var span: Vector3 = max_corner - min_corner
	var use_x: bool = span.x >= span.z
	var sorted: Array[Vector3] = _free_spawns.duplicate()
	sorted.sort_custom(
		func(a: Vector3, b: Vector3) -> bool: return (a.x < b.x) if use_x else (a.z < b.z)
	)
	@warning_ignore("integer_division")
	var per_team: int = maxi(sorted.size() / team_count, 1)
	for team_id: int in team_count:
		if _base_centers.has(team_id):
			continue
		# Take spawns from each end so the bases sit as far apart as the map allows.
		var from_end: bool = team_id % 2 == 1
		var picks: Array[Vector3] = []
		for i: int in per_team:
			var index: int = (sorted.size() - 1 - i) if from_end else i
			picks.append(sorted[clampi(index, 0, sorted.size() - 1)])
		var center := Vector3.ZERO
		for pick: Vector3 in picks:
			center += pick
		center /= float(picks.size())
		var toward_middle: float = Navigator.yaw_toward(center, (min_corner + max_corner) * 0.5)
		var spawns: Array[Transform3D] = []
		for pick: Vector3 in picks:
			spawns.append(Transform3D(Basis(Vector3.UP, toward_middle), pick))
		_base_centers[team_id] = center
		_base_radius[team_id] = DERIVED_BASE_RADIUS
		_base_spawns[team_id] = spawns
