extends GutTest
## Bot roles: the mode's role mix on a map with markers, and the fallbacks that keep
## every role doing something sensible on a map with no markers at all.

const HOME_SIDE := Vector3(-25, 0, 0)

var _ctx: MatchContext
var _next_id: int = 100


func before_each() -> void:
	_next_id = 100


func test_every_kind_of_role_can_be_made() -> void:
	_use_map(BotTestKit.make_plain_map())
	var def: BotRoleDef = _ctx.catalog.bot_role(&"roamer")
	assert_true(BotRole.create(BotRoleDef.Kind.DEFENDER, def) is DefenderRole)
	assert_true(BotRole.create(BotRoleDef.Kind.ROAMER, def) is RoamerRole)
	assert_true(BotRole.create(BotRoleDef.Kind.FLANKER, def) is FlankerRole)
	assert_true(BotRole.create(BotRoleDef.Kind.OVERWATCH, def) is OverwatchRole)


func test_no_markers_defender_holds_a_spot_in_front_of_its_base() -> void:
	_use_map(BotTestKit.make_plain_map())
	assert_true(_ctx.map.is_derived(), "test setup: this map should have no TeamBase markers")
	var bb: BotBlackboard = _bot(&"defender")
	var home: Vector3 = _ctx.map.base_position(BotTestKit.RED)
	var enemy: Vector3 = _ctx.map.enemy_base_position(BotTestKit.RED)
	var post: Vector3 = bb.role.pick_objective(bb)
	var axis := Vector3(enemy.x - home.x, 0.0, enemy.z - home.z).normalized()
	var forward: float = (post - home).dot(axis)
	assert_between(forward, 5.9, 10.1, "6 to 10 m out from the base, toward the enemy base")
	assert_lt(post.distance_to(enemy), home.distance_to(enemy), "on the enemy's side of the base")
	assert_eq(bb.role.pick_objective(bb), post, "a post is held, not re-rolled every frame")
	var facing: float = bb.role.facing_yaw(bb)
	var toward_enemy: float = Navigator.yaw_toward(post, enemy)
	assert_almost_eq(angle_difference(facing, toward_enemy), 0.0, 0.01, "it watches their end")


func test_no_markers_two_defenders_stand_apart() -> void:
	_use_map(BotTestKit.make_plain_map())
	var first: BotBlackboard = _bot(&"defender")
	var second: BotBlackboard = _bot(&"defender")
	var gap: float = first.role.pick_objective(first).distance_to(
		second.role.pick_objective(second)
	)
	assert_gt(gap, 3.0)


func test_no_markers_roamer_patrols_between_the_bases() -> void:
	_use_map(BotTestKit.make_plain_map())
	var bb: BotBlackboard = _bot(&"roamer")
	var home: Vector3 = _ctx.map.base_position(BotTestKit.RED)
	var enemy: Vector3 = _ctx.map.enemy_base_position(BotTestKit.RED)
	var stops: Array[Vector3] = _walk_the_loop(bb, 8)
	var nearest_home: float = INF
	var nearest_enemy: float = INF
	for stop: Vector3 in stops:
		_assert_usable(stop, "roamer stop")
		nearest_home = minf(nearest_home, BotField.flat_distance(stop, home))
		nearest_enemy = minf(nearest_enemy, BotField.flat_distance(stop, enemy))
	assert_gt(_distinct(stops), 2, "a patrol has more than two stops")
	assert_lt(nearest_home, 20.0, "it comes back toward its own base")
	assert_lt(nearest_enemy, 20.0, "and goes up toward theirs")
	assert_gte(nearest_enemy, BotField.ENEMY_BASE_KEEP_OUT, "without walking into it")
	assert_eq(stops[0], stops[4], "the loop repeats")


func test_no_markers_roamers_spread_over_different_lanes() -> void:
	_use_map(BotTestKit.make_plain_map())
	var middles: Array[Vector3] = []
	for count: int in 3:
		var bb: BotBlackboard = _bot(&"roamer")
		var widest: Vector3 = Vector3.ZERO
		for stop: Vector3 in _walk_the_loop(bb, 4):
			if absf(stop.x) < absf(widest.x) or widest == Vector3.ZERO:
				widest = stop
		for other: Vector3 in middles:
			assert_gt(widest.distance_to(other), 4.0, "two roamers were sent down one lane")
		middles.append(widest)


