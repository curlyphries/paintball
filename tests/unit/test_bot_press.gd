extends GutTest
## Bots that press: going after an enemy who has gone to ground, and staying out of
## cover to finish it when their side has the numbers. An Easy bot does neither.

const TICK := 0.1
const BOT_ID := 100
const ENEMY_ID := 200

var _ctx: MatchContext
var _body: Combatant
var _enemy: Combatant
var _bb: BotBlackboard
var _states: Dictionary[StringName, BotState] = {}


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_body = BotTestKit.make_body(_ctx, self, BOT_ID, BotTestKit.RED, Vector3(-10, 0, 0))
	autofree(_body)
	_enemy = BotTestKit.make_body(_ctx, self, ENEMY_ID, BotTestKit.BLUE, Vector3(-10, 0, -15))
	autofree(_enemy)
	_bb = BotTestKit.make_blackboard(_ctx, _body, &"roamer")
	_bb.anchor = _body.global_position
	_states = BotState.create_all(_bb)


func test_a_bot_whose_side_has_the_numbers_stays_out_and_keeps_shooting() -> void:
	await _build_cover()
	_spot_enemy_at(Vector3(-10, 0, -15))
	# Long enough for any bot to have gone to pop in and out of cover.
	var seconds: float = _bb.profile.exposed_seconds_max + 1.0
	assert_eq(
		_run_until_change(BotState.SHOOT, ceili(seconds / TICK)),
		BotState.REPOSITION,
		"test setup: an even fight sends it to cover after a while in the open"
	)
	var mate: Combatant = BotTestKit.make_body(_ctx, self, 101, BotTestKit.RED, Vector3(-30, 0, 20))
	autofree(mate)
	assert_true(_bb.presses(), "two against their last one")
	_bb.last_reposition_at = -100.0
	assert_eq(_run_until_change(BotState.SHOOT, ceili(seconds / TICK)), BotState.STAY)
	_bb.percept.under_fire = true
	assert_eq(
		_run_until_change(BotState.SHOOT, ceili(4.0 / TICK)),
		BotState.STAY,
		"paint coming its way does not send it back to cover either"
	)
	_empty_the_magazine()
	assert_eq(_tick(BotState.SHOOT), BotState.REPOSITION, "it still goes to reload")


func test_a_bot_at_its_post_shoots_from_it_without_sidestepping() -> void:
	_bb.role = BotRole.create(BotRoleDef.Kind.DEFENDER, _ctx.catalog.bot_role(&"defender"))
	_bb.anchor = _body.global_position
	_spot_enemy_at(Vector3(-10, 0, -15))
	_states[BotState.SHOOT].enter()
	for step: int in 40:
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_states[BotState.SHOOT].tick(TICK)
		assert_eq(_bb.intent.move, Vector2.ZERO, "a post is for a steady shot")
		assert_true(_bb.intent.crouch)
	# Paint coming close moves it like anyone else.
	_bb.percept.under_fire = true
	_bb.last_reposition_at = _bb.now
	var moved: bool = false
	for step: int in 40:
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_states[BotState.SHOOT].tick(TICK)
		moved = moved or _bb.intent.move != Vector2.ZERO
	assert_true(moved, "it does not sit still to be shot at")


func test_a_bot_away_from_its_post_sidesteps_as_it_shoots() -> void:
	_bb.role = BotRole.create(BotRoleDef.Kind.DEFENDER, _ctx.catalog.bot_role(&"defender"))
	_bb.anchor = _body.global_position + Vector3(8, 0, 0)
	_spot_enemy_at(Vector3(-10, 0, -15))
	_states[BotState.SHOOT].enter()
	var moved: bool = false
	for step: int in 40:
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_states[BotState.SHOOT].tick(TICK)
		moved = moved or _bb.intent.move != Vector2.ZERO
	assert_true(moved)


func test_an_easy_bot_never_presses() -> void:
	var mate: Combatant = BotTestKit.make_body(_ctx, self, 101, BotTestKit.RED, Vector3(-30, 0, 20))
	autofree(mate)
	assert_true(_bb.presses())
	_set_push_chance(0.0)
	assert_false(_bb.presses(), "easy stays as easy as it was")


func test_reposition_goes_back_to_the_job_with_nobody_in_sight() -> void:
	await _build_cover()
	_set_push_chance(0.0)
	_bb.percept.set_last_known(Vector3(-10, 0, -15))
	assert_eq(_run_until_change(BotState.REPOSITION, 120), BotState.OBJECTIVE)


func test_a_bot_that_pushes_goes_after_an_enemy_who_has_gone_to_ground() -> void:
	await _build_cover()
	_set_push_chance(1.0)
	var hiding_place := Vector3(-10, 0, -15)
	_bb.percept.set_last_known(hiding_place)
	assert_eq(_run_until_change(BotState.REPOSITION, 120), BotState.INVESTIGATE)
	assert_true(_bb.push_now, "it has waited behind cover already: no more standing and watching")
	assert_eq(_bb.percept.last_known_position, hiding_place)
	_bb.aim.begin_frame()
	_bb.motion.begin_frame()
	_states[BotState.INVESTIGATE].enter()
	assert_false(_bb.push_now)
	_states[BotState.INVESTIGATE].tick(TICK)
	assert_true(_body.navigator.is_active(), "it sets off for where they were at once")
	assert_eq(_body.navigator.goal(), hiding_place)


