extends GutTest
## TeamCoordinator: claims never double up, callouts and noises go to one teammate,
## and the score shifts one bot's job.

const POOL := &"post"
## The squad the score-shift tests use: three roamers, a defender and a flanker. Fixed
## here so those tests are about the shifting rule, not about the mode's role mix.
const SQUAD: Array[BotRoleDef.Kind] = [
	BotRoleDef.Kind.ROAMER,
	BotRoleDef.Kind.DEFENDER,
	BotRoleDef.Kind.ROAMER,
	BotRoleDef.Kind.FLANKER,
	BotRoleDef.Kind.ROAMER,
]
const ENEMY_ID := 200

var _ctx: MatchContext
var _captain: TeamCoordinator


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_captain = TeamCoordinator.for_team(_ctx, BotTestKit.RED)


func test_for_team_makes_one_captain_per_team_and_keeps_it() -> void:
	assert_same(TeamCoordinator.for_team(_ctx, BotTestKit.RED), _captain)
	var other: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.BLUE)
	assert_ne(other, _captain)
	assert_eq(_ctx.coordinators.size(), 2)
	assert_eq(other.team_id, BotTestKit.BLUE)


func test_claims_never_double_up() -> void:
	var taken: Dictionary[int, int] = {}
	for bot_id: int in [100, 101, 102]:
		var index: int = _captain.claim_first_free(bot_id, POOL, [0, 1, 2])
		assert_false(taken.has(index), "index %d handed out twice" % index)
		taken[index] = bot_id
	assert_eq(taken.size(), 3)
	assert_eq(_captain.claim_first_free(103, POOL, [0, 1, 2]), -1, "nothing left to hand out")


func test_claims_follow_the_order_of_preference() -> void:
	assert_eq(_captain.claim_first_free(100, POOL, [2, 0, 1]), 2)
	assert_eq(_captain.claim_first_free(101, POOL, [2, 0, 1]), 0)
	assert_eq(_captain.holder_of(POOL, 2), 100)
	assert_eq(_captain.holder_of(POOL, 1), TeamCoordinator.NOBODY)


func test_a_new_claim_in_a_pool_gives_up_the_old_one() -> void:
	assert_eq(_captain.claim_first_free(100, POOL, [0]), 0)
	assert_eq(_captain.claim_first_free(100, POOL, [1]), 1)
	assert_eq(_captain.holder_of(POOL, 0), TeamCoordinator.NOBODY)
	assert_eq(_captain.claim_first_free(101, POOL, [0]), 0)


func test_pools_are_separate() -> void:
	assert_eq(_captain.claim_first_free(100, &"post", [0]), 0)
	assert_eq(_captain.claim_first_free(101, &"route", [0]), 0)
	_captain.release(100, &"route")
	assert_eq(_captain.holder_of(&"post", 0), 100, "releasing one pool leaves the other alone")


func test_coming_back_into_play_frees_the_claim_for_a_fresh_pick() -> void:
	assert_eq(_captain.claim_first_free(100, POOL, [0, 1]), 0)
	assert_eq(_captain.claim_first_free(101, POOL, [0, 1]), 1)
	_captain.on_back_in_play(100)
	assert_eq(_captain.holder_of(POOL, 0), TeamCoordinator.NOBODY)
	assert_eq(_captain.claim_first_free(100, POOL, [1, 0]), 0, "post 1 is still someone else's")


func test_two_defenders_never_take_the_same_post() -> void:
	var map: Node3D = BotTestKit.make_marked_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map)
	autofree(ctx.events)
	var spots: Array[Vector3] = []
	for id: int in [100, 101, 102]:
		var body: Combatant = BotTestKit.make_body(
			ctx, self, id, BotTestKit.RED, Vector3(-25, 0, 0)
		)
		autofree(body)
		var bb: BotBlackboard = BotTestKit.make_blackboard(ctx, body, &"defender")
		var spot: Vector3 = bb.role.pick_objective(bb)
		for other: Vector3 in spots:
			assert_gt(spot.distance_to(other), 1.0, "two defenders were sent to one spot")
		spots.append(spot)


func test_a_callout_reaches_teammates_after_the_delay_and_only_one_answers() -> void:
	var seen := Vector3(5, 0, 5)
	_captain.intel.report_enemy(100, 200, seen, 0.5)
	_captain.advance(0.2, 1)
	assert_eq(
		_captain.intel.take_callout(101, Vector3.ZERO, 50.0), TeamIntel.NO_POSITION, "too soon"
	)
	_captain.advance(0.4, 2)
	assert_eq(
		_captain.intel.take_callout(100, Vector3.ZERO, 50.0),
		TeamIntel.NO_POSITION,
		"the spotter doesn't answer its own callout"
	)
	assert_eq(_captain.intel.take_callout(101, Vector3.ZERO, 50.0), seen)
	assert_eq(
		_captain.intel.take_callout(102, Vector3.ZERO, 50.0),
		TeamIntel.NO_POSITION,
		"somebody is already on it"
	)


