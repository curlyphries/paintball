extends GutTest
## EliminationRules: last team standing takes the round, first to rounds_to_win takes the match.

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
var _rules: EliminationRules


func before_each() -> void:
	_config = ModeConfig.new()
	_config.kind = ModeConfig.Kind.ELIMINATION
	_config.rounds_to_win = 2
	_config.score_to_win = 0
	_roster = TeamRoster.new()
	_roster.add_team(RED, "Red", Color.RED)
	_roster.add_team(BLUE, "Blue", Color.BLUE)
	_roster.add_member(RED_A, RED, false, "Ana")
	_roster.add_member(RED_B, RED, true, "Splat")
	_roster.add_member(BLUE_A, BLUE, true, "Dodge")
	_roster.add_member(BLUE_B, BLUE, true, "Pod")
	_scores = ScoreKeeper.new()
	_rules = EliminationRules.new()
	_rules.setup(_config, _roster, _scores)


func test_nobody_respawns_whatever_the_config_says() -> void:
	_config.respawn_policy = ModeConfig.RespawnPolicy.TIMED
	assert_eq(_rules.respawn_policy(), ModeConfig.RespawnPolicy.NONE)


func test_round_start_puts_everyone_in_play() -> void:
	_start_round()
	var expected: Array[int] = [RED_A, RED_B, BLUE_A, BLUE_B]
	assert_eq(_rules.alive_ids(), expected)
	assert_eq(_rules.round_result(), ModeRules.UNDECIDED)


func test_alive_ids_are_sorted_whatever_order_they_came_in() -> void:
	var shuffled: Array[int] = [BLUE_B, RED_A, BLUE_A, RED_B]
	_rules.on_round_started(shuffled)
	var expected: Array[int] = [RED_A, RED_B, BLUE_A, BLUE_B]
	assert_eq(_rules.alive_ids(), expected)


func test_a_tag_takes_the_victim_out_of_alive_ids() -> void:
	_start_round()
	_rules.on_tagged(BLUE_A, RED_A)
	var expected: Array[int] = [RED_A, RED_B, BLUE_B]
	assert_eq(_rules.alive_ids(), expected)
	assert_eq(_rules.round_result(), ModeRules.UNDECIDED, "Blue still has one standing")
	assert_eq(_scores.personal(RED_A), 1)
	assert_eq(_scores.team_points(RED), 0, "no round point until the round is won")


func test_last_team_standing_takes_the_round() -> void:
	_start_round()
	_rules.on_tagged(BLUE_A, RED_A)
	_rules.on_tagged(RED_B, BLUE_B)
	_rules.on_tagged(BLUE_B, RED_A)
	assert_eq(_rules.round_result(), RED)
	assert_eq(_scores.team_points(RED), 1)
	assert_eq(_scores.team_points(BLUE), 0)


func test_either_team_can_take_a_round() -> void:
	_start_round()
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_tagged(RED_B, BLUE_B)
	assert_eq(_rules.round_result(), BLUE)
	assert_eq(_scores.team_points(BLUE), 1)


func test_nobody_left_standing_is_a_tie_with_no_point() -> void:
	# One left on each side, and the two tags land in the same moment.
	_start_round()
	_rules.on_tagged(RED_B, BLUE_B)
	_rules.on_tagged(BLUE_B, RED_A)
	_rules._alive.erase(RED_A)
	_rules._alive.erase(BLUE_A)
	_rules.on_clock_expired()
	assert_eq(_rules.alive_ids().size(), 0)
	assert_eq(_rules.round_result(), ModeRules.TIE)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.team_points(BLUE), 0)


func test_a_round_with_only_one_side_in_it_is_over_before_it_starts() -> void:
	var in_play: Array[int] = [RED_A]
	_rules.on_round_started(in_play)
	assert_eq(_rules.round_result(), RED)
	assert_eq(_scores.team_points(RED), 1)


func test_tags_after_the_round_is_decided_change_nothing() -> void:
	_start_round()
	_wipe_blue()
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_tagged(RED_B, BLUE_A)
	assert_eq(_rules.round_result(), RED)
	assert_eq(_scores.team_points(RED), 1)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_scores.personal(BLUE_A), 0)


func test_tagging_someone_already_out_changes_nothing() -> void:
	_start_round()
	_rules.on_tagged(BLUE_A, RED_A)
	_rules.on_tagged(BLUE_A, RED_A)
	assert_eq(_scores.personal(RED_A), 1)
	assert_eq(_rules.alive_ids().size(), 3)


func test_teammate_tag_takes_them_out_but_earns_nothing() -> void:
	_start_round()
	_rules.on_tagged(RED_B, RED_A)
	var expected: Array[int] = [RED_A, BLUE_A, BLUE_B]
	assert_eq(_rules.alive_ids(), expected)
	assert_eq(_scores.personal(RED_A), 0)


func test_a_new_round_brings_everyone_back() -> void:
	_start_round()
	_wipe_blue()
	_start_round()
	assert_eq(_rules.alive_ids().size(), 4)
	assert_eq(_rules.round_result(), ModeRules.UNDECIDED)
	assert_eq(_scores.team_points(RED), 1, "round points carry over")


func test_match_is_undecided_before_rounds_to_win() -> void:
	_start_round()
	_wipe_blue()
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)


func test_match_ends_at_rounds_to_win() -> void:
	_start_round()
	_wipe_blue()
	_start_round()
	_wipe_blue()
	assert_eq(_scores.team_points(RED), 2)
	assert_eq(_rules.match_result(), RED)


func test_a_split_series_goes_to_whoever_gets_there_first() -> void:
	_start_round()
	_wipe_blue()
	_start_round()
	_wipe_red()
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)
	_start_round()
	_wipe_red()
	assert_eq(_rules.match_result(), BLUE)


func test_round_clock_expiry_gives_the_round_to_the_bigger_side() -> void:
	_start_round()
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_clock_expired()
	assert_eq(_rules.round_result(), BLUE)
	assert_eq(_scores.team_points(BLUE), 1)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED, "one round is not the match")


func test_round_clock_expiry_with_level_sides_is_a_tie() -> void:
	_start_round()
	_rules.on_clock_expired()
	assert_eq(_rules.round_result(), ModeRules.TIE)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)


func test_round_clock_expiry_after_the_round_was_decided_changes_nothing() -> void:
	_start_round()
	_wipe_red()
	_rules.on_clock_expired()
	assert_eq(_rules.round_result(), BLUE)
	assert_eq(_scores.team_points(BLUE), 1)


func _start_round() -> void:
	_rules.on_round_started(_roster.all_members())


func _wipe_blue() -> void:
	_rules.on_tagged(BLUE_A, RED_A)
	_rules.on_tagged(BLUE_B, RED_A)


func _wipe_red() -> void:
	_rules.on_tagged(RED_A, BLUE_A)
	_rules.on_tagged(RED_B, BLUE_A)