func test_a_bot_holding_a_post_does_not_leave_it_to_push() -> void:
	await _build_cover()
	_set_push_chance(1.0)
	_bb.role = BotRole.create(BotRoleDef.Kind.DEFENDER, _ctx.catalog.bot_role(&"defender"))
	_bb.percept.set_last_known(_body.global_position + Vector3(0, 0, -30))
	assert_eq(_run_until_change(BotState.REPOSITION, 120), BotState.OBJECTIVE)


func test_a_bot_with_nothing_to_hide_from_does_not_push_a_guess() -> void:
	await _build_cover()
	_set_push_chance(1.0)
	assert_eq(_run_until_change(BotState.REPOSITION, 120), BotState.OBJECTIVE)


func test_how_long_a_bot_hides_is_the_difficultys_number() -> void:
	var easy: BotProfile = _ctx.catalog.bot_profile(&"easy")
	var normal: BotProfile = _ctx.catalog.bot_profile(&"normal")
	assert_eq(Vector2(easy.hide_seconds_min, easy.hide_seconds_max), Vector2(2.0, 4.0))
	assert_eq(Vector2(normal.hide_seconds_min, normal.hide_seconds_max), Vector2(1.5, 2.5))
	assert_gt(easy.hide_seconds_max, normal.hide_seconds_max, "an easy bot can be waited out")
	# A bot told to hide for a moment only is back out sooner than one told to hide long.
	await _build_cover()
	_bb.percept.set_last_known(Vector3(-10, 0, -15))
	_set_push_chance(0.0)
	_bb.profile.hide_seconds_min = 0.2
	_bb.profile.hide_seconds_max = 0.3
	var quick: float = _seconds_in_reposition()
	_bb.profile.hide_seconds_min = 3.0
	_bb.profile.hide_seconds_max = 3.2
	_bb.last_reposition_at = -100.0
	assert_gt(_seconds_in_reposition(), quick + 2.0)


func test_easy_bots_never_push_and_harder_ones_do() -> void:
	assert_eq(_ctx.catalog.bot_profile(&"easy").push_chance, 0.0, "easy stays as easy as it was")
	assert_gt(_ctx.catalog.bot_profile(&"normal").push_chance, 0.3)
	assert_gt(
		_ctx.catalog.bot_profile(&"hard").push_chance,
		_ctx.catalog.bot_profile(&"normal").push_chance
	)


func test_easy_bots_do_not_all_come_hunting_late_in_a_round() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map, &"elimination")
	autofree(ctx.events)
	ctx.options.bot_profile_key = &"easy"
	ctx.clock = MatchClock.new()
	ctx.clock.start(ctx.config.round_seconds)
	var red: TeamCoordinator = TeamCoordinator.for_team(ctx, BotTestKit.RED)
	ctx.clock.advance(float(ctx.config.round_seconds) * TeamCoordinator.PRESS_AFTER_SHARE + 1.0)
	red.note_contact()
	assert_false(red.is_hunting(), "easy stays as easy as it was: no hunt while there is a fight")
	assert_false(ctx.catalog.bot_profile(&"easy").hunts_late_in_round)
	assert_true(ctx.catalog.bot_profile(&"normal").hunts_late_in_round)
	assert_true(ctx.catalog.bot_profile(&"hard").hunts_late_in_round)


## Enters a state and ticks it once.
func _tick(key: StringName) -> StringName:
	_bb.aim.begin_frame()
	_bb.motion.begin_frame()
	_states[key].enter()
	return _states[key].tick(TICK)


## Enters a state and ticks it until it asks for another one.
func _run_until_change(key: StringName, max_ticks: int) -> StringName:
	_states[key].enter()
	for step: int in max_ticks:
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_bb.motion.begin_frame()
		var next: StringName = _states[key].tick(TICK)
		if next != BotState.STAY:
			return next
	return BotState.STAY


## The fake perception result: "you can see this enemy, standing here".
func _spot_enemy_at(position: Vector3) -> void:
	_enemy.global_position = position
	_bb.percept.visible_enemies = [_enemy]
	_bb.percept.best_target = _enemy
	_bb.percept.target_part = BotPercept.Part.CHEST
	_bb.percept.set_last_known(position)


## Gives this bot its own copy of the difficulty with a different chance of pushing.
func _set_push_chance(chance: float) -> void:
	_bb.profile = _bb.profile.duplicate() as BotProfile
	_bb.profile.push_chance = chance


func _empty_the_magazine() -> void:
	var origin: Vector3 = _body.eye_position()
	for shot: int in _bb.weapon().magazine:
		_body.weapon_mount.tick(10.0)
		_body.weapon_mount.try_fire(origin, Vector3.FORWARD, _ctx.rng)
	assert_true(_bb.needs_reload(), "test setup: the magazine should be empty")


## A floor and a wall just "north" of a spot three metres to the bot's right, so that
## spot is hidden from anyone to the north.
func _build_cover() -> void:
	_add_box(Vector3(-10, -0.25, 0), Vector3(40, 0.5, 40))
	_add_box(Vector3(-7, 1.2, 1.0), Vector3(2.4, 2.4, 0.4))
	await wait_physics_frames(3)


func _add_box(position: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	add_child_autofree(wall)
	wall.global_position = position


## How long the bot spends from ducking for cover to going back to its job.
func _seconds_in_reposition() -> float:
	_states[BotState.REPOSITION].enter()
	var seconds: float = 0.0
	while seconds < 20.0:
		_bb.now += TICK
		seconds += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_bb.motion.begin_frame()
		if _states[BotState.REPOSITION].tick(TICK) != BotState.STAY:
			break
	return seconds
