extends GutTest
## ReturnPlaces: every marked spot on a map is a place to come back at, as long as it is
## on the walkable floor, can be walked away from, has room for a body and is not on top
## of another one.

var _map: Node3D


func before_each() -> void:
	_map = BotTestKit.make_marked_map()
	add_child_autofree(_map)


func test_every_marked_spot_is_listed_bases_first() -> void:
	var contract: MapContract = MapContract.from_map(_map, 2)
	var places: Array[Vector3] = ReturnPlaces.marked(contract)
	# Two bases (one spawn spot each), two posts a side and two stops on each of four routes.
	assert_eq(places.size(), 2 + 4 + 8)
	assert_eq(places[0], contract.base_position(BotTestKit.RED), "the base spawns come first")
	assert_eq(places[1], contract.base_position(BotTestKit.BLUE))
	assert_true(places.has(Vector3(-18.0, 0.0, -6.0)), "a post is a place")
	assert_true(places.has(Vector3(18.0, 3.0, 6.0)), "so is a post on high ground")
	assert_true(places.has(Vector3(0.0, 0.0, 15.0)), "and a stop on a route")


func test_free_for_all_spawn_points_are_places_too() -> void:
	var plain: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(plain)
	var contract: MapContract = MapContract.from_map(plain, 2)
	var places: Array[Vector3] = ReturnPlaces.marked(contract)
	for spawn: Vector3 in BotTestKit.PLAIN_SPAWNS:
		assert_true(places.has(spawn), str(spawn))


func test_places_on_top_of_each_other_become_one() -> void:
	var places: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(1.5, 0, 0),
		Vector3(3, 0, 0),
		Vector3(4.5, 0, 0),
		Vector3(20, 0, 0)
	]
	var kept: Array[Vector3] = ReturnPlaces.spaced(places, 4.0)
	assert_eq(kept, [Vector3(0, 0, 0), Vector3(4.5, 0, 0), Vector3(20, 0, 0)] as Array[Vector3])


func test_a_place_inside_something_solid_has_no_room() -> void:
	var crate := StaticBody3D.new()
	crate.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 2.0, 2.0)
	shape.shape = box
	crate.add_child(shape)
	add_child_autofree(crate)
	crate.global_position = Vector3(10.0, 1.0, 0.0)
	await wait_physics_frames(2)
	var space: PhysicsDirectSpaceState3D = _map.get_world_3d().direct_space_state
	assert_false(ReturnPlaces.has_room(Vector3(10.0, 0.0, 0.0), space), "inside the crate")
	assert_true(ReturnPlaces.has_room(Vector3(14.0, 0.0, 0.0), space), "beside it")
	assert_true(ReturnPlaces.has_room(Vector3(10.0, 0.0, 0.0), null), "nothing to ask is room")


func test_only_places_on_the_floor_that_can_be_walked_away_from_are_kept() -> void:
	await _add_mesh(Vector3(-30, 0, -20), Vector3(30, 0, 20))
	# A second patch nobody can walk to: an island of floor far from the first.
	await _add_mesh(Vector3(60, 0, 60), Vector3(70, 0, 70))
	var nav_map: RID = _map.get_world_3d().navigation_map
	var places: Array[Vector3] = [
		Vector3(-20, 0, 0),
		Vector3(10, 0.4, 5),
		Vector3(10, 6, 12),
		Vector3(40, 0, 0),
		Vector3(65, 0, 65),
	]
	var kept: Array[Vector3] = ReturnPlaces.on_floor(places, nav_map, Vector3(-25, 0, 0), 4.0)
	assert_eq(kept.size(), 2, str(kept))
	assert_almost_eq(kept[0].distance_to(Vector3(-20, 0, 0)), 0.0, 0.6)
	assert_almost_eq(kept[1].y, 0.0, 0.6, "a spot just above the floor is put on it")
	for place: Vector3 in kept:
		assert_lt(place.x, 31.0, "nothing off the floor, in the air or on the island")


## A flat rectangle of walkable mesh between two corners, in the tree and ready for queries.
func _add_mesh(from: Vector3, to: Vector3) -> void:
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array(
		[
			Vector3(from.x, from.y, from.z),
			Vector3(to.x, from.y, from.z),
			Vector3(to.x, from.y, to.z),
			Vector3(from.x, from.y, to.z)
		]
	)
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	add_child_autofree(region)
	var nav_map: RID = _map.get_world_3d().navigation_map
	var middle: Vector3 = (from + to) * 0.5
	for frame: int in 30:
		await wait_physics_frames(1)
		NavigationServer3D.map_force_update(nav_map)
		if NavigationServer3D.map_get_closest_point(nav_map, middle).distance_to(middle) < 0.6:
			return