func test_no_markers_flanker_swings_wider_than_a_roamer() -> void:
	_use_map(BotTestKit.make_plain_map())
	var roamer: BotBlackboard = _bot(&"roamer")
	var flanker: BotBlackboard = _bot(&"flanker")
	assert_gt(_widest_swing(flanker), 8.0)
	assert_gte(_widest_swing(flanker), _widest_swing(roamer))


func test_a_map_with_nothing_on_it_still_gives_every_role_somewhere_to_go() -> void:
	var empty := Node3D.new()
	_use_map(empty)
	assert_false(_ctx.map.has_base(BotTestKit.RED), "test setup: no bases, no spawns")
	for key: StringName in [&"defender", &"roamer", &"flanker", &"overwatch"]:
		var bb: BotBlackboard = _bot(key)
		var first: Vector3 = bb.role.pick_objective(bb)
		_assert_usable(first, "%s on an empty map" % key)
		bb.role.on_arrived(bb)
		_assert_usable(bb.role.pick_objective(bb), "%s after arriving" % key)
	var roamer: BotBlackboard = _bot(&"roamer")
	assert_gt(_distinct(_walk_the_loop(roamer, 6)), 1, "a roamer must not idle for ever")


func test_free_for_all_roamer_wanders_between_spawn_points() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map, &"ffa")
	autofree(_ctx.events)
	var bb: BotBlackboard = _bot(&"roamer")
	var stops: Array[Vector3] = _walk_the_loop(bb, 4)
	assert_gt(_distinct(stops), 2)
	for stop: Vector3 in stops:
		assert_true(BotTestKit.PLAIN_SPAWNS.has(stop), "a lone wolf walks spawn to spawn")


func test_markers_defender_takes_a_post_and_faces_its_way() -> void:
	_use_map(BotTestKit.make_marked_map())
	var bb: BotBlackboard = _bot(&"defender")
	var post: Vector3 = bb.role.pick_objective(bb)
	var posts: Array[DefendPoint] = _ctx.map.defend_points(BotTestKit.RED)
	var matched: DefendPoint = null
	for point: DefendPoint in posts:
		if point.global_position.distance_to(post) < 0.01:
			matched = point
	assert_not_null(matched, "the defender should stand on one of its team's DefendPoints")
	assert_almost_eq(bb.role.facing_yaw(bb), matched.facing_yaw(), 0.001)
	assert_true(bb.role.has_facing())
	assert_eq(bb.role.wants_crouch(), bb.role.def.crouch_at_post)


func test_markers_defender_moves_to_another_post_after_a_while() -> void:
	_use_map(BotTestKit.make_marked_map())
	var bb: BotBlackboard = _bot(&"defender")
	var first: Vector3 = bb.role.pick_objective(bb)
	bb.role.on_arrived(bb)
	bb.now += 5.0
	assert_eq(bb.role.pick_objective(bb), first, "not yet")
	bb.now += bb.role.def.post_rotate_max_seconds
	assert_ne(bb.role.pick_objective(bb), first, "a defender is not a statue")


func test_how_often_a_post_is_rotated_is_the_roles_own_number() -> void:
	_use_map(BotTestKit.make_marked_map())
	var shipped: BotRoleDef = _ctx.catalog.bot_role(&"defender")
	assert_eq(shipped.post_rotate_min_seconds, 20.0, "moving it to data must not change it")
	assert_eq(shipped.post_rotate_max_seconds, 30.0)
	var quick: BotRoleDef = shipped.duplicate() as BotRoleDef
	quick.post_rotate_min_seconds = 2.0
	quick.post_rotate_max_seconds = 3.0
	var bb: BotBlackboard = _bot(&"defender")
	bb.role = BotRole.create(quick.kind, quick)
	var first: Vector3 = bb.role.pick_objective(bb)
	bb.role.on_arrived(bb)
	bb.now += 3.1
	assert_ne(bb.role.pick_objective(bb), first, "a role told to rotate every 3 s does")


