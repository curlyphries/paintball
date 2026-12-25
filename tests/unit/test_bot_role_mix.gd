extends GutTest
## Which roles and markers a team of bots brings, and the two ways a role leans toward
## the fight: a post-holder picks the post nearest it, and a roamer skips along its loop
## to the stop nearest a fresh callout.

const HOME_SIDE := Vector3(-25, 0, 0)

var _ctx: MatchContext
var _next_id: int = 100


func before_each() -> void:
	_next_id = 100


func test_the_role_mix_gives_every_slot_a_working_role() -> void:
	_use_map(BotTestKit.make_plain_map())
	var labels: Dictionary[String, int] = {}
	for slot: int in _ctx.config.team_size:
		var key: StringName = _ctx.rules.role_for_slot(slot)
		var bb: BotBlackboard = _bot(key)
		assert_eq(bb.role.def.key, key, "slot %d should carry its role's numbers" % slot)
		labels[bb.role.label()] = labels.get(bb.role.label(), 0) + 1
		_assert_usable(bb.role.pick_objective(bb), "slot %d (%s)" % [slot, key])
	assert_eq(labels.get("Roamer", 0), _count_in_mix(BotRoleDef.Kind.ROAMER))
	assert_eq(labels.get("Defender", 0), _count_in_mix(BotRoleDef.Kind.DEFENDER))
	assert_eq(labels.get("Flanker", 0), _count_in_mix(BotRoleDef.Kind.FLANKER))
	assert_eq(labels.get("Overwatch", 0), _count_in_mix(BotRoleDef.Kind.OVERWATCH))


func test_the_team_match_mix_puts_one_bot_on_the_high_posts_and_keeps_the_rest_moving() -> void:
	_use_map(BotTestKit.make_plain_map())
	assert_eq(_count_in_mix(BotRoleDef.Kind.OVERWATCH), 1, "towers and upstairs rooms get used")
	assert_eq(
		_count_in_mix(BotRoleDef.Kind.DEFENDER),
		0,
		"two bots in five holding posts made for slow matches: there is no base to mind here"
	)
	assert_eq(
		_count_in_mix(BotRoleDef.Kind.ROAMER) + _count_in_mix(BotRoleDef.Kind.FLANKER),
		4,
		"the rest of the team is out looking for the other side"
	)
	assert_eq(_ctx.rules.role_for_slot(0), &"roamer", "a team of one roams")


func test_bots_carry_every_main_marker_between_them() -> void:
	var catalog: GameCatalog = GameCatalog.load_default()
	var carried: Dictionary[StringName, bool] = {}
	for config: ModeConfig in catalog.modes:
		for role_key: StringName in config.bot_role_mix:
			carried[catalog.bot_role(role_key).preferred_weapon] = true
	for key: StringName in [&"rifle", &"smg", &"shotgun", &"sniper"]:
		assert_true(carried.has(key), "some bot carries the %s" % key)
	assert_eq(carried.size(), 4)
	# A team match side of five brings all four on its own.
	var team: Dictionary[StringName, bool] = {}
	for role_key: StringName in catalog.mode(&"tdm").bot_role_mix:
		team[catalog.bot_role(role_key).preferred_weapon] = true
	assert_eq(team.size(), 4)


func test_each_role_carries_a_marker_that_suits_its_job() -> void:
	var catalog: GameCatalog = GameCatalog.load_default()
	for role: BotRoleDef in catalog.bot_roles:
		var marker: WeaponDef = catalog.find_weapon(role.preferred_weapon)
		assert_not_null(marker, "%s" % role.key)
		if marker == null:
			continue
		match role.kind:
			BotRoleDef.Kind.OVERWATCH:
				assert_gte(
					marker.good_range_max, 36.0, "%s holds a post a long way back" % role.key
				)
			BotRoleDef.Kind.FLANKER:
				assert_lte(marker.good_range_max, 16.0, "%s comes round the corner" % role.key)
				assert_gte(marker.move_scale, 1.0, "%s must not be slow" % role.key)
			BotRoleDef.Kind.DEFENDER:
				assert_gte(marker.good_range_max, 24.0, "%s shoots from a post" % role.key)
	var scout: WeaponDef = catalog.find_weapon(catalog.bot_role(&"scout").preferred_weapon)
	for main: WeaponDef in catalog.primaries():
		assert_gte(scout.move_scale, main.move_scale, "nothing is quicker than a scout's marker")


