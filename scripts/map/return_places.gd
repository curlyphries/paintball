class_name ReturnPlaces
extends RefCounted
## Lists every place on a map a tagged player could come back in at: each team's spawn
## spots, the free-for-all spawn points, the posts and the stops on the routes. Only the
## ones on walkable floor with room for a body are kept, and never two on top of each other.

## A place the walkable floor is further from than this is not on it, and is dropped.
const SNAP_LIMIT := 1.0
## A walking path from the anchor has to end this close to a place for it to count as
## somewhere you can walk away from.
const REACH_SLACK := 2.0
## Room a body needs: nothing solid this close to its middle, at chest height.
const BODY_RADIUS := 0.4
const CHEST_HEIGHT := 1.0


## Every marked place, in the order the map lists them. Not yet checked against the floor.
static func marked(contract: MapContract) -> Array[Vector3]:
	var places: Array[Vector3] = []
	for team_id: int in contract.base_team_ids():
		for spot: Transform3D in contract.base_spawns(team_id):
			places.append(spot.origin)
	places.append_array(contract.free_spawns())
	for team_id: int in contract.base_team_ids():
		for point: DefendPoint in contract.defend_points(team_id):
			if is_instance_valid(point):
				places.append(point.global_position)
		for route: PackedVector3Array in contract.patrol_routes(team_id):
			for stop: Vector3 in route:
				places.append(stop)
	return places


## The places that stand on the walkable floor, can be walked away from and have room
## for a body, each moved onto the floor and none within spacing metres of another. anchor
## is somewhere everybody can walk to. space is the world's physics space, or null to skip
## the look for room.
static func on_floor(
	places: Array[Vector3],
	nav_map: RID,
	anchor: Vector3,
	spacing: float,
	space: PhysicsDirectSpaceState3D = null
) -> Array[Vector3]:
	var kept: Array[Vector3] = []
	for place: Vector3 in places:
		var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, place)
		if snapped.distance_to(place) > SNAP_LIMIT:
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(
			nav_map, anchor, snapped, true
		)
		if path.size() < 2 or path[path.size() - 1].distance_to(snapped) > REACH_SLACK:
			continue
		if not has_room(snapped, space):
			continue
		kept.append(snapped)
	return spaced(kept, spacing)


## The places with any that sit within spacing metres of an earlier one left out.
static func spaced(places: Array[Vector3], spacing: float) -> Array[Vector3]:
	var kept: Array[Vector3] = []
	for place: Vector3 in places:
		var crowded: bool = false
		for other: Vector3 in kept:
			crowded = crowded or other.distance_to(place) < spacing
		if not crowded:
			kept.append(place)
	return kept


## True if nothing solid is where a body's middle would be. True with no space to ask.
static func has_room(place: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if space == null:
		return true
	var ball := SphereShape3D.new()
	ball.radius = BODY_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, place + Vector3.UP * CHEST_HEIGHT)
	query.collision_mask = PhysicsLayers.WORLD
	return space.intersect_shape(query, 1).is_empty()
