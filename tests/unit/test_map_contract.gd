extends GutTest
## MapContract: reads bases, posts, routes and spawns from a map's marker nodes.

const RED := 0
const BLUE := 1
const RED_BASE := Vector3(-20.0, 0.0, 0.0)
const BLUE_BASE := Vector3(20.0, 0.0, 4.0)
const CLOSE := Vector3.ONE * 0.001

var _map: Node3D


func before_each() -> void:
	_map = Node3D.new()
	_map.name = "TestMap"
	add_child_autofree(_map)


func test_placed_bases_are_read_as_they_are() -> void:
	_add_base(RED, RED_BASE, 5.0, 3)
	_add_base(BLUE, BLUE_BASE, 7.5, 3)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_false(contract.is_derived())
	assert_true(contract.has_base(RED))
	assert_true(contract.has_base(BLUE))
	assert_almost_eq(contract.base_position(RED), RED_BASE, CLOSE)
	assert_almost_eq(contract.base_position(BLUE), BLUE_BASE, CLOSE)
	assert_eq(contract.base_radius(RED), 5.0)
	assert_eq(contract.base_radius(BLUE), 7.5)


func test_base_spawns_come_from_the_marker_children() -> void:
	_add_base(RED, RED_BASE, 5.0, 3)
	_add_base(BLUE, BLUE_BASE, 5.0, 2)
	var contract: MapContract = MapContract.from_map(_map, 2)
	var red_spawns: Array[Transform3D] = contract.base_spawns(RED)
	assert_eq(red_spawns.size(), 3)
	assert_eq(contract.base_spawns(BLUE).size(), 2)
	for index: int in red_spawns.size():
		var expected: Vector3 = RED_BASE + Vector3(0.0, 0.0, float(index))
		assert_almost_eq(red_spawns[index].origin, expected, CLOSE)


func test_a_base_with_no_markers_spawns_at_its_centre() -> void:
	_add_base(RED, RED_BASE, 5.0, 0)
	_add_base(BLUE, BLUE_BASE, 5.0, 0)
	var contract: MapContract = MapContract.from_map(_map, 2)
	var spawns: Array[Transform3D] = contract.base_spawns(RED)
	assert_eq(spawns.size(), 1)
	assert_almost_eq(spawns[0].origin, RED_BASE, CLOSE)


func test_is_in_base_measures_flat_distance() -> void:
	_add_base(RED, RED_BASE, 5.0, 1)
	_add_base(BLUE, BLUE_BASE, 5.0, 1)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_true(contract.is_in_base(RED, RED_BASE + Vector3(4.9, 0.0, 0.0)))
	assert_true(contract.is_in_base(RED, RED_BASE + Vector3(0.0, 30.0, 3.0)), "height is ignored")
	assert_false(contract.is_in_base(RED, RED_BASE + Vector3(5.5, 0.0, 0.0)))
	assert_false(contract.is_in_base(RED, BLUE_BASE))
	assert_true(contract.is_in_base(BLUE, BLUE_BASE))


func test_enemy_base_is_the_other_teams() -> void:
	_add_base(RED, RED_BASE, 5.0, 1)
	_add_base(BLUE, BLUE_BASE, 5.0, 1)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_almost_eq(contract.enemy_base_position(RED), BLUE_BASE, CLOSE)
	assert_almost_eq(contract.enemy_base_position(BLUE), RED_BASE, CLOSE)


func test_a_team_with_no_base_gets_safe_answers() -> void:
	_add_base(RED, RED_BASE, 5.0, 1)
	_add_base(BLUE, BLUE_BASE, 5.0, 1)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_false(contract.has_base(9))
	assert_eq(contract.base_position(9), Vector3.ZERO)
	assert_false(contract.is_in_base(9, Vector3.ZERO))
	assert_eq(contract.base_spawns(9).size(), 0)
	assert_eq(contract.defend_points(9).size(), 0)
	assert_eq(contract.patrol_routes(9).size(), 0)


