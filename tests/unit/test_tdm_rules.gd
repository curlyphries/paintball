extends GutTest
## TdmRules: a tag on an enemy is a point, first to the target or ahead on the clock wins.

const RED := 0
const BLUE := 1
## Red has combatants 1 and 2. Blue has 3 and 4.
const RED_A := 1
const RED_B := 2
const BLUE_A := 3
const BLUE_B := 4

var _config: ModeConfig
var _roster: TeamRoster
var _scores: ScoreKeeper
var _rules: TdmRules


func before_each() -> void:
	_config = ModeConfig.new()
	_config.kind = ModeConfig.Kind.TEAM_DEATHMATCH
	_config.score_to_win = 10
	_config.friendly_fire = false
	_roster = TeamRoster.new()
	_roster.add_team(RED, "Red", Color.RED)
	_roster.add_team(BLUE, "Blue", Color.BLUE)
	_roster.add_member(RED_A, RED, false, "Ana")
	_roster.add_member(RED_B, RED, true, "Splat")
	_roster.add_member(BLUE_A, BLUE, true, "Dodge")
	_roster.add_member(BLUE_B, BLUE, true, "Pod")
	_scores = ScoreKeeper.new()
	_rules = TdmRules.new()
	_rules.setup(_config, _roster, _scores)


func test_setup_starts_every_team_on_zero() -> void:
	_scores.add_team_points(RED, 5)
	_rules.setup(_config, _roster, _scores)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)


func test_enemy_tag_is_a_point_for_the_shooters_team() -> void:
	_rules.on_tagged(BLUE_A, RED_A)
	assert_eq(_scores.team_points(RED), 1)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_scores.personal(RED_A), 1)


func test_points_follow_the_shooter_not_a_fixed_side() -> void:
	_rules.on_tagged(RED_B, BLUE_B)
	_rules.on_tagged(RED_A, BLUE_B)
	assert_eq(_scores.team_points(BLUE), 2)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.personal(BLUE_B), 2)


func test_teammate_tag_scores_nothing() -> void:
	_rules.on_tagged(RED_B, RED_A)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_scores.personal(RED_A), 0)


func test_self_tag_scores_nothing() -> void:
	_rules.on_tagged(RED_A, RED_A)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.team_points(BLUE), 0)


func test_tag_by_someone_not_in_the_match_scores_nothing() -> void:
	_rules.on_tagged(RED_A, 99)
	assert_eq(_scores.top_team_points(), 0)


func test_can_tag_an_enemy() -> void:
	assert_true(_rules.can_tag(BLUE_A, RED_A))
	assert_true(_rules.can_tag(RED_A, BLUE_A))


func test_cannot_tag_yourself() -> void:
	assert_false(_rules.can_tag(RED_A, RED_A))
	_config.friendly_fire = true
	assert_false(_rules.can_tag(RED_A, RED_A), "not even with friendly fire on")


func test_cannot_tag_a_teammate_without_friendly_fire() -> void:
	assert_false(_rules.can_tag(RED_B, RED_A))


func test_can_tag_a_teammate_with_friendly_fire() -> void:
	_config.friendly_fire = true
	assert_true(_rules.can_tag(RED_B, RED_A))


func test_undecided_while_below_the_target() -> void:
	_tag_blue(9)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)


func test_win_at_score_to_win() -> void:
	_tag_blue(10)
	assert_eq(_scores.team_points(RED), 10)
	assert_eq(_rules.match_result(), RED)


func test_the_other_side_can_win_too() -> void:
	_config.score_to_win = 2
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_tagged(RED_B, BLUE_A)
	assert_eq(_rules.match_result(), BLUE)


func test_leader_wins_when_the_clock_runs_out() -> void:
	_tag_blue(3)
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), RED)


func test_level_scores_on_the_clock_are_a_tie() -> void:
	_rules.on_tagged(BLUE_A, RED_A)
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), ModeRules.TIE)


func test_nil_nil_on_the_clock_is_a_tie() -> void:
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), ModeRules.TIE)


func test_score_to_win_zero_leaves_it_to_the_clock() -> void:
	_config.score_to_win = 0
	_tag_blue(25)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), RED)


func test_tdm_never_decides_a_round() -> void:
	_tag_blue(10)
	assert_eq(_rules.round_result(), ModeRules.UNDECIDED)


func test_respawn_policy_comes_from_the_config() -> void:
	_config.respawn_policy = ModeConfig.RespawnPolicy.TIMED
	assert_eq(_rules.respawn_policy(), ModeConfig.RespawnPolicy.TIMED)
	_config.respawn_policy = ModeConfig.RespawnPolicy.NONE
	assert_eq(_rules.respawn_policy(), ModeConfig.RespawnPolicy.NONE)


func test_a_tagged_body_comes_back_or_stays_out_and_there_is_no_third_rule() -> void:
	assert_eq(ModeConfig.RespawnPolicy.size(), 2)
	assert_eq(ModeConfig.new().respawn_policy, ModeConfig.RespawnPolicy.TIMED, "the usual rule")
	var catalog: GameCatalog = GameCatalog.load_default()
	for config: ModeConfig in catalog.modes:
		var stays_out: bool = config.key == &"elimination"
		var wanted: ModeConfig.RespawnPolicy = ModeConfig.RespawnPolicy.TIMED
		if stays_out:
			wanted = ModeConfig.RespawnPolicy.NONE
		assert_eq(config.respawn_policy, wanted, String(config.key))


func test_role_for_slot_walks_the_mix_and_loops() -> void:
	_config.bot_role_mix = [&"roamer", &"defender", &"flanker"]
	assert_eq(_rules.role_for_slot(0), &"roamer")
	assert_eq(_rules.role_for_slot(1), &"defender")
	assert_eq(_rules.role_for_slot(2), &"flanker")
	assert_eq(_rules.role_for_slot(3), &"roamer")


func test_role_for_slot_falls_back_to_roamer() -> void:
	_config.bot_role_mix = []
	assert_eq(_rules.role_for_slot(4), &"roamer")


func test_tie_and_undecided_are_different_and_never_a_team_id() -> void:
	assert_ne(ModeRules.TIE, ModeRules.UNDECIDED)
	assert_lt(ModeRules.TIE, 0)
	assert_lt(ModeRules.UNDECIDED, 0)


## Red tags a Blue combatant this many times.
func _tag_blue(times: int) -> void:
	for i: int in times:
		_rules.on_tagged(BLUE_A if i % 2 == 0 else BLUE_B, RED_A)
