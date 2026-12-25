extends GutTest
## Bot states: what sends a bot from one state to the next, driven by a fake
## perception result on a real body. No rays are cast by the states themselves.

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


func test_hold_waits_until_play_starts() -> void:
	_body.status = Combatant.Status.HOLD
	assert_eq(_tick(BotState.HOLD), BotState.STAY, "frozen for the countdown")
	_body.status = Combatant.Status.IN_PLAY
	_ctx.phase = MatchStage.Phase.COUNTDOWN
	assert_eq(_tick(BotState.HOLD), BotState.STAY, "in play but the round is not live")
	_ctx.phase = MatchStage.Phase.PLAYING
	assert_eq(_tick(BotState.HOLD), BotState.OBJECTIVE)


func test_objective_stays_on_the_job_when_nothing_happens() -> void:
	assert_eq(_tick(BotState.OBJECTIVE), BotState.STAY)
	assert_true(_body.navigator.is_active(), "a roamer with nobody to shoot should be walking")


func test_objective_shoots_an_enemy_spotted_in_range() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	assert_eq(_tick(BotState.OBJECTIVE), BotState.SHOOT)


func test_objective_approaches_an_enemy_spotted_out_of_range() -> void:
	_use_marker(&"smg")
	_spot_enemy_at(Vector3(-10, 0, -22))
	assert_gt(_bb.distance_to(_enemy.global_position), _bb.shoot_range())
	assert_eq(_tick(BotState.OBJECTIVE), BotState.APPROACH)


func test_objective_ignores_an_enemy_too_far_to_bother_with() -> void:
	_use_marker(&"smg")
	var notice: float = _bb.shoot_range() * _bb.profile.chase_notice_factor
	_spot_enemy_at(_body.global_position + Vector3(0, 0, -(notice + 3.0)))
	assert_eq(_tick(BotState.OBJECTIVE), BotState.STAY)


func test_objective_closes_with_an_enemy_it_can_see_a_long_way_off() -> void:
	# Two bots that see each other across a big map and walk on make a slow match.
	_use_marker(&"smg")
	_bb.anchor = _body.global_position + Vector3(0, 0, -20)
	_spot_enemy_at(_body.global_position + Vector3(0, 0, -36))
	assert_gt(_bb.distance_to(_enemy.global_position), _bb.shoot_range() * 2.0)
	assert_eq(_tick(BotState.OBJECTIVE), BotState.APPROACH)


func test_objective_investigates_a_shot_it_heard() -> void:
	_bb.percept.set_heard(Vector3(-4, 0, -12))
	assert_eq(_tick(BotState.OBJECTIVE), BotState.INVESTIGATE)


func test_approach_shoots_once_in_range_with_a_clear_shot() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	assert_eq(_tick(BotState.APPROACH), BotState.SHOOT)


func test_approach_keeps_closing_while_out_of_range() -> void:
	_use_marker(&"smg")
	_spot_enemy_at(Vector3(-10, 0, -22))
	assert_eq(_tick(BotState.APPROACH), BotState.STAY)
	assert_true(_body.navigator.is_active(), "approach should be walking somewhere")
	var goal_distance: float = _body.navigator.goal().distance_to(_enemy.global_position)
	assert_lte(goal_distance, _bb.shoot_range(), "it should walk to inside its marker's range")
	assert_gte(goal_distance, _bb.weapon().good_range_min, "but not on top of the target")


func test_approach_investigates_when_it_loses_them() -> void:
	_bb.percept.set_last_known(Vector3(-10, 0, -22))
	assert_eq(_tick(BotState.APPROACH), BotState.INVESTIGATE)


func test_approach_gives_up_past_the_end_of_its_leash() -> void:
	_use_marker(&"smg")
	_spot_enemy_at(Vector3(-10, 0, -22))
	_bb.anchor = Vector3(60, 0, 60)
	assert_eq(_tick(BotState.APPROACH), BotState.OBJECTIVE)


