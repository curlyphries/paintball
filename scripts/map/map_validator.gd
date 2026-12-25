class_name MapValidator
extends RefCounted
## Checks that a loaded map has what a mode needs and that bots can use it.
## The map must be in the scene tree with its navigation map synced: wait until
## is_nav_ready() is true (it takes a few physics frames after the map is added),
## then call validate() from a physics frame, because it casts rays.

const FREE_SPAWN_GROUP := "spawn_point"
const MIN_BASE_SPAWNS := 5
const MIN_DEFEND_POINTS := 4
const MIN_ROUTES := 3
const MIN_ROUTE_STOPS := 3
const MIN_FREE_SPAWNS := 8
const MIN_SPAWN_SPACING := 1.2
## How far a marker may sit from the walkable mesh, flat and in height.
const ON_MESH_FLAT := 0.75
const ON_MESH_HEIGHT := 1.0
const EYE_HEIGHT := 1.6
## People coming back in at their base shouldn't be watched from across the map.
const EXPOSURE_DISTANCE := 15.0
const EXPOSURE_STEP := 2.0
const EXPOSURE_LIMIT := 0.05

var _nav_map: RID
var _region: NavigationRegion3D
var _space: PhysicsDirectSpaceState3D
var _issues: Array[MapIssue] = []
var _bases: Dictionary[int, TeamBase] = {}
var _defend_points: Dictionary[int, Array] = {}
var _routes: Dictionary[int, Array] = {}
var _free_spawns: Array[Node3D] = []


## Every problem found for this mode. An empty list, or warnings only, means playable.
static func validate(map_root: Node, mode: ModeConfig) -> Array[MapIssue]:
	var run := MapValidator.new()
	run._check(map_root, mode)
	return run._issues


## The first NavigationRegion3D under a map, or null.
static func find_region(map_root: Node) -> NavigationRegion3D:
	if map_root is NavigationRegion3D:
		return map_root as NavigationRegion3D
	for child: Node in map_root.get_children():
		var found: NavigationRegion3D = find_region(child)
		if found != null:
			return found
	return null


## True once the navigation server answers questions about this map's walkable mesh.
static func is_nav_ready(map_root: Node) -> bool:
	var region: NavigationRegion3D = find_region(map_root)
	if region == null or region.navigation_mesh == null or not region.is_inside_tree():
		return false
	var vertices: PackedVector3Array = region.navigation_mesh.get_vertices()
	if vertices.is_empty() or region.navigation_mesh.get_polygon_count() == 0:
		return false
	# An empty map answers with the origin, so ask about the corner furthest from it.
	var probe: Vector3 = region.global_transform * vertices[0]
	for vertex: Vector3 in vertices:
		var world: Vector3 = region.global_transform * vertex
		if world.length_squared() > probe.length_squared():
			probe = world
	var nav_map: RID = region.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return false
	return NavigationServer3D.map_get_closest_point(nav_map, probe).distance_to(probe) < 0.5


func _check(map_root: Node, mode: ModeConfig) -> void:
	if not (map_root is Node3D) or not map_root.is_inside_tree():
		_error(&"not_in_tree", "The map must be a Node3D in the scene tree before it is checked")
		return
	var region: NavigationRegion3D = find_region(map_root)
	if (
		region == null
		or region.navigation_mesh == null
		or region.navigation_mesh.get_polygon_count() == 0
	):
		_error(&"no_navmesh", "The map has no baked walkable mesh (run tools/bake_navmesh.sh)")
		return
	if not is_nav_ready(map_root):
		_error(&"nav_not_synced", "The navigation map hasn't caught up with this map yet")
		return
	_region = region
	_nav_map = region.get_navigation_map()
	_space = (map_root as Node3D).get_world_3d().direct_space_state
	_collect(map_root)
	if mode.is_team_mode():
		_check_team_mode(mode)
	else:
		_check_free_for_all()


func _collect(node: Node) -> void:
	if node is TeamBase:
		var base := node as TeamBase
		if _bases.has(base.team_id):
			_error(
				&"duplicate_base",
				"Team %d has more than one TeamBase" % base.team_id,
				base.global_position
			)
		_bases[base.team_id] = base
	elif node is DefendPoint:
		var point := node as DefendPoint
		if not _defend_points.has(point.team_id):
			_defend_points[point.team_id] = []
		_defend_points[point.team_id].append(point)
	elif node is PatrolRoute:
		var route := node as PatrolRoute
		if not _routes.has(route.team_id):
			_routes[route.team_id] = []
		_routes[route.team_id].append(route)
	elif node is Node3D and node.is_in_group(FREE_SPAWN_GROUP):
		_free_spawns.append(node as Node3D)
	for child: Node in node.get_children():
		_collect(child)