func test_markers_overwatch_only_takes_high_ground() -> void:
	_use_map(BotTestKit.make_marked_map())
	var first: BotBlackboard = _bot(&"overwatch")
	var post: Vector3 = first.role.pick_objective(first)
	assert_almost_eq(post.y, 3.0, 0.01, "the high-ground post in the test map is at 3 m")
	var second: BotBlackboard = _bot(&"overwatch")
	var fallback: Vector3 = second.role.pick_objective(second)
	assert_gt(fallback.distance_to(post), 1.0, "the high ground is taken")
	_assert_usable(fallback, "overwatch with no high ground left defends like anyone else")


func test_an_overwatch_on_a_low_post_takes_the_high_ground_when_it_comes_free() -> void:
	_use_map(BotTestKit.make_marked_map())
	var first: BotBlackboard = _bot(&"overwatch")
	var high: Vector3 = first.role.pick_objective(first)
	var second: BotBlackboard = _bot(&"overwatch")
	var low: Vector3 = second.role.pick_objective(second)
	assert_almost_eq(low.y, 0.0, 0.01, "test setup: the second overwatch is on the low post")
	second.role.on_arrived(second)
	second.now += second.role.def.post_rotate_max_seconds + 1.0
	assert_eq(second.role.pick_objective(second), low, "nowhere better to go yet, so it stays")
	# The first overwatch is tagged and gives up the high ground.
	first.role.release(first)
	second.now += second.role.def.post_rotate_max_seconds + 1.0
	assert_eq(second.role.pick_objective(second), high, "its next rotation takes the high post")


func test_an_overwatch_on_a_low_post_is_not_a_statue_either() -> void:
	var map: Node3D = BotTestKit.make_marked_map()
	var second_low := DefendPoint.new()
	second_low.team_id = BotTestKit.RED
	second_low.position = Vector3(-18, 0, 0)
	map.add_child(second_low)
	_use_map(map)
	var first: BotBlackboard = _bot(&"overwatch")
	var high: Vector3 = first.role.pick_objective(first)
	var second: BotBlackboard = _bot(&"overwatch")
	var low: Vector3 = second.role.pick_objective(second)
	second.role.on_arrived(second)
	second.now += second.role.def.post_rotate_max_seconds + 1.0
	var other_low: Vector3 = second.role.pick_objective(second)
	assert_ne(other_low, low, "with the high ground taken it moves between the low posts")
	assert_ne(other_low, high)
	first.role.on_arrived(first)
	first.now += first.role.def.post_rotate_max_seconds + 1.0
	assert_eq(first.role.pick_objective(first), high, "the one on high ground stays up there")
	first.role.release(first)
	second.role.on_arrived(second)
	second.now += second.role.def.post_rotate_max_seconds + 1.0
	assert_eq(second.role.pick_objective(second), high, "and its next move is up to the high post")


func test_an_overwatch_back_in_play_tries_the_high_ground_first() -> void:
	_use_map(BotTestKit.make_marked_map())
	var first: BotBlackboard = _bot(&"overwatch")
	var high: Vector3 = first.role.pick_objective(first)
	var second: BotBlackboard = _bot(&"overwatch")
	second.role.pick_objective(second)
	first.role.release(first)
	# The second one is tagged too, and comes back in before the first.
	second.role.release(second)
	assert_eq(second.role.pick_objective(second), high)


func test_an_overwatch_with_no_markers_keeps_trying_for_high_ground() -> void:
	var map: Node3D = BotTestKit.make_marked_map()
	_use_map(map)
	var posts: Array[DefendPoint] = _ctx.map.defend_points(BotTestKit.RED)
	var first: BotBlackboard = _bot(&"overwatch")
	var second: BotBlackboard = _bot(&"overwatch")
	var third: BotBlackboard = _bot(&"overwatch")
	var high: Vector3 = first.role.pick_objective(first)
	second.role.pick_objective(second)
	var unmarked: Vector3 = third.role.pick_objective(third)
	for post: DefendPoint in posts:
		assert_gt(unmarked.distance_to(post.global_position), 0.5, "test setup: both posts taken")
	third.role.on_arrived(third)
	first.role.release(first)
	third.now += third.role.def.post_rotate_max_seconds + 1.0
	assert_eq(third.role.pick_objective(third), high, "from a made-up post to the high ground")


