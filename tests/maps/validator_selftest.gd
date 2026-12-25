extends Node3D
## Proves the map tools on a tiny map built in code: NavBaker bakes it and drops
## unreachable islands, and MapValidator flags each kind of broken marker.
## Run by tools/validate_maps.sh before the real maps. Exits 1 if any check fails.

const TEAMS := 2
const WAIT_FRAMES := 600

var _region: NavigationRegion3D
var _map: Node3D
var _tdm := ModeConfig.new()
var _ffa := ModeConfig.new()
var _failed: int = 0
var _checked: int = 0


func _ready() -> void:
	_ffa.kind = ModeConfig.Kind.FREE_FOR_ALL
	_build_ground()
	await _settle()
	_expect(NavBaker.bake(_region), "NavBaker bakes a map that has no mesh yet")
	_expect(_highest_vertex() < 1.0, "the crate top is pruned as an unreachable island")
	await _wait_until(func() -> bool: return MapValidator.is_nav_ready(_map))
	_add_markers()
	await _settle()
	_expect(_codes(_tdm).has(&"spawn_sight"), "open ground between bases is spawn sniping")
	_add_wall()
	await _settle()
	NavBaker.bake(_region)
	await _wait_until(_wall_is_in_the_mesh)
	_expect(
		_errors(_tdm).is_empty(), "a sound map has no errors in a team mode: %s" % [_errors(_tdm)]
	)
	_expect(_errors(_ffa).is_empty(), "a sound map has no errors in free-for-all")
	_check_breakages()
	print(
		(
			"[selftest] %s: %d checks, %d failed"
			% ["PASS" if _failed == 0 else "FAILED", _checked, _failed]
		)
	)
	get_tree().quit(0 if _failed == 0 else 1)


func _check_breakages() -> void:
	var post: DefendPoint = _map.get_node("Post0_0") as DefendPoint
	var home: Vector3 = post.position
	post.position = Vector3(8.0, 1.5, -5.0)
	_expect(_errors(_tdm).has(&"marker_off_navmesh"), "a post on a crate top is off the mesh")
	post.position = home
	var route: Node = _map.get_node("Route1_2")
	_map.remove_child(route)
	_expect(_errors(_tdm).has(&"too_few_routes"), "two routes is one too few")
	_map.add_child(route)
	var spawn: Node = _map.get_node("Base0").get_child(0)
	_map.get_node("Base0").remove_child(spawn)
	_expect(_errors(_tdm).has(&"too_few_base_spawns"), "four base spawns is one too few")
	_map.get_node("Base0").add_child(spawn)
	var free: Node = _map.get_node("Free7")
	free.remove_from_group(MapValidator.FREE_SPAWN_GROUP)
	_expect(_errors(_ffa).has(&"too_few_free_spawns"), "seven free spawns is one too few")
	free.add_to_group(MapValidator.FREE_SPAWN_GROUP)
	_expect(_errors(_tdm).is_empty(), "the map is sound again once everything is put back")


## A 40 x 20 m slab with one crate on it.
func _build_ground() -> void:
	_map = Node3D.new()
	_map.name = "TestMap"
	add_child(_map)
	_region = NavigationRegion3D.new()
	_map.add_child(_region)
	_add_box(Vector3(0.0, -0.25, 0.0), Vector3(40.0, 0.5, 20.0))
	_add_box(Vector3(8.0, 0.75, -5.0), Vector3(3.0, 1.5, 3.0))


## A wall across the middle with a 4 m gap at one end.
func _add_wall() -> void:
	_add_box(Vector3(0.0, 1.5, -2.0), Vector3(0.5, 3.0, 16.0))


func _add_box(at: Vector3, size: Vector3) -> void:
	var shape := CSGBox3D.new()
	shape.size = size
	shape.use_collision = true
	shape.collision_layer = PhysicsLayers.WORLD
	_region.add_child(shape)
	shape.position = at


func _add_markers() -> void:
	for team_id: int in TEAMS:
		var side: float = -1.0 if team_id == 0 else 1.0
		var base := TeamBase.new()
		base.name = "Base%d" % team_id
		base.team_id = team_id
		_map.add_child(base)
		base.position = Vector3(17.0 * side, 0.1, -2.0)
		for index: int in 5:
			var spawn := Marker3D.new()
			base.add_child(spawn)
			spawn.position = Vector3(0.0, 0.0, -2.6 + 1.3 * index)
		for index: int in 4:
			var post := DefendPoint.new()
			post.name = "Post%d_%d" % [team_id, index]
			post.team_id = team_id
			_map.add_child(post)
			post.position = Vector3(10.0 * side, 0.1, -6.0 + 3.0 * index)
		for index: int in 3:
			var route := PatrolRoute.new()
			route.name = "Route%d_%d" % [team_id, index]
			route.team_id = team_id
			_map.add_child(route)
			for stop_x: float in [12.0 * side, 4.0 * side, -6.0 * side]:
				var stop := Marker3D.new()
				route.add_child(stop)
				stop.position = Vector3(stop_x, 0.1, 8.0 - 1.5 * index)
	for index: int in 8:
		var free := Marker3D.new()
		free.name = "Free%d" % index
		free.add_to_group(MapValidator.FREE_SPAWN_GROUP)
		_map.add_child(free)
		free.position = Vector3(-14.0 + 4.0 * index, 0.5, 8.5)


func _codes(mode: ModeConfig) -> Array[StringName]:
	var codes: Array[StringName] = []
	for issue: MapIssue in MapValidator.validate(_map, mode):
		codes.append(issue.code)
	return codes


func _errors(mode: ModeConfig) -> Array[StringName]:
	var codes: Array[StringName] = []
	for issue: MapIssue in MapValidator.validate(_map, mode):
		if issue.is_error():
			codes.append(issue.code)
	return codes


func _highest_vertex() -> float:
	var top: float = -INF
	for vertex: Vector3 in _region.navigation_mesh.get_vertices():
		top = maxf(top, vertex.y)
	return top


## True once the navigation map has a hole where the wall stands.
func _wall_is_in_the_mesh() -> bool:
	var under_wall := Vector3(0.0, 0.2, -2.0)
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(
		get_world_3d().navigation_map, under_wall
	)
	return closest.distance_to(under_wall) > 0.3


func _settle() -> void:
	for frame: int in 3:
		await get_tree().physics_frame


func _wait_until(done: Callable) -> void:
	var waited: int = 0
	while not done.call() and waited < WAIT_FRAMES:
		await get_tree().physics_frame
		waited += 1
	_expect(waited < WAIT_FRAMES, "navigation caught up within %d frames" % WAIT_FRAMES)


func _expect(condition: bool, what: String) -> void:
	_checked += 1
	if condition:
		return
	_failed += 1
	print("[selftest] FAIL: ", what)