func _check_team_mode(mode: ModeConfig) -> void:
	for team_id: int in mode.team_count:
		if not _bases.has(team_id):
			_error(&"missing_base", "Team %d has no TeamBase" % team_id)
			continue
		_check_base(team_id, maxi(MIN_BASE_SPAWNS, mode.team_size))
		_check_spawn_exposure(team_id)
		_check_posts(team_id)
		_check_routes(team_id)
	for team_id: int in mode.team_count:
		for other_id: int in mode.team_count:
			if team_id == other_id or not _bases.has(team_id) or not _bases.has(other_id):
				continue
			if not _reachable(_bases[team_id].global_position, _bases[other_id].global_position):
				_error(
					&"base_cut_off",
					"Team %d's base can't walk to team %d's base" % [team_id, other_id],
					_bases[team_id].global_position
				)
			if team_id < other_id:
				_check_spawn_sight(team_id, other_id)


func _check_base(team_id: int, wanted_spawns: int) -> void:
	var base: TeamBase = _bases[team_id]
	var label: String = "Team %d base" % team_id
	_check_on_mesh(base.global_position, label)
	var spawns: Array[Vector3] = []
	for child: Node in base.get_children():
		if child is Marker3D:
			spawns.append((child as Marker3D).global_position)
	if spawns.size() < wanted_spawns:
		_error(
			&"too_few_base_spawns",
			"%s has %d spawn points, needs %d" % [label, spawns.size(), wanted_spawns],
			base.global_position
		)
	for index: int in spawns.size():
		var spawn: Vector3 = spawns[index]
		var spawn_label: String = "%s spawn %d" % [label, index + 1]
		if not base.contains(spawn):
			_error(&"spawn_outside_base", "%s is outside the base radius" % spawn_label, spawn)
		if _check_on_mesh(spawn, spawn_label) and not _reachable(base.global_position, spawn):
			_error(
				&"marker_unreachable",
				"%s can't be walked to from the base centre" % spawn_label,
				spawn
			)
		for earlier: int in index:
			if spawn.distance_to(spawns[earlier]) < MIN_SPAWN_SPACING - 0.01:
				_error(
					&"spawns_too_close",
					(
						"%s is under %.1f m from spawn %d"
						% [spawn_label, MIN_SPAWN_SPACING, earlier + 1]
					),
					spawn
				)


func _check_posts(team_id: int) -> void:
	var posts: Array = _defend_points.get(team_id, [])
	if posts.size() < MIN_DEFEND_POINTS:
		_error(
			&"too_few_defend_points",
			"Team %d has %d defend points, needs %d" % [team_id, posts.size(), MIN_DEFEND_POINTS]
		)
	for post: DefendPoint in posts:
		_check_marker(
			team_id, post.global_position, "Team %d defend point %s" % [team_id, post.name]
		)


func _check_routes(team_id: int) -> void:
	var routes: Array = _routes.get(team_id, [])
	if routes.size() < MIN_ROUTES:
		_error(
			&"too_few_routes",
			"Team %d has %d patrol routes, needs %d" % [team_id, routes.size(), MIN_ROUTES]
		)
	for route: PatrolRoute in routes:
		var stops: Array[Vector3] = route.stops()
		if stops.size() < MIN_ROUTE_STOPS:
			_error(
				&"route_too_short",
				(
					"Team %d route %s has %d stops, needs %d"
					% [team_id, route.name, stops.size(), MIN_ROUTE_STOPS]
				),
				route.global_position
			)
		for index: int in stops.size():
			_check_marker(
				team_id, stops[index], "Team %d route %s stop %d" % [team_id, route.name, index + 1]
			)


## A marker has to be on the mesh and walkable from its own base.
func _check_marker(team_id: int, position: Vector3, label: String) -> void:
	if not _check_on_mesh(position, label):
		return
	if _bases.has(team_id) and not _reachable(_bases[team_id].global_position, position):
		_error(&"marker_unreachable", "%s can't be walked to from its own base" % label, position)


