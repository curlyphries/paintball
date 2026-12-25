extends GutTest
## Bot senses on an open floor with real bodies: range, vision cone, reaction time,
## memory, hearing and near misses. Nothing blocks a ray here.

const TICK := 1.0 / 60.0
const BOT_ID := 100
const MATE_ID := 101
const ENEMY_ID := 200

var _ctx: MatchContext
var _profile: BotProfile
var _body: Combatant
var _enemy: Combatant
var _percept: BotPercept
var _senses: BotPerception
var _captain: TeamCoordinator


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_profile = _ctx.catalog.bot_profile(&"normal")
	# The bot stands at the origin looking down -Z.
	_body = BotTestKit.make_body(_ctx, self, BOT_ID, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_enemy = BotTestKit.make_body(_ctx, self, ENEMY_ID, BotTestKit.BLUE, Vector3(0, 0, -12))
	autofree(_enemy)
	_captain = TeamCoordinator.for_team(_ctx, BotTestKit.RED)
	_percept = BotPercept.new()
	_senses = BotPerception.new()
	_senses.setup(_body, _ctx, _profile, _captain, 0.6, _percept)


func after_each() -> void:
	_senses.teardown()


func test_an_enemy_in_front_is_spotted_only_after_the_reaction_time() -> void:
	_look_for(0.4)
	assert_false(_percept.sees_target(), "0.4 s is less than this bot's 0.6 s reaction")
	_look_for(0.5)
	assert_true(_percept.sees_target())
	assert_eq(_percept.best_target, _enemy)
	assert_eq(_percept.visible_enemies.size(), 1)
	assert_eq(_percept.last_known_position, _enemy.global_position)


func test_an_enemy_at_the_edge_of_the_cone_takes_longer_to_notice() -> void:
	var half_cone: float = deg_to_rad(_profile.vision_cone_deg) * 0.5
	_enemy.global_position = Vector3(-sin(half_cone * 0.95), 0, -cos(half_cone * 0.95)) * 12.0
	_look_for(0.75)
	assert_false(_percept.sees_target(), "dead ahead this would have been spotted by now")
	_look_for(0.5)
	assert_true(_percept.sees_target())


func test_an_enemy_behind_the_bot_is_not_seen() -> void:
	_enemy.global_position = Vector3(0, 0, 12)
	_look_for(3.0)
	assert_false(_percept.sees_target())


func test_an_enemy_right_behind_the_bot_is_noticed_anyway() -> void:
	_enemy.global_position = Vector3(0, 0, 2)
	_look_for(3.0)
	assert_true(_percept.sees_target(), "nobody stands two metres behind you unnoticed")


func test_an_enemy_past_the_sight_range_is_not_seen() -> void:
	_enemy.global_position = Vector3(0, 0, -(_profile.sight_range + 3.0))
	_look_for(3.0)
	assert_false(_percept.sees_target())


func test_an_enemy_who_is_out_is_ignored() -> void:
	_look_for(1.0)
	assert_true(_percept.sees_target())
	_enemy.status = Combatant.Status.OUT
	_senses.tick(TICK)
	assert_null(_percept.best_target, "dropped the same frame, not at the next look")
	_look_for(2.0)
	assert_false(_percept.sees_target())


func test_the_last_known_position_is_kept_for_the_memory_time() -> void:
	_look_for(1.0)
	var seen_at: Vector3 = _enemy.global_position
	_enemy.global_position = Vector3(0, 0, 30)
	_look_for(_profile.memory_seconds - 1.0)
	assert_false(_percept.sees_target())
	assert_true(_percept.has_last_known)
	assert_eq(_percept.last_known_position, seen_at)
	_look_for(1.5)
	assert_false(_percept.has_last_known, "forgotten after memory_seconds")


func test_a_spotted_enemy_is_called_out_to_the_team() -> void:
	_look_for(1.0)
	_captain.advance(_profile.callout_delay + 0.1, 1)
	assert_eq(_captain.intel.take_callout(MATE_ID, Vector3.ZERO, 50.0), _enemy.global_position)


func test_an_enemy_shot_in_earshot_is_heard_by_one_bot_on_the_team() -> void:
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(8, 0, 0)
	)
	autofree(mate)
	var mate_percept := BotPercept.new()
	var mate_senses := BotPerception.new()
	mate_senses.setup(mate, _ctx, _profile, _captain, 0.6, mate_percept)
	_enemy.global_position = Vector3(0, 0, 14)
	_fire_from_enemy(Vector3.RIGHT)
	_look_for(0.3)
	for step: int in 20:
		mate_senses.tick(TICK)
	mate_senses.teardown()
	assert_true(_percept.has_heard != mate_percept.has_heard, "one investigator per noise")
	assert_true(_percept.has_heard, "the nearer bot is the one that goes")
	assert_lt(_percept.heard_position.distance_to(_enemy.eye_position()), 6.0, "roughly there")
	assert_false(_percept.under_fire, "it was not aimed anywhere near")


func test_a_shot_too_far_away_is_not_heard() -> void:
	_enemy.global_position = Vector3(0, 0, _profile.hearing_range + 20.0)
	_fire_from_enemy(Vector3.RIGHT)
	_look_for(0.3)
	assert_false(_percept.has_heard)


func test_a_teammates_shot_is_not_a_lead() -> void:
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(8, 0, 0)
	)
	autofree(mate)
	var aim := PackedVector3Array([Vector3.LEFT])
	_ctx.events.shot_fired.emit(MATE_ID, &"rifle", mate.eye_position(), aim)
	_look_for(0.3)
	assert_false(_percept.has_heard)
	assert_false(_percept.under_fire)


func test_paint_going_past_counts_as_being_shot_at() -> void:
	_enemy.global_position = Vector3(0, 0, 30)
	var origin: Vector3 = _enemy.eye_position()
	var near_me: Vector3 = _body.chest_position() + Vector3(1.0, 0.0, 0.0)
	_fire_from_enemy((near_me - origin).normalized())
	assert_true(_percept.under_fire)
	assert_eq(_percept.threat_position, origin)
	assert_true(_percept.has_heard, "and now it knows which way to look")
	_look_for(BotHearing.UNDER_FIRE_SECONDS + 0.2)
	assert_false(_percept.under_fire, "the scare wears off")


func test_paint_going_well_wide_is_not_being_shot_at() -> void:
	_enemy.global_position = Vector3(0, 0, 30)
	var origin: Vector3 = _enemy.eye_position()
	var wide: Vector3 = _body.chest_position() + Vector3(4.0, 0.0, 0.0)
	_fire_from_enemy((wide - origin).normalized())
	assert_false(_percept.under_fire)


func _look_for(seconds: float) -> void:
	var steps: int = ceili(seconds / TICK)
	for step: int in steps:
		_senses.tick(TICK)


func _fire_from_enemy(direction: Vector3) -> void:
	var aim := PackedVector3Array([direction])
	_ctx.events.shot_fired.emit(ENEMY_ID, &"rifle", _enemy.eye_position(), aim)
