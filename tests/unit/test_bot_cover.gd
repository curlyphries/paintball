extends GutTest
## BotCover: where a bot ducks to must depend on where the shooter is, never on which
## way the map happens to face. On a mirrored map the two teams look at each other from
## opposite compass directions, so a search that starts from "east" gives one team a
## step back and the other a step forward, and the team stepping forward loses.

const COMPASS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
const THREAT_DISTANCE := 10.0

var _ctx: MatchContext
var _body: Combatant
var _cover: BotCover
var _wall: StaticBody3D


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_add_box(Vector3(0, -0.25, 0), Vector3(60, 0.5, 60), 0.0)
	_body = BotTestKit.make_body(_ctx, self, 100, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_cover = BotCover.new()
	_cover.setup(_body, _ctx.rng)


func test_the_same_cover_is_picked_whichever_compass_direction_the_shooter_is_in() -> void:
	for toward: Vector3 in COMPASS:
		await _wall_between_bot_and(toward)
		var spot: Vector3 = _cover.find(toward * THREAT_DISTANCE)
		assert_ne(spot, BotCover.NO_COVER, "the wall hides everything behind it")
		var degrees: float = rad_to_deg((-toward).angle_to(spot.normalized()))
		assert_almost_eq(degrees, BotCover.ANGLES_DEG[0], 1.0, "shooter to the %s" % toward)


func test_cover_is_never_found_by_running_at_the_shooter() -> void:
	for toward: Vector3 in COMPASS:
		await _wall_between_bot_and(toward)
		for attempt: int in 10:
			var spot: Vector3 = _cover.find(toward * THREAT_DISTANCE)
			assert_lt(spot.normalized().dot(toward), 0.5, "shooter to the %s" % toward)


func test_both_sides_get_used() -> void:
	await _wall_between_bot_and(Vector3.RIGHT)
	var lefts: int = 0
	var rights: int = 0
	for attempt: int in 60:
		var spot: Vector3 = _cover.find(Vector3.RIGHT * THREAT_DISTANCE)
		if spot.z > 0.0:
			rights += 1
		else:
			lefts += 1
	assert_gt(lefts, 10, "a coin toss, so neither side of a mirrored map is favoured")
	assert_gt(rights, 10)


func test_a_spot_off_the_walkable_mesh_is_not_cover() -> void:
	# The wall hides spots on both sides, but only one side is on the mesh. The other
	# is the kind of gap a body can wedge itself into.
	await _wall_between_bot_and(Vector3.RIGHT)
	await _add_mesh(Vector3(-8, 0, -1.0), Vector3(8, 0, 8))
	for attempt: int in 20:
		var spot: Vector3 = _cover.find(Vector3.RIGHT * THREAT_DISTANCE)
		assert_ne(spot, BotCover.NO_COVER)
		assert_gt(spot.z, -1.3, "never the side with no mesh under it")


func test_open_ground_has_no_cover() -> void:
	await wait_physics_frames(3)
	assert_eq(_cover.find(Vector3.RIGHT * THREAT_DISTANCE), BotCover.NO_COVER)


## A wall a step and a half from the bot on the shooter's side, wide enough to hide
## every spot behind it.
func _wall_between_bot_and(toward: Vector3) -> void:
	if _wall != null:
		_wall.free()
	_wall = _add_box(
		toward * 1.5 + Vector3.UP * 1.2, Vector3(0.4, 2.4, 9.0), atan2(-toward.z, toward.x)
	)
	await wait_physics_frames(3)


func _add_box(position: Vector3, size: Vector3, yaw: float) -> StaticBody3D:
	var box_body := StaticBody3D.new()
	box_body.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	box_body.add_child(shape)
	add_child_autofree(box_body)
	box_body.global_position = position
	box_body.rotation.y = yaw
	return box_body


## A flat rectangle of walkable mesh between two corners, in the tree and ready for queries.
func _add_mesh(from: Vector3, to: Vector3) -> void:
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array(
		[
			Vector3(from.x, 0.0, from.z),
			Vector3(to.x, 0.0, from.z),
			Vector3(to.x, 0.0, to.z),
			Vector3(from.x, 0.0, to.z)
		]
	)
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	add_child_autofree(region)
	var world: World3D = _body.get_world_3d()
	for frame: int in 30:
		await wait_physics_frames(1)
		NavigationServer3D.map_force_update(world.navigation_map)
		var inside := Vector3((from.x + to.x) * 0.5, 0.0, (from.z + to.z) * 0.5)
		if (
			Navigator.is_on_mesh(world, inside)
			and not Navigator.is_on_mesh(world, Vector3.UP * 50.0)
		):
			return