func test_a_defender_likes_the_post_nearest_the_fight() -> void:
	# Three posts: by the base, half way out and by the middle. A defender at the back
	# of its base while the fight is in the middle does nothing all match.
	var map: Node3D = BotTestKit.make_marked_map()
	for x: float in [-23.0, -12.0, -2.0]:
		var post := DefendPoint.new()
		post.team_id = BotTestKit.RED
		post.position = Vector3(x, 0.0, 14.0)
		map.add_child(post)
	_use_map(map)
	var near_the_middle: int = 0
	var by_the_base: int = 0
	for trial: int in 40:
		var bb: BotBlackboard = _bot(&"defender")
		var post: Vector3 = bb.role.pick_objective(bb)
		if post.x > -6.0:
			near_the_middle += 1
		elif post.x < -20.0:
			by_the_base += 1
		bb.role.release(bb)
	assert_gt(near_the_middle, 25, "most picks are the post by the middle")
	assert_lt(by_the_base, 5, "the post at the back is hardly ever first choice")


func test_a_defender_moves_toward_where_the_other_side_was_seen() -> void:
	var map: Node3D = BotTestKit.make_marked_map()
	for z: float in [-20.0, 20.0]:
		var post := DefendPoint.new()
		post.team_id = BotTestKit.RED
		post.position = Vector3(-10.0, 0.0, z)
		map.add_child(post)
	_use_map(map)
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(150, 200, Vector3(-2, 0, 24), 0.0)
	var toward_them: int = 0
	for trial: int in 30:
		var bb: BotBlackboard = _bot(&"defender")
		if bb.role.pick_objective(bb).z > 15.0:
			toward_them += 1
		bb.role.release(bb)
	assert_gt(toward_them, 20, "the post on the side they were seen on")


func test_a_roamer_skips_to_the_stop_on_its_loop_nearest_a_fresh_callout() -> void:
	_use_map(BotTestKit.make_marked_map())
	var bb: BotBlackboard = _bot(&"roamer")
	var first: Vector3 = bb.role.pick_objective(bb)
	assert_lt(first.x, -10.0, "it starts at the stop nearest home")
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(150, 200, Vector3(2, 0, first.z), 0.0)
	var toward: Vector3 = bb.role.pick_objective(bb)
	assert_almost_eq(toward.x, 0.0, 0.01, "the far end of its own route, where they were seen")
	assert_almost_eq(toward.z, first.z, 0.01, "still its own lane")
	# It does not flip about for every callout: the next one has to wait.
	bb.role.on_arrived(bb)
	var next: Vector3 = bb.role.pick_objective(bb)
	captain.intel.report_enemy(150, 200, Vector3(2, 0, first.z), 0.0)
	assert_eq(bb.role.pick_objective(bb), next, "it keeps to its loop for a while")
	captain.advance(RoamerRole.REROUTE_GAP_SECONDS + 0.1, 1)
	captain.intel.report_enemy(150, 200, Vector3(2, 0, first.z), 0.0)
	assert_eq(bb.role.pick_objective(bb), toward, "then it may head for the fight again")


func test_an_old_callout_does_not_pull_a_roamer_off_its_loop() -> void:
	_use_map(BotTestKit.make_marked_map())
	var bb: BotBlackboard = _bot(&"roamer")
	var first: Vector3 = bb.role.pick_objective(bb)
	var captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	captain.intel.report_enemy(150, 200, Vector3(2, 0, first.z), 0.0)
	captain.advance(RoamerRole.FRESH_CALLOUT_SECONDS + 0.5, 1)
	assert_eq(bb.role.pick_objective(bb), first)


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


func _count_in_mix(kind: BotRoleDef.Kind) -> int:
	var count: int = 0
	for slot: int in _ctx.config.team_size:
		if _ctx.catalog.bot_role(_ctx.rules.role_for_slot(slot)).kind == kind:
			count += 1
	return count


func _assert_usable(spot: Vector3, what: String) -> void:
	assert_true(spot.is_finite(), "%s: objective should be a real position" % what)
	assert_lt(spot.length(), 200.0, "%s: objective should be on the map" % what)