func test_two_bots_at_a_time_go_to_help_on_normal_and_one_on_easy() -> void:
	# Two sightings a long way apart, and three bots who could each answer one.
	assert_eq(_ctx.catalog.bot_profile(&"normal").helpers, 2)
	assert_eq(_ctx.catalog.bot_profile(&"easy").helpers, 1, "easy stays as easy as it was")
	assert_eq(_captain.intel.max_helpers, 2, "the captain takes it from the difficulty")
	_captain.intel.report_enemy(100, 200, Vector3(5, 0, 5), 0.0)
	_captain.intel.report_enemy(100, 201, Vector3(-30, 0, 20), 0.0)
	_captain.intel.report_enemy(100, 202, Vector3(30, 0, -20), 0.0)
	_captain.advance(0.1, 1)
	assert_ne(_captain.intel.take_callout(101, Vector3.ZERO, 80.0), TeamIntel.NO_POSITION)
	assert_ne(_captain.intel.take_callout(102, Vector3.ZERO, 80.0), TeamIntel.NO_POSITION)
	assert_eq(
		_captain.intel.take_callout(103, Vector3.ZERO, 80.0),
		TeamIntel.NO_POSITION,
		"two are off helping already: the rest keep to their jobs"
	)
	_captain.advance(TeamIntel.HELPER_SECONDS + 0.1, 2)
	_captain.intel.report_enemy(100, 202, Vector3(30, 0, -20), 0.0)
	_captain.advance(0.1, 3)
	assert_ne(
		_captain.intel.take_callout(103, Vector3.ZERO, 80.0),
		TeamIntel.NO_POSITION,
		"once their turn is over somebody else may go"
	)


func test_with_one_helper_a_second_bot_keeps_to_its_job() -> void:
	_captain.intel.max_helpers = 1
	_captain.intel.report_enemy(100, 200, Vector3(5, 0, 5), 0.0)
	_captain.intel.report_enemy(100, 201, Vector3(-30, 0, 20), 0.0)
	_captain.advance(0.1, 1)
	assert_ne(_captain.intel.take_callout(101, Vector3.ZERO, 80.0), TeamIntel.NO_POSITION)
	assert_eq(_captain.intel.take_callout(102, Vector3.ZERO, 80.0), TeamIntel.NO_POSITION)


func test_a_callout_too_far_away_is_left_alone() -> void:
	_captain.intel.report_enemy(100, 200, Vector3(40, 0, 0), 0.0)
	_captain.advance(0.1, 1)
	assert_eq(_captain.intel.take_callout(101, Vector3.ZERO, 20.0), TeamIntel.NO_POSITION)


func test_an_old_sighting_is_dropped() -> void:
	_captain.intel.report_enemy(100, 200, Vector3(5, 0, 5), 0.0)
	_captain.advance(TeamIntel.SIGHTING_SECONDS + 1.0, 1)
	assert_eq(_captain.intel.take_callout(101, Vector3.ZERO, 50.0), TeamIntel.NO_POSITION)
	assert_eq(
		_captain.intel.last_enemy_position(), Vector3(5, 0, 5), "but the team remembers where"
	)


func test_a_noise_goes_to_the_nearest_bot_and_nobody_else() -> void:
	var bang := Vector3(10, 0, 0)
	_captain.intel.offer_noise(100, bang, 18.0)
	_captain.intel.offer_noise(101, bang, 6.0)
	_captain.intel.offer_noise(102, bang + Vector3(1, 0, 1), 11.0)
	assert_eq(_captain.intel.take_noise(100), TeamIntel.NO_POSITION)
	assert_eq(_captain.intel.take_noise(102), TeamIntel.NO_POSITION)
	assert_eq(_captain.intel.take_noise(101), bang)
	assert_eq(_captain.intel.take_noise(101), TeamIntel.NO_POSITION, "one noise, one trip")


func test_advance_counts_once_a_frame_however_many_bots_call_it() -> void:
	_captain.advance(1.0, 7)
	_captain.advance(1.0, 7)
	_captain.advance(1.0, 7)
	assert_almost_eq(_captain.now(), 1.0, 0.0001)
	_captain.advance(1.0, 8)
	assert_almost_eq(_captain.now(), 2.0, 0.0001)