func test_defend_points_are_grouped_by_team() -> void:
	_add_both_bases()
	_add_defend_point(RED, Vector3(-15.0, 0.0, 2.0), false)
	var tower: DefendPoint = _add_defend_point(RED, Vector3(-12.0, 3.0, -2.0), true)
	_add_defend_point(BLUE, Vector3(15.0, 0.0, 2.0), false)
	var contract: MapContract = MapContract.from_map(_map, 2)
	var red_points: Array[DefendPoint] = contract.defend_points(RED)
	assert_eq(red_points.size(), 2)
	assert_eq(contract.defend_points(BLUE).size(), 1)
	assert_has(red_points, tower)
	assert_true(tower.high_ground)
	assert_almost_eq(tower.global_position, Vector3(-12.0, 3.0, -2.0), CLOSE)


func test_defend_point_faces_the_way_it_was_turned() -> void:
	_add_both_bases()
	var point: DefendPoint = _add_defend_point(RED, Vector3.ZERO, false)
	point.rotation.y = 1.25
	assert_almost_eq(point.facing_yaw(), 1.25, 0.001)


func test_patrol_route_keeps_its_stops_in_tree_order() -> void:
	_add_both_bases()
	var stops: Array[Vector3] = [
		Vector3(1, 0, 1), Vector3(9, 0, 1), Vector3(9, 0, 9), Vector3(1, 0, 9)
	]
	_add_route(BLUE, stops)
	var contract: MapContract = MapContract.from_map(_map, 2)
	var routes: Array[PackedVector3Array] = contract.patrol_routes(BLUE)
	assert_eq(routes.size(), 1)
	assert_eq(routes[0].size(), 4)
	for index: int in stops.size():
		assert_almost_eq(routes[0][index], stops[index], CLOSE)
	assert_eq(contract.patrol_routes(RED).size(), 0)


func test_a_route_with_one_stop_is_left_out() -> void:
	_add_both_bases()
	var one_stop: Array[Vector3] = [Vector3(1, 0, 1)]
	_add_route(RED, one_stop)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_eq(contract.patrol_routes(RED).size(), 0)


func test_markers_nested_deep_in_the_map_are_found() -> void:
	var folder := Node3D.new()
	folder.position = Vector3(0.0, 0.0, 10.0)
	_map.add_child(folder)
	var base := TeamBase.new()
	base.team_id = RED
	base.position = Vector3(-5.0, 0.0, 0.0)
	folder.add_child(base)
	_add_base(BLUE, BLUE_BASE, 5.0, 1)
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_almost_eq(contract.base_position(RED), Vector3(-5.0, 0.0, 10.0), CLOSE)


func test_free_spawns_are_the_nodes_in_the_spawn_point_group() -> void:
	_add_both_bases()
	_add_free_spawn(Vector3(3.0, 1.0, 3.0))
	_add_free_spawn(Vector3(-3.0, 1.0, -3.0))
	var not_a_spawn := Node3D.new()
	_map.add_child(not_a_spawn)
	var contract: MapContract = MapContract.from_map(_map, 2)
	var spawns: Array[Vector3] = contract.free_spawns()
	assert_eq(spawns.size(), 2)
	assert_almost_eq(spawns[0], Vector3(3.0, 1.0, 3.0), CLOSE)
	assert_false(contract.is_derived(), "placed bases win even when plain spawns exist")


