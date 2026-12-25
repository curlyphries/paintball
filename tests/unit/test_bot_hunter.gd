extends GutTest
## The hunt and the enemy base: where a hunter goes, who may enter an enemy base and
## when, and the numbers a bot runs on when its job changes.

const HOME_SIDE := Vector3(-25, 0, 0)

var _ctx: MatchContext
var _next_id: int = 100


func before_each() -> void:
	_next_id = 100


func test_a_hunter_heads_for_where_the_enemy_was_seen_then_the_middle_then_their_base() -> void:
	_use_map(BotTestKit.make_marked_map())
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(100, 200, Vector3(5, 0, 12), 0.0)
	var bb: BotBlackboard = _bot(&"roamer")
	_make_hunter(bb)
	var enemy: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var stops: Array[Vector3] = _walk_the_loop(bb, 3)
	assert_eq(stops[0], Vector3(5, 0, 12), "first, where they were last seen")
	assert_lt(BotField.flat_distance(stops[1], _ctx.map.middle()), 1.0, "then the middle")
	var from_base: float = BotField.flat_distance(stops[2], enemy)
	assert_between(from_base, BotField.ENEMY_BASE_KEEP_OUT, 16.0, "then the edge of their base")
	captain.advance(1.0, 1)
	captain.intel.report_enemy(100, 200, Vector3(-3, 0, -9), 0.0)
	assert_eq(bb.role.pick_objective(bb), Vector3(-3, 0, -9), "a fresh sighting comes first")
	assert_true(bb.in_leash(Vector3(90, 0, 90)), "a hunter is off the leash")


func test_hunters_from_both_teams_start_for_the_same_spot_and_keep_coming_back_to_it() -> void:
	# Each side used to head for the other's base first. They swapped ends by different
	# ways and never met. Now both go through the middle, again and again.
	_use_map(BotTestKit.make_marked_map())
	var red: BotBlackboard = _bot(&"roamer")
	_make_hunter(red)
	var blue_body: Combatant = BotTestKit.make_body(
		_ctx, self, 150, BotTestKit.BLUE, Vector3(25, 0, 0)
	)
	autofree(blue_body)
	var blue: BotBlackboard = BotTestKit.make_blackboard(_ctx, blue_body, &"roamer")
	blue.spawn_position = Vector3(25, 0, 0)
	_make_hunter(blue)
	var red_stops: Array[Vector3] = _walk_the_loop(red, 8)
	var blue_stops: Array[Vector3] = _walk_the_loop(blue, 8)
	assert_lt(red_stops[0].distance_to(blue_stops[0]), 1.0, "both start for the middle")
	var middle: Vector3 = _ctx.map.middle()
	var visits: int = 0
	for stop: Vector3 in red_stops:
		if BotField.flat_distance(stop, middle) < 1.0:
			visits += 1
	assert_gte(visits, 3, "the middle comes round again between the other stops")


func test_a_hunter_keeps_out_of_an_enemy_base_nobody_is_known_to_be_in() -> void:
	_use_map(BotTestKit.make_marked_map())
	var enemy_base: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var bb: BotBlackboard = _bot(&"roamer")
	_make_hunter(bb)
	assert_false(bb.knows_enemy_in_base())
	var kept: float = BotField.flat_distance(bb.keep_out(enemy_base), enemy_base)
	assert_gte(kept, BotField.ENEMY_BASE_KEEP_OUT, "a hunter waits outside an empty base too")
	for step: int in 8:
		var stop: Vector3 = bb.role.pick_objective(bb)
		assert_false(BotField.in_enemy_base(_ctx, BotTestKit.RED, stop), "no stop in their base")
		bb.role.on_arrived(bb)
	# Somebody was seen in there a while ago. That is not word of anyone there now.
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(150, 200, enemy_base, 0.0)
	captain.advance(TeamIntel.SIGHTING_SECONDS + 1.0, 1)
	var stale: Vector3 = bb.role.pick_objective(bb)
	assert_false(
		BotField.in_enemy_base(_ctx, BotTestKit.RED, stale), "an old sighting is no excuse"
	)


func test_a_hunter_goes_into_an_enemy_base_only_after_a_camper_it_has_word_of() -> void:
	_use_map(BotTestKit.make_marked_map())
	var enemy_base: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var camper: Vector3 = enemy_base + Vector3(1.5, 0, 2)
	var hunter: BotBlackboard = _bot(&"roamer")
	_make_hunter(hunter)
	var roamer: BotBlackboard = _bot(&"roamer")
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(150, 200, camper, 0.5)
	assert_false(hunter.knows_enemy_in_base(), "the callout has not reached it yet")
	captain.advance(0.6, 1)
	assert_true(hunter.knows_enemy_in_base(), "a teammate has just called one out in there")
	assert_eq(hunter.keep_out(camper), camper, "so the hunter may go in after it")
	assert_eq(hunter.role.pick_objective(hunter), camper)
	assert_ne(roamer.keep_out(camper), camper, "anyone who is not hunting still keeps out")
	captain.advance(TeamIntel.SIGHTING_SECONDS + 1.0, 2)
	assert_ne(hunter.keep_out(camper), camper, "once the word is old the base is off limits again")
	# Paint coming out of the base is word enough as well.
	hunter.percept.under_fire = true
	hunter.percept.threat_position = camper
	assert_eq(hunter.keep_out(camper), camper)
	hunter.percept.threat_position = Vector3(0, 0, 12)
	assert_ne(hunter.keep_out(camper), camper, "fire from somewhere else is not")
	# So is a shot a teammate hears from in there, wherever it was aimed.
	hunter.percept.under_fire = false
	captain.intel.offer_noise(150, Vector3(0, 0, 12), 9.0)
	assert_false(hunter.knows_enemy_in_base(), "a shot out in the field is no word of a camper")
	captain.intel.offer_noise(150, camper, 15.0)
	assert_true(hunter.knows_enemy_in_base(), "somebody is shooting from inside their base")
	captain.advance(TeamIntel.NOISE_SECONDS + 1.0, 3)
	assert_false(hunter.knows_enemy_in_base(), "and that goes stale as well")