func test_markers_roamers_take_different_routes_and_loop_them() -> void:
	_use_map(BotTestKit.make_marked_map())
	var first: BotBlackboard = _bot(&"roamer")
	var second: BotBlackboard = _bot(&"roamer")
	var first_stops: Array[Vector3] = _walk_the_loop(first, 4)
	var second_stops: Array[Vector3] = _walk_the_loop(second, 4)
	assert_eq(_distinct(first_stops), 2, "the test routes have two stops each")
	assert_eq(first_stops[0], first_stops[2], "the route loops")
	assert_ne(signf(first_stops[0].z), signf(second_stops[0].z), "one route each")


func test_markers_flanker_takes_the_route_furthest_from_the_last_sighting() -> void:
	_use_map(BotTestKit.make_marked_map())
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(100, 200, Vector3(0, 0, -15), 0.0)
	var bb: BotBlackboard = _bot(&"flanker")
	for stop: Vector3 in _walk_the_loop(bb, 2):
		assert_gt(stop.z, 0.0, "enemies were seen on the -Z route, so flank down the +Z one")


func test_investigating_paint_pulls_a_roamer_past_its_leash_but_not_a_defender() -> void:
	_use_map(BotTestKit.make_plain_map())
	var far := Vector3(20, 0, 5)
	for key: StringName in [&"roamer", &"defender"]:
		var bb: BotBlackboard = _bot(key)
		bb.anchor = HOME_SIDE
		bb.percept.under_fire = true
		bb.percept.threat_position = far
		bb.percept.set_heard(far)
		var state := BotInvestigateState.new()
		state.setup(bb)
		state.enter()
		bb.motion.begin_frame()
		state.tick(0.1)
		var walking: bool = bb.body.navigator.is_active()
		assert_eq(walking, key == &"roamer", "%s shot at from 45 m away" % key)


func test_roles_keep_out_of_the_enemy_base() -> void:
	_use_map(BotTestKit.make_marked_map())
	var enemy: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var pushed: Vector3 = BotField.keep_out_of_enemy_bases(_ctx, BotTestKit.RED, enemy)
	assert_gte(BotField.flat_distance(pushed, enemy), BotField.ENEMY_BASE_KEEP_OUT)
	var own: Vector3 = _ctx.map.base_position(BotTestKit.RED)
	assert_eq(BotField.keep_out_of_enemy_bases(_ctx, BotTestKit.RED, own), own, "home is fine")
	var far := Vector3(0, 0, 12)
	assert_eq(BotField.keep_out_of_enemy_bases(_ctx, BotTestKit.RED, far), far)


func _use_map(map: Node3D) -> void:
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)


func _bot(role_key: StringName) -> BotBlackboard:
	var body: Combatant = BotTestKit.make_body(_ctx, self, _next_id, BotTestKit.RED, HOME_SIDE)
	autofree(body)
	_next_id += 1
	var bb: BotBlackboard = BotTestKit.make_blackboard(_ctx, body, role_key)
	bb.spawn_position = HOME_SIDE
	return bb


## The objectives a role hands out as the bot keeps arriving.
func _walk_the_loop(bb: BotBlackboard, count: int) -> Array[Vector3]:
	var stops: Array[Vector3] = []
	for step: int in count:
		stops.append(bb.role.pick_objective(bb))
		bb.role.on_arrived(bb)
	return stops


func _widest_swing(bb: BotBlackboard) -> float:
	var home: Vector3 = _ctx.map.base_position(BotTestKit.RED)
	var widest: float = 0.0
	for stop: Vector3 in _walk_the_loop(bb, 4):
		widest = maxf(widest, absf(stop.z - home.z))
	return widest


func _distinct(stops: Array[Vector3]) -> int:
	var seen: Array[Vector3] = []
	for stop: Vector3 in stops:
		if not seen.has(stop):
			seen.append(stop)
	return seen.size()


func _assert_usable(spot: Vector3, what: String) -> void:
	assert_true(spot.is_finite(), "%s: objective should be a real position" % what)
	assert_lt(spot.length(), 200.0, "%s: objective should be on the map" % what)