func test_shoot_faces_and_fires_at_a_target_in_range() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	_states[BotState.SHOOT].enter()
	var fired: bool = false
	var strafed: bool = false
	# Long enough for the first aim to settle: balls that would go well wide are not fired.
	for step: int in 300:
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		assert_eq(_states[BotState.SHOOT].tick(TICK), BotState.STAY)
		fired = fired or _bb.intent.fire
		strafed = strafed or absf(_bb.intent.move.x) > 0.5
	assert_true(fired, "a bot on target in a live round should pull the trigger")
	assert_true(strafed, "a shooting bot should sidestep")
	assert_false(_body.navigator.is_active(), "sidestepping is done with the intent, not a path")
	var wanted: float = Navigator.yaw_toward(_body.global_position, _enemy.global_position)
	assert_lt(absf(angle_difference(_bb.intent.look_yaw, wanted)), 0.6, "yaw stays on the target")


func test_aiming_at_a_target_it_cannot_fire_on_does_not_hold_off_the_hunt() -> void:
	var mate: Combatant = BotTestKit.make_body(_ctx, self, 101, BotTestKit.RED, Vector3(-10, 0, -8))
	autofree(mate)
	_spot_enemy_at(Vector3(-10, 0, -15))
	var captain: TeamCoordinator = _bb.coordinator
	assert_false(_shoot_for(captain.hunt_quiet_seconds() + 2.0), "a teammate is in the way")
	assert_true(captain.is_hunting(), "twelve seconds without a shot is twelve quiet seconds")


func test_shots_fired_are_contact_and_hold_off_the_hunt() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	var captain: TeamCoordinator = _bb.coordinator
	assert_true(_shoot_for(captain.hunt_quiet_seconds() + 2.0))
	assert_false(captain.is_hunting(), "a team that is shooting at somebody has no need to hunt")


func test_shoot_holds_fire_before_the_round_is_live() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	_ctx.phase = MatchStage.Phase.COUNTDOWN
	_states[BotState.SHOOT].enter()
	for step: int in 40:
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_states[BotState.SHOOT].tick(TICK)
		assert_false(_bb.intent.fire)


func test_shoot_approaches_when_the_target_gets_out_of_range() -> void:
	_use_marker(&"smg")
	_spot_enemy_at(Vector3(-10, 0, -22))
	assert_eq(_tick(BotState.SHOOT), BotState.APPROACH)


func test_shoot_investigates_when_it_loses_sight() -> void:
	_bb.percept.set_last_known(Vector3(-10, 0, -15))
	assert_eq(_tick(BotState.SHOOT), BotState.INVESTIGATE)


func test_shoot_repositions_on_an_empty_magazine() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	_empty_the_magazine()
	assert_eq(_tick(BotState.SHOOT), BotState.REPOSITION)


func test_shoot_repositions_when_shot_at_with_cover_close_by() -> void:
	await _build_cover()
	_spot_enemy_at(Vector3(-10, 0, 15))
	_bb.percept.under_fire = true
	_bb.percept.threat_position = _enemy.global_position
	assert_eq(_tick(BotState.SHOOT), BotState.REPOSITION)
	assert_ne(_bb.cover_spot, BotCover.NO_COVER, "it should have picked the spot to duck to")


func test_shoot_fights_on_when_shot_at_in_the_open() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	_bb.percept.under_fire = true
	_bb.percept.threat_position = _enemy.global_position
	assert_eq(_tick(BotState.SHOOT), BotState.STAY, "nowhere to hide, so keep shooting")


func test_reposition_goes_back_to_shooting_once_reloaded() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	assert_eq(_run_until_change(BotState.REPOSITION, 80), BotState.SHOOT)


func test_reposition_asks_for_a_reload() -> void:
	_states[BotState.REPOSITION].enter()
	_states[BotState.REPOSITION].tick(TICK)
	assert_true(_bb.intent.reload)


func test_investigate_approaches_whoever_it_spots() -> void:
	_bb.percept.set_heard(Vector3(-4, 0, -12))
	_states[BotState.INVESTIGATE].enter()
	assert_eq(_states[BotState.INVESTIGATE].tick(TICK), BotState.STAY)
	_spot_enemy_at(Vector3(-10, 0, -15))
	assert_eq(_states[BotState.INVESTIGATE].tick(TICK), BotState.APPROACH)