func test_a_job_brings_its_own_numbers() -> void:
	_use_map(BotTestKit.make_plain_map())
	var roamer: BotRoleDef = _ctx.catalog.bot_role(&"roamer")
	var defender: BotRoleDef = _ctx.catalog.bot_role(&"defender")
	assert_same(BotRole.def_for(_ctx.catalog, BotRoleDef.Kind.ROAMER, roamer), roamer)
	assert_same(BotRole.def_for(_ctx.catalog, BotRoleDef.Kind.DEFENDER, roamer), defender)
	assert_same(BotRole.def_for(_ctx.catalog, BotRoleDef.Kind.ROAMER, defender), roamer)
	var hunter: BotRoleDef = HunterRole.make_def(_ctx.catalog, defender)
	assert_eq(hunter.key, HunterRole.DEF_KEY)
	assert_true(hunter.sprint_to_objective, "a defender sent hunting runs like a roamer")
	assert_gt(hunter.chase_distance, 150.0, "and is off the leash")
	assert_eq(roamer.chase_distance, 25.0, "building a hunter must not change the roamer's own")


func test_a_spot_in_their_base_is_checked_from_this_bots_side_of_it() -> void:
	_use_map(BotTestKit.make_marked_map())
	var enemy_base: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var bb: BotBlackboard = _bot(&"roamer")
	# North of their base, with a lead on its far side.
	bb.body.global_position = enemy_base + Vector3(0, 0, -14)
	var lead: Vector3 = enemy_base + Vector3(3, 0, 6)
	var spot: Vector3 = bb.keep_out(lead)
	var from_base: Vector3 = spot - enemy_base
	assert_gte(from_base.length(), BotField.ENEMY_BASE_KEEP_OUT, "outside the ring")
	assert_almost_eq(from_base.x, 0.0, 0.01, "on the bot's own bearing from the base")
	assert_lt(from_base.z, 0.0, "the north side, where the bot is: no cutting across")
	var straight_out: Vector3 = BotField.keep_out_of_enemy_bases(_ctx, BotTestKit.RED, lead)
	assert_gt(straight_out.z, enemy_base.z, "a fixed stop is still pushed straight out")


func test_a_firefight_at_the_edge_of_an_enemy_base_does_not_drift_into_it() -> void:
	_use_map(BotTestKit.make_marked_map())
	var enemy_base: Vector3 = _ctx.map.base_position(BotTestKit.BLUE)
	var bb: BotBlackboard = _bot(&"roamer")
	# Just outside the ring, shooting at somebody who has come out of the base.
	bb.body.global_position = enemy_base + Vector3(-BotField.ENEMY_BASE_KEEP_OUT - 0.6, 0, 0)
	var enemy: Combatant = BotTestKit.make_body(
		_ctx, self, 200, BotTestKit.BLUE, bb.body.global_position + Vector3(0, 0, -12)
	)
	autofree(enemy)
	bb.percept.visible_enemies = [enemy]
	bb.percept.best_target = enemy
	# Facing the enemy to the north, the base is on the bot's right.
	bb.intent.look_yaw = 0.0
	assert_true(bb.heads_into_enemy_base(Vector2(1.0, 0.0)), "right of it is their base")
	assert_false(bb.heads_into_enemy_base(Vector2(-1.0, 0.0)), "left of it is open field")
	assert_false(bb.heads_into_enemy_base(Vector2(0.0, 1.0)), "forward runs along the ring")
	var state := BotShootState.new()
	state.setup(bb)
	var start: Vector3 = bb.body.global_position
	var walked: float = 0.0
	# Each fresh fight picks its first sidestep at random, so try it a good few times.
	for trial: int in 20:
		bb.body.global_position = start
		state.enter()
		for step: int in 90:
			walked += _walk_one_frame(bb, state)
			if BotField.in_enemy_base(_ctx, BotTestKit.RED, bb.body.global_position):
				fail_test("fight %d sidestepped into the enemy base ring" % trial)
				return
	assert_gt(walked, 20.0, "it still sidesteps, just not that way")


## Ticks a state once and moves the body the way its intent says, at walking pace.
func _walk_one_frame(bb: BotBlackboard, state: BotState) -> float:
	var frame: float = 1.0 / 60.0
	bb.now += frame
	bb.intent.stop()
	bb.aim.begin_frame()
	state.tick(frame)
	var forward: Vector3 = BotFooting.direction_for(bb.intent.look_yaw)
	var right: Vector3 = forward.cross(Vector3.UP)
	var move: Vector3 = right * bb.intent.move.x + forward * bb.intent.move.y
	bb.body.global_position += move * Mover.WALK_SPEED * frame
	return move.length() * Mover.WALK_SPEED * frame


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


func _make_hunter(bb: BotBlackboard) -> void:
	bb.role = HunterRole.new()
	bb.role.setup(HunterRole.make_def(_ctx.catalog, bb.role_def))


## The objectives a role hands out as the bot keeps arriving.
func _walk_the_loop(bb: BotBlackboard, count: int) -> Array[Vector3]:
	var stops: Array[Vector3] = []
	for step: int in count:
		stops.append(bb.role.pick_objective(bb))
		bb.role.on_arrived(bb)
	return stops
