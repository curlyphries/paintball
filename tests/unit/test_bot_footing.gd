extends GutTest
## BotFooting: a bot may step down onto floor below but never out into nothing.

const TICK := 1.0 / 60.0

var _ctx: MatchContext
var _body: Combatant
var _footing: BotFooting


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	# A 10 m square of floor centred on the origin, with a lower floor off to +X.
	_add_floor(Vector3(0, -0.25, 0), Vector3(10, 0.5, 10))
	_add_floor(Vector3(10, -3.25, 0), Vector3(10, 0.5, 10))
	_body = BotTestKit.make_body(_ctx, self, 100, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_footing = BotFooting.new()
	_footing.setup(_body)
	await wait_physics_frames(3)


func test_there_is_floor_ahead_in_the_middle_of_the_floor() -> void:
	assert_true(_footing.has_floor_ahead(Vector3.FORWARD))
	assert_true(_footing.has_floor_ahead(Vector3.LEFT))


func test_there_is_no_floor_past_the_edge_of_the_world() -> void:
	_body.global_position = Vector3(0, 0, -4.5)
	assert_false(_footing.has_floor_ahead(Vector3.FORWARD), "nothing out there but a long fall")
	assert_true(_footing.has_floor_ahead(Vector3.BACK), "back the way it came is fine")


func test_a_drop_onto_lower_floor_is_allowed() -> void:
	_body.global_position = Vector3(4.5, 0, 0)
	assert_true(_footing.has_floor_ahead(Vector3.RIGHT), "three metres down is a hop, not a fall")


func test_the_guard_cancels_a_step_off_the_edge_and_nothing_else() -> void:
	_settle_on_floor(Vector3(0, 0, -4.5))
	var intent: CombatantIntent = _body.intent
	intent.look_yaw = 0.0
	intent.move = Vector2(0.0, 1.0)
	intent.sprint = true
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2.ZERO, "walking forward here is walking off the map")
	assert_false(intent.sprint)
	intent.move = Vector2(0.0, -1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(0.0, -1.0), "backing away from the edge is left alone")
	intent.move = Vector2(1.0, 0.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(1.0, 0.0), "so is walking along it")


func test_a_jump_needs_floor_all_the_way_to_where_it_lands() -> void:
	# Two and a half metres from the edge: a step forward is fine, a jump is not.
	_body.global_position = Vector3(0, 0, -2.5)
	assert_true(_footing.has_floor_ahead(Vector3.FORWARD))
	assert_gt(_footing.jump_reach(), 2.5, "a jump at walking pace carries about three metres")
	assert_false(_footing.can_jump_toward(Vector3.FORWARD), "it would come down past the edge")
	assert_true(_footing.can_jump_toward(Vector3.BACK))
	assert_true(_footing.can_jump_toward(Vector3.RIGHT), "down onto the lower floor is a landing")
	_body.global_position = Vector3(0, 0, 4.0)
	assert_true(_footing.can_jump_toward(Vector3.FORWARD), "eight metres of floor ahead is plenty")


func test_a_jump_at_a_wall_only_needs_floor_up_to_the_wall() -> void:
	_body.global_position = Vector3(0, 0, -2.5)
	assert_false(_footing.can_jump_toward(Vector3.FORWARD), "test setup: an open edge ahead")
	# A wall along the edge, the way an indoor map ends. Nobody jumps through that.
	_add_floor(Vector3(0, 1.5, -4.8), Vector3(10, 3, 0.4))
	await wait_physics_frames(3)
	assert_true(_footing.can_jump_toward(Vector3.FORWARD), "the wall stops the jump on the floor")
	# A kerb is not a wall: a jump clears it and comes down on the far side.
	_body.global_position = Vector3(-2.5, 0, 0)
	_add_floor(Vector3(-4.8, 0.2, 0), Vector3(0.4, 0.4, 10))
	await wait_physics_frames(3)
	assert_false(_footing.can_jump_toward(Vector3.LEFT), "over the kerb is over the edge")


func test_no_jump_onto_floor_that_is_off_the_walkable_mesh() -> void:
	# The mesh covers the floor from z = -1.5 back. Ahead of that is floor a body could
	# stand on but could not walk on from: a planting bed, a crate top.
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	assert_true(_footing.has_floor_ahead(Vector3.FORWARD), "test setup: there is floor ahead")
	assert_false(_footing.can_jump_toward(Vector3.FORWARD), "it would land off the mesh")
	assert_true(_footing.can_jump_toward(Vector3.BACK), "mesh all the way: fine")


func test_a_body_already_off_the_mesh_may_hop_back_onto_it() -> void:
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	_body.global_position = Vector3(0, 0, -3.0)
	assert_true(_footing.can_jump_toward(Vector3.BACK), "back onto the floor it can walk on")
	assert_false(_footing.lands_on_mesh(Vector3.LEFT), "along the bed is still the bed")


func test_a_world_with_no_mesh_has_nothing_to_be_off() -> void:
	assert_true(_footing.lands_on_mesh(Vector3.BACK), "the plain test floor has no mesh at all")
	assert_true(Navigator.is_on_mesh(_body.get_world_3d(), Vector3(0, 0, 2)))


func test_a_spot_is_on_the_mesh_only_near_it_and_at_its_height() -> void:
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	var world: World3D = _body.get_world_3d()
	assert_true(Navigator.is_on_mesh(world, Vector3(0, 0, 2)))
	assert_true(Navigator.is_on_mesh(world, Vector3(0, 0, -1.6)), "a hand's width off still counts")
	assert_false(Navigator.is_on_mesh(world, Vector3(0, 0, -3)), "a step off does not")
	assert_false(Navigator.is_on_mesh(world, Vector3(0, 3, 2)), "nor does a floor above the mesh")