## Nobody should be shot the moment they come back in: no spawn sees an enemy spawn.
func _check_spawn_sight(team_id: int, other_id: int) -> void:
	for mine: Transform3D in _bases[team_id].spawn_transforms():
		for theirs: Transform3D in _bases[other_id].spawn_transforms():
			if _sees(mine.origin, theirs.origin):
				_error(
					&"spawn_sight",
					(
						"A team %d spawn can see a team %d spawn at %s"
						% [team_id, other_id, theirs.origin.snapped(Vector3.ONE * 0.1)]
					),
					mine.origin
				)


## Warns when a base's spawn points are in plain view of a big share of the far map.
func _check_spawn_exposure(team_id: int) -> void:
	var base: TeamBase = _bases[team_id]
	var seen: int = 0
	var total: int = 0
	for spot: Vector3 in _walkable_grid():
		var flat := Vector2(spot.x - base.global_position.x, spot.z - base.global_position.z)
		if flat.length() < EXPOSURE_DISTANCE:
			continue
		total += 1
		for spawn: Transform3D in base.spawn_transforms():
			if _sees(spot, spawn.origin):
				seen += 1
				break
	if total > 0 and float(seen) / float(total) > EXPOSURE_LIMIT:
		_issues.append(
			MapIssue.warning(
				&"spawn_exposed",
				(
					"Team %d's spawn points can be seen from %d%% of the map further than %d m away"
					% [team_id, roundi(100.0 * float(seen) / float(total)), int(EXPOSURE_DISTANCE)]
				),
				base.global_position
			)
		)


## Standing spots on the walkable mesh, one every EXPOSURE_STEP metres.
func _walkable_grid() -> Array[Vector3]:
	var low := Vector3.INF
	var high := -Vector3.INF
	for vertex: Vector3 in _region.navigation_mesh.get_vertices():
		var world: Vector3 = _region.global_transform * vertex
		low = low.min(world)
		high = high.max(world)
	var spots: Array[Vector3] = []
	var x: float = low.x
	while x <= high.x:
		var z: float = low.z
		while z <= high.z:
			var spot: Vector3 = NavigationServer3D.map_get_closest_point_to_segment(
				_nav_map, Vector3(x, high.y + 1.0, z), Vector3(x, low.y - 1.0, z)
			)
			if Vector2(spot.x - x, spot.z - z).length() < 0.3:
				spots.append(spot)
			z += EXPOSURE_STEP
		x += EXPOSURE_STEP
	return spots


## True if someone standing at `from` has a clear line to someone standing at `to`.
func _sees(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		from + Vector3.UP * EYE_HEIGHT, to + Vector3.UP * EYE_HEIGHT, PhysicsLayers.WORLD
	)
	return _space.intersect_ray(query).is_empty()


func _check_free_for_all() -> void:
	if _free_spawns.size() < MIN_FREE_SPAWNS:
		_error(
			&"too_few_free_spawns",
			(
				"Free-for-all needs %d spawn_point nodes, found %d"
				% [MIN_FREE_SPAWNS, _free_spawns.size()]
			)
		)
	for index: int in _free_spawns.size():
		var spawn: Vector3 = _free_spawns[index].global_position
		var label: String = "Spawn point %s" % _free_spawns[index].name
		if not _check_on_mesh(spawn, label):
			continue
		if index > 0 and not _reachable(_free_spawns[0].global_position, spawn):
			_error(
				&"marker_unreachable",
				"%s can't be walked to from %s" % [label, _free_spawns[0].name],
				spawn
			)


func _check_on_mesh(position: Vector3, label: String) -> bool:
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(_nav_map, position)
	if _close(position, closest):
		return true
	_error(&"marker_off_navmesh", "%s is not on the walkable mesh" % label, position)
	return false


func _reachable(from: Vector3, to: Vector3) -> bool:
	var path: PackedVector3Array = _full_path(from, to)
	return not path.is_empty() and _close(to, path[path.size() - 1])


## The whole path, however big the map. A plain map_get_path stops looking after 4096
## polygons and hands back a path that ends short, which reads as "can't be walked to".
func _full_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var query := NavigationPathQueryParameters3D.new()
	query.map = _nav_map
	query.start_position = from
	query.target_position = to
	query.path_search_max_polygons = 0
	var result := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	return result.path


func _close(wanted: Vector3, actual: Vector3) -> bool:
	var flat: float = Vector2(wanted.x - actual.x, wanted.z - actual.z).length()
	return flat <= ON_MESH_FLAT and absf(wanted.y - actual.y) <= ON_MESH_HEIGHT


func _error(code: StringName, text: String, where: Vector3 = Vector3.ZERO) -> void:
	_issues.append(MapIssue.error(code, text, where))