func test_bases_are_derived_from_plain_spawns_when_none_are_placed() -> void:
	_add_two_spawn_clusters(Vector3(-20.0, 1.0, 0.0), Vector3(20.0, 1.0, 0.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_true(contract.is_derived())
	assert_true(contract.has_base(RED))
	assert_true(contract.has_base(BLUE))
	assert_eq(contract.free_spawns().size(), 8)


func test_derived_bases_sit_at_opposite_ends() -> void:
	_add_two_spawn_clusters(Vector3(-20.0, 1.0, 0.0), Vector3(20.0, 1.0, 0.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	var red: Vector3 = contract.base_position(RED)
	var blue: Vector3 = contract.base_position(BLUE)
	assert_almost_eq(red.x, -20.0, 1.5)
	assert_almost_eq(blue.x, 20.0, 1.5)
	assert_gt(red.distance_to(blue), 35.0)
	assert_eq(contract.base_radius(RED), MapContract.DERIVED_BASE_RADIUS)
	assert_almost_eq(contract.enemy_base_position(RED), blue, CLOSE)


func test_derived_bases_split_the_spawns_between_the_teams() -> void:
	_add_two_spawn_clusters(Vector3(-20.0, 1.0, 0.0), Vector3(20.0, 1.0, 0.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	var red_spawns: Array[Transform3D] = contract.base_spawns(RED)
	var blue_spawns: Array[Transform3D] = contract.base_spawns(BLUE)
	assert_eq(red_spawns.size(), 4)
	assert_eq(blue_spawns.size(), 4)
	for spawn: Transform3D in red_spawns:
		assert_lt(spawn.origin.x, 0.0, "a Red spawn is on Blue's side")
		assert_true(contract.is_in_base(RED, spawn.origin))
	for spawn: Transform3D in blue_spawns:
		assert_gt(spawn.origin.x, 0.0, "a Blue spawn is on Red's side")
		assert_true(contract.is_in_base(BLUE, spawn.origin))


func test_derived_spawns_face_the_middle_of_the_map() -> void:
	_add_two_spawn_clusters(Vector3(-20.0, 1.0, 0.0), Vector3(20.0, 1.0, 0.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	var red_forward: Vector3 = -contract.base_spawns(RED)[0].basis.z
	var blue_forward: Vector3 = -contract.base_spawns(BLUE)[0].basis.z
	assert_gt(red_forward.x, 0.9, "Red looks toward +X")
	assert_lt(blue_forward.x, -0.9, "Blue looks toward -X")


func test_derived_bases_follow_the_long_axis_of_the_map() -> void:
	_add_two_spawn_clusters(Vector3(0.0, 1.0, -25.0), Vector3(0.0, 1.0, 25.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_true(contract.is_derived())
	assert_almost_eq(contract.base_position(RED).z, -25.0, 1.5)
	assert_almost_eq(contract.base_position(BLUE).z, 25.0, 1.5)


func test_one_placed_base_is_not_enough_for_two_teams() -> void:
	_add_base(RED, RED_BASE, 5.0, 1)
	_add_two_spawn_clusters(Vector3(-20.0, 1.0, 0.0), Vector3(20.0, 1.0, 0.0))
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_true(contract.is_derived())
	assert_true(contract.has_base(BLUE))


func test_an_empty_map_has_no_bases_and_does_not_crash() -> void:
	var contract: MapContract = MapContract.from_map(_map, 2)
	assert_true(contract.is_derived())
	assert_false(contract.has_base(RED))
	assert_eq(contract.free_spawns().size(), 0)
	assert_eq(contract.enemy_base_position(RED), Vector3.ZERO)


func test_team_base_contains_uses_its_radius() -> void:
	var base: TeamBase = _add_base(RED, RED_BASE, 5.0, 1)
	assert_true(base.contains(RED_BASE + Vector3(3.0, 9.0, 3.0)))
	assert_false(base.contains(RED_BASE + Vector3(4.0, 0.0, 4.0)))


func _add_both_bases() -> void:
	_add_base(RED, RED_BASE, 5.0, 1)
	_add_base(BLUE, BLUE_BASE, 5.0, 1)


## A TeamBase with `spawn_count` Marker3D children one metre apart along +Z.
func _add_base(team_id: int, at: Vector3, radius: float, spawn_count: int) -> TeamBase:
	var base := TeamBase.new()
	base.name = "Base%d" % team_id
	base.team_id = team_id
	base.radius = radius
	base.position = at
	for index: int in spawn_count:
		var marker := Marker3D.new()
		marker.position = Vector3(0.0, 0.0, float(index))
		base.add_child(marker)
	_map.add_child(base)
	return base


func _add_defend_point(team_id: int, at: Vector3, high_ground: bool) -> DefendPoint:
	var point := DefendPoint.new()
	point.team_id = team_id
	point.high_ground = high_ground
	point.position = at
	_map.add_child(point)
	return point


func _add_route(team_id: int, stops: Array[Vector3]) -> PatrolRoute:
	var route := PatrolRoute.new()
	route.team_id = team_id
	for stop: Vector3 in stops:
		var marker := Marker3D.new()
		marker.position = stop
		route.add_child(marker)
	_map.add_child(route)
	return route


func _add_free_spawn(at: Vector3) -> Node3D:
	var spawn := Node3D.new()
	spawn.position = at
	spawn.add_to_group(MapContract.FREE_SPAWN_GROUP)
	_map.add_child(spawn)
	return spawn


## Four plain spawn points in a small square around each of two centres.
func _add_two_spawn_clusters(first: Vector3, second: Vector3) -> void:
	for centre: Vector3 in [first, second]:
		for offset: Vector3 in [
			Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)
		]:
			_add_free_spawn(centre + offset)
