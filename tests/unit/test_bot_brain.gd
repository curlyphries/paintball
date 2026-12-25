extends GutTest
## BotBrain as a whole: a bot moved to another job runs on that job's numbers, and a
## bot does nothing at all while the round is not live.

const TICK := 1.0 / 60.0
const BOT_ID := 100
const ENEMY_ID := 200
const HOME := Vector3(-25, 0, 0)

var _ctx: MatchContext
var _body: Combatant
var _enemy: Combatant
var _brain: BotBrain
var _captain: TeamCoordinator


func test_a_roamer_made_defender_gets_the_defenders_leash_and_crouch() -> void:
	_start(&"tdm", &"roamer")
	assert_eq(_brain.debug_role_def().chase_distance, 25.0)
	assert_eq(_brain.debug_respond_range(), BotBrain.MAX_RESPOND_RANGE)
	_ctx.scores.add_team_points(BotTestKit.RED, TeamCoordinator.STANCE_LEAD)
	_captain.check_stance()
	_think(1)
	var defender: BotRoleDef = _ctx.catalog.bot_role(&"defender")
	assert_eq(_brain.debug_role(), "Defender")
	assert_same(_brain.debug_role_def(), defender, "the defender's numbers, not the roamer's")
	assert_eq(_brain.debug_role_def().chase_distance, 12.0)
	assert_true(_brain.debug_role_def().crouch_at_post)
	assert_false(_brain.debug_role_def().sprint_to_objective)
	assert_eq(_brain.debug_respond_range(), 12.0, "and it answers noises no further than its leash")


func test_a_defender_sent_roaming_gets_the_roamers_leash_and_sprint() -> void:
	_start(&"tdm", &"defender")
	assert_eq(_brain.debug_role_def().chase_distance, 12.0)
	_ctx.scores.add_team_points(BotTestKit.BLUE, TeamCoordinator.STANCE_LEAD)
	_captain.check_stance()
	_think(1)
	assert_eq(_brain.debug_role(), "Roamer")
	assert_same(_brain.debug_role_def(), _ctx.catalog.bot_role(&"roamer"))
	assert_true(_brain.debug_role_def().sprint_to_objective)
	assert_eq(_brain.debug_respond_range(), BotBrain.MAX_RESPOND_RANGE)
	# The score closes up again and it goes back to its own job and its own numbers.
	_ctx.scores.add_team_points(BotTestKit.RED, TeamCoordinator.STANCE_LEAD)
	_captain.check_stance()
	_think(1)
	assert_same(_brain.debug_role_def(), _ctx.catalog.bot_role(&"defender"))
	assert_eq(_brain.debug_respond_range(), 12.0)


func test_a_defender_sent_hunting_runs_on_the_hunters_numbers() -> void:
	# In elimination nobody comes back, so even the defenders join the hunt.
	_start(&"elimination", &"defender")
	_captain.advance(_captain.hunt_quiet_seconds() + 1.0, -7)
	_think(1)
	assert_eq(_brain.debug_role(), "Hunter")
	var def: BotRoleDef = _brain.debug_role_def()
	assert_eq(def.key, HunterRole.DEF_KEY)
	assert_true(def.sprint_to_objective, "a hunter runs")
	assert_gt(def.chase_distance, 150.0, "and is off the leash")
	assert_eq(_brain.debug_respond_range(), BotBrain.MAX_RESPOND_RANGE)
	_ctx.events.combatant_tagged.emit(ENEMY_ID, BOT_ID, Vector3.ZERO)
	_think(1)
	assert_same(_brain.debug_role_def(), _ctx.catalog.bot_role(&"defender"), "the hunt is over")


func test_a_bot_holds_while_the_round_is_not_live() -> void:
	_start(&"tdm", &"roamer")
	# The enemy stands in plain view, ten metres in front of the bot.
	_enemy.global_position = HOME + Vector3(0, 0, -10)
	_think(3)
	assert_true(_body.navigator.is_active(), "test setup: a roamer in a live round is walking")
	for phase: MatchStage.Phase in [MatchStage.Phase.ROUND_OVER, MatchStage.Phase.MATCH_OVER]:
		_ctx.phase = phase
		_body.intent.look_pitch = 0.5
		for step: int in 150:
			_brain.think(TICK, _body.intent)
			assert_eq(_body.intent.move, Vector2.ZERO, "no walking once the round is over")
			assert_false(_body.intent.fire)
			assert_false(_body.intent.crouch)
			assert_false(_body.navigator.is_active(), "and no path being followed")
		assert_eq(_brain.debug_target_name(), "", "it has stopped looking: no rays, nobody spotted")
		assert_almost_eq(_body.intent.look_pitch, 0.0, 0.01, "the marker comes down")
	_ctx.phase = MatchStage.Phase.PLAYING
	_think(150)
	assert_eq(_brain.debug_target_name(), _enemy.display_name, "back to work when play resumes")


func _start(mode_key: StringName, role_key: StringName) -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map, mode_key)
	autofree(_ctx.events)
	_body = BotTestKit.make_body(_ctx, self, BOT_ID, BotTestKit.RED, HOME)
	autofree(_body)
	_enemy = BotTestKit.make_body(_ctx, self, ENEMY_ID, BotTestKit.BLUE, Vector3(25, 0, 30))
	autofree(_enemy)
	_captain = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	_brain = BotBrain.new()
	_brain.configure(_ctx, _ctx.catalog.bot_profile(&"normal"), _ctx.catalog.bot_role(role_key))
	_body.status = Combatant.Status.HOLD
	_body.set_brain(_brain)
	_body.status = Combatant.Status.IN_PLAY
	_brain.on_status_changed(Combatant.Status.IN_PLAY)
	_think(1)


func _think(frames: int) -> void:
	for frame: int in frames:
		_brain.think(TICK, _body.intent)