func test_ahead_by_three_one_roamer_covers_the_base() -> void:
	_register_squad()
	_ctx.scores.add_team_points(BotTestKit.RED, 3)
	_captain.advance(TeamCoordinator.STANCE_SECONDS - 1.0, 1)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 1, "not before the ten second check")
	_captain.advance(1.5, 2)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 2)
	assert_eq(_acting_as(BotRoleDef.Kind.ROAMER), 2)


func test_a_runaway_lead_pulls_a_second_roamer_back() -> void:
	_register_squad()
	_ctx.scores.add_team_points(BotTestKit.RED, 6)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 1)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 3)
	assert_eq(_acting_as(BotRoleDef.Kind.ROAMER), 1)
	_ctx.scores.add_team_points(BotTestKit.RED, 3)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 2)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 3, "never more than two are pulled back")


func test_behind_by_three_one_defender_goes_roaming() -> void:
	_register_squad()
	_ctx.scores.add_team_points(BotTestKit.BLUE, 4)
	_ctx.scores.add_team_points(BotTestKit.RED, 1)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 1)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 0)
	assert_eq(_acting_as(BotRoleDef.Kind.ROAMER), 4)


func test_a_close_score_leaves_every_bot_on_its_own_job() -> void:
	_register_squad()
	_ctx.scores.add_team_points(BotTestKit.RED, 2)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 1)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 1)
	assert_eq(_acting_as(BotRoleDef.Kind.ROAMER), 3)
	assert_eq(_acting_as(BotRoleDef.Kind.FLANKER), 1)


func test_the_shift_is_undone_when_the_score_closes_up() -> void:
	_register_squad()
	_ctx.scores.add_team_points(BotTestKit.RED, 3)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 1)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 2)
	_ctx.scores.add_team_points(BotTestKit.BLUE, 2)
	_captain.advance(TeamCoordinator.STANCE_SECONDS + 0.1, 2)
	assert_eq(_acting_as(BotRoleDef.Kind.DEFENDER), 1)


func test_a_team_two_up_has_the_numbers_and_an_even_fight_does_not() -> void:
	var bodies: Array[Combatant] = []
	for index: int in 3:
		bodies.append(_body(110 + index, BotTestKit.RED))
		bodies.append(_body(210 + index, BotTestKit.BLUE))
	var blue_captain: TeamCoordinator = TeamCoordinator.for_team(_ctx, BotTestKit.BLUE)
	assert_false(_captain.has_the_numbers(), "three against three")
	bodies[1].status = Combatant.Status.OUT
	assert_false(_captain.has_the_numbers(), "one up is not enough to throw caution away")
	bodies[3].status = Combatant.Status.OUT
	assert_true(_captain.has_the_numbers(), "three against their last one")
	assert_false(blue_captain.has_the_numbers())
	bodies[5].status = Combatant.Status.OUT
	assert_false(_captain.has_the_numbers(), "nobody left to press")


func test_late_in_a_round_both_teams_press() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map, &"elimination")
	autofree(ctx.events)
	ctx.clock = MatchClock.new()
	ctx.clock.start(ctx.config.round_seconds)
	var red: TeamCoordinator = TeamCoordinator.for_team(ctx, BotTestKit.RED)
	var blue: TeamCoordinator = TeamCoordinator.for_team(ctx, BotTestKit.BLUE)
	assert_false(red.is_pressing(), "the round has only just started")
	assert_false(red.is_hunting())
	ctx.clock.advance(float(ctx.config.round_seconds) * TeamCoordinator.PRESS_AFTER_SHARE + 1.0)
	assert_true(red.is_pressing(), "the clock is running: go and finish it")
	assert_true(blue.is_pressing(), "the same for both sides")
	red.note_contact()
	assert_true(red.is_hunting(), "and everybody goes looking, even with a fight going on")
	assert_true(red.hunts(BotRoleDef.Kind.OVERWATCH), "post-holders too: nobody comes back here")


func test_a_match_with_no_rounds_never_presses_for_the_clock() -> void:
	_ctx.clock = MatchClock.new()
	_ctx.clock.start(300)
	_ctx.clock.advance(290.0)
	assert_false(_captain.is_pressing(), "first to 20 has no round to run out")


func test_two_against_the_last_one_standing_is_the_numbers() -> void:
	var first: Combatant = _body(110, BotTestKit.RED)
	_body(111, BotTestKit.RED)
	_body(210, BotTestKit.BLUE)
	assert_true(_captain.has_the_numbers())
	first.status = Combatant.Status.OUT
	assert_false(_captain.has_the_numbers(), "one on one is a fair fight")