func test_the_guard_cancels_a_step_off_the_walkable_mesh() -> void:
	# The mesh stops at z = -1.5. Past it is floor, but floor the mesh keeps clear of:
	# the gap behind a boulder, say, where a sidestepping bot can lock itself in.
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	_settle_on_floor(Vector3(0, 0, -1.3))
	var intent: CombatantIntent = _body.intent
	intent.look_yaw = 0.0
	intent.move = Vector2(0.0, 1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2.ZERO, "a step forward here leaves the mesh")
	intent.move = Vector2(0.0, -1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(0.0, -1.0), "back onto the middle of it is fine")
	intent.move = Vector2(1.0, 0.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(1.0, 0.0), "so is walking along its edge")


func test_a_bot_that_is_off_the_mesh_may_step_toward_it_and_not_further_off() -> void:
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	_settle_on_floor(Vector3(0, 0, -3.0))
	assert_false(_footing.steps_off_mesh(Vector3.BACK), "back toward the mesh")
	assert_true(_footing.steps_off_mesh(Vector3.FORWARD), "deeper in is how a body gets wedged")
	var intent: CombatantIntent = _body.intent
	intent.look_yaw = 0.0
	intent.move = Vector2(0.0, -1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(0.0, -1.0), "or it could never get back on")


func test_a_bot_cannot_creep_off_the_mesh_a_little_at_a_time() -> void:
	# Just past the edge already, the way a body ends up after sliding along a wall.
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	_settle_on_floor(Vector3(0, 0, -1.7))
	assert_true(_footing.steps_off_mesh(Vector3.FORWARD))
	assert_true(_footing.steps_off_mesh(Vector3(0.5, 0, -0.87)), "nor at a slant")
	assert_false(_footing.steps_off_mesh(Vector3.BACK))


func test_a_bot_walking_a_path_gets_more_room_at_the_edge_of_the_mesh() -> void:
	# A path runs right along the edge of the mesh, and a bot leans over it as it weaves.
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	_settle_on_floor(Vector3(0, 0, -1.4))
	var slant := Vector3(0.94, 0, -0.34).normalized()
	assert_true(_footing.steps_off_mesh(slant), "by hand: too far over the edge")
	assert_false(_footing.steps_off_mesh(slant, BotFooting.PATH_MESH_REACH), "on a path: fine")
	var intent: CombatantIntent = _body.intent
	intent.look_yaw = atan2(-slant.x, -slant.z)
	intent.move = Vector2(0.0, 1.0)
	_footing.guard(intent, TICK, true)
	assert_eq(intent.move, Vector2(0.0, 1.0), "the path walker carries on")
	_footing.guard(intent, TICK, false)
	assert_eq(intent.move, Vector2.ZERO, "the sidestepper is stopped")


func test_how_far_off_the_mesh_a_spot_is() -> void:
	await _add_mesh(Vector3(-5, 0, -1.5), Vector3(5, 0, 5))
	var world: World3D = _body.get_world_3d()
	assert_almost_eq(Navigator.distance_off_mesh(world, Vector3(0, 0, 2)), 0.0, 0.01)
	assert_almost_eq(Navigator.distance_off_mesh(world, Vector3(0, 0, -2.5)), 1.0, 0.05)
	assert_almost_eq(Navigator.distance_off_mesh(world, Vector3(0, 0.3, 2)), 0.0, 0.01, "a kerb up")
	assert_gt(Navigator.distance_off_mesh(world, Vector3(0, 3, 2)), 2.5, "a floor above it")


func test_the_guard_still_works_in_the_air() -> void:
	# Mid-hop above the edge, not standing on anything.
	_body.global_position = Vector3(0, 0.8, -4.5)
	assert_false(_body.is_on_floor(), "test setup: the body should be airborne")
	var intent: CombatantIntent = _body.intent
	intent.look_yaw = 0.0
	intent.move = Vector2(0.0, 1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2.ZERO, "no pushing on out over nothing while in the air")
	intent.move = Vector2(0.0, -1.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2(0.0, -1.0), "steering back over the floor is fine")


func test_the_guard_follows_the_way_the_body_faces() -> void:
	_settle_on_floor(Vector3(0, 0, -4.5))
	var intent: CombatantIntent = _body.intent
	# Facing -X: a sidestep to the right is a step toward -Z, off the edge.
	intent.look_yaw = PI * 0.5
	intent.move = Vector2(1.0, 0.0)
	_footing.guard(intent, TICK)
	assert_eq(intent.move, Vector2.ZERO)


## Puts the body down somewhere and lets it land, so it knows it is on the floor.
func _settle_on_floor(position: Vector3) -> void:
	_body.global_position = position + Vector3.UP * 0.05
	for step: int in 20:
		if _body.is_on_floor():
			break
		_body.velocity = Vector3.DOWN * 3.0
		_body.move_and_slide()
	assert_true(_body.is_on_floor(), "test setup: the body should be standing on the floor")


func _add_floor(position: Vector3, size: Vector3) -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	floor_body.add_child(shape)
	add_child_autofree(floor_body)
	floor_body.global_position = position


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
	var nav_map: RID = _body.get_world_3d().navigation_map
	for frame: int in 30:
		await wait_physics_frames(1)
		NavigationServer3D.map_force_update(nav_map)
		if (
			Navigator.is_on_mesh(_body.get_world_3d(), Vector3(0, 0, 2))
			and (not Navigator.is_on_mesh(_body.get_world_3d(), Vector3(0, 50, 0)))
		):
			return