func test_investigate_goes_back_to_the_job_after_finding_nothing() -> void:
	_bb.percept.set_heard(Vector3(-8, 0, -2))
	assert_eq(_run_until_change(BotState.INVESTIGATE, 300), BotState.OBJECTIVE)
	assert_false(_bb.percept.has_lead(), "the lead is spent once it has been checked")


func test_investigate_only_turns_to_look_when_the_spot_is_past_its_leash() -> void:
	_bb.percept.set_heard(Vector3(60, 0, 60))
	_states[BotState.INVESTIGATE].enter()
	_states[BotState.INVESTIGATE].tick(TICK)
	assert_false(_body.navigator.is_active(), "too far from its post to walk there")


func test_out_does_nothing_until_back_in_play() -> void:
	_body.status = Combatant.Status.OUT
	assert_eq(_tick(BotState.OUT), BotState.STAY)
	assert_eq(_bb.intent.move, Vector2.ZERO)
	assert_false(_bb.intent.fire)
	_body.status = Combatant.Status.IN_PLAY
	assert_eq(_tick(BotState.OUT), BotState.OBJECTIVE)


func test_any_state_goes_out_when_tagged_and_back_to_the_job_on_return() -> void:
	var brain := BotBrain.new()
	brain.configure(_ctx, _ctx.catalog.bot_profile(&"normal"), _ctx.catalog.bot_role(&"roamer"))
	_body.status = Combatant.Status.HOLD
	_body.set_brain(brain)
	assert_eq(brain.debug_state(), BotState.HOLD)
	_body.status = Combatant.Status.IN_PLAY
	brain.on_status_changed(Combatant.Status.IN_PLAY)
	brain.think(TICK, _body.intent)
	assert_eq(brain.debug_state(), BotState.OBJECTIVE)
	_body.status = Combatant.Status.OUT
	brain.on_status_changed(Combatant.Status.OUT)
	assert_eq(brain.debug_state(), BotState.OUT)
	assert_false(_body.navigator.is_active(), "a tagged bot must let go of its path")
	_body.status = Combatant.Status.IN_PLAY
	brain.on_status_changed(Combatant.Status.IN_PLAY)
	assert_eq(brain.debug_state(), BotState.OBJECTIVE)


func test_a_tagged_target_stops_being_a_target() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	assert_true(_bb.percept.sees_target())
	_enemy.status = Combatant.Status.OUT
	assert_false(_bb.percept.sees_target(), "bots ignore anyone who is out")
	assert_eq(_tick(BotState.SHOOT), BotState.OBJECTIVE, "nothing to go and look for")
	assert_false(_bb.percept.has_last_known, "where a tagged enemy stood is not a lead")


func test_a_target_that_steps_out_of_sight_is_still_looked_for() -> void:
	_spot_enemy_at(Vector3(-10, 0, -15))
	_states[BotState.SHOOT].enter()
	_bb.percept.best_target = null
	_bb.percept.visible_enemies.clear()
	_bb.aim.begin_frame()
	assert_eq(_states[BotState.SHOOT].tick(TICK), BotState.INVESTIGATE)


func test_approach_drops_a_target_that_was_tagged() -> void:
	_use_marker(&"smg")
	_spot_enemy_at(Vector3(-10, 0, -22))
	_states[BotState.APPROACH].enter()
	_enemy.status = Combatant.Status.OUT
	_bb.aim.begin_frame()
	_bb.motion.begin_frame()
	assert_eq(_states[BotState.APPROACH].tick(TICK), BotState.OBJECTIVE)


## Keeps the shoot state going for a while with the team's clock running. Returns true
## if the bot pulled the trigger at all.
func _shoot_for(seconds: float) -> bool:
	_states[BotState.SHOOT].enter()
	var fired: bool = false
	for step: int in ceili(seconds / TICK):
		_bb.now += TICK
		_bb.intent.stop()
		_bb.aim.begin_frame()
		_bb.motion.begin_frame()
		_states[BotState.SHOOT].tick(TICK)
		fired = fired or _bb.intent.fire
		_bb.aim.end_frame()
		_bb.coordinator.advance(TICK, step)
	return fired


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


func _use_marker(key: StringName) -> void:
	_body.weapon_mount.equip(key)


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