func test_a_team_with_nobody_to_shoot_at_goes_hunting() -> void:
	_put_enemy_in_play(_ctx)
	_captain.advance(_captain.hunt_quiet_seconds() - 1.0, 1)
	assert_false(_captain.is_hunting(), "not yet")
	_captain.advance(2.0, 2)
	assert_true(_captain.is_hunting(), "nobody to shoot at for twelve seconds: go and look")
	_captain.note_contact()
	assert_true(_captain.is_hunting(), "shooting at them is not the end of it")
	_ctx.roster.add_member(100, BotTestKit.RED, true, "Hunter")
	_ctx.events.combatant_tagged.emit(100, ENEMY_ID, Vector3.ZERO)
	assert_true(_captain.is_hunting(), "losing one of your own is not it either")
	_ctx.events.combatant_tagged.emit(ENEMY_ID, 100, Vector3.ZERO)
	assert_false(_captain.is_hunting(), "tagged one: back to the usual jobs")


func test_the_hunt_timer_is_the_difficultys() -> void:
	var profile: BotProfile = _ctx.catalog.bot_profile(_ctx.options.bot_profile_key)
	assert_eq(_captain.hunt_quiet_seconds(), profile.hunt_quiet_seconds)
	assert_eq(profile.hunt_quiet_seconds, 12.0, "moving it to data must not change it")


func test_a_team_that_is_all_out_and_waiting_to_come_back_is_not_hunted() -> void:
	var enemy: Combatant = _put_enemy_in_play(_ctx)
	enemy.status = Combatant.Status.OUT
	_captain.advance(_captain.hunt_quiet_seconds() + 8.0, 1)
	assert_false(_captain.is_hunting(), "there is nobody in play to go and find")
	enemy.status = Combatant.Status.IN_PLAY
	_captain.advance(_captain.hunt_quiet_seconds() - 1.0, 2)
	assert_false(_captain.is_hunting(), "the quiet is counted from when they came back in")
	_captain.advance(2.0, 3)
	assert_true(_captain.is_hunting(), "now they have had their time to come out")


func test_a_hunt_ends_when_nobody_is_left_in_play() -> void:
	var enemy: Combatant = _put_enemy_in_play(_ctx)
	_captain.advance(_captain.hunt_quiet_seconds() + 1.0, 1)
	assert_true(_captain.is_hunting(), "test setup: the hunt should be on")
	enemy.status = Combatant.Status.OUT
	_captain.advance(0.1, 2)
	assert_false(_captain.is_hunting(), "the last of them is out: stop hunting")
	enemy.status = Combatant.Status.IN_PLAY
	_captain.advance(1.0, 3)
	assert_false(_captain.is_hunting(), "and don't pick it straight back up when they return")


func test_a_team_that_keeps_finding_targets_never_hunts() -> void:
	_put_enemy_in_play(_ctx)
	for frame: int in 40:
		_captain.advance(1.0, frame)
		_captain.note_contact()
	assert_false(_captain.is_hunting())


func test_where_players_come_back_somebody_still_minds_the_base() -> void:
	assert_true(_captain.hunts(BotRoleDef.Kind.ROAMER))
	assert_true(_captain.hunts(BotRoleDef.Kind.FLANKER))
	assert_false(_captain.hunts(BotRoleDef.Kind.DEFENDER))
	assert_false(_captain.hunts(BotRoleDef.Kind.OVERWATCH))


func test_where_nobody_comes_back_the_whole_team_hunts() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map, &"elimination")
	autofree(ctx.events)
	var captain: TeamCoordinator = TeamCoordinator.for_team(ctx, BotTestKit.RED)
	_put_enemy_in_play(ctx)
	assert_true(captain.hunts(BotRoleDef.Kind.DEFENDER), "a quiet elimination round must not stall")
	captain.advance(captain.hunt_quiet_seconds() + 1.0, 1)
	assert_true(captain.is_hunting())
	captain.on_round_started()
	assert_false(captain.is_hunting(), "a new round starts fresh")


## Somebody on the other side who is in play, so there is somebody to go and find.
func _put_enemy_in_play(ctx: MatchContext) -> Combatant:
	var enemy: Combatant = BotTestKit.make_body(
		ctx, self, ENEMY_ID, BotTestKit.BLUE, Vector3(25, 0, 0)
	)
	autofree(enemy)
	return enemy


## Slots 0..4 with the mode's own mix, the way the spawner hands them out.
func _register_squad() -> void:
	for slot: int in SQUAD.size():
		_captain.register(100 + slot, SQUAD[slot])


func _acting_as(kind: BotRoleDef.Kind) -> int:
	var count: int = 0
	for slot: int in SQUAD.size():
		if _captain.acting_kind(100 + slot, SQUAD[slot]) == kind:
			count += 1
	return count


func _body(id: int, team_id: int) -> Combatant:
	var body: Combatant = BotTestKit.make_body(_ctx, self, id, team_id, Vector3.ZERO)
	autofree(body)
	return body
