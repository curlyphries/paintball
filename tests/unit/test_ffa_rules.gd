extends GutTest
## FfaRules: everyone for themselves, the top scorer wins whatever their id is.

## Odd ids on purpose: nothing may assume the winner is id 0 or 1.
const ANA := 7
const BEN := 42
const BOT := 100

var _config: ModeConfig
var _roster: TeamRoster
var _scores: ScoreKeeper
var _rules: FfaRules


func before_each() -> void:
	_config = ModeConfig.new()
	_config.kind = ModeConfig.Kind.FREE_FOR_ALL
	_config.score_to_win = 0
	_roster = TeamRoster.new()
	for id: int in [ANA, BEN, BOT]:
		_roster.add_team(id, "Solo %d" % id, Color.WHITE)
		_roster.add_member(id, id, id == BOT, "Solo %d" % id)
	_scores = ScoreKeeper.new()
	_rules = FfaRules.new()
	_rules.setup(_config, _roster, _scores)


func test_a_tag_is_a_point_for_the_shooter() -> void:
	_rules.on_tagged(ANA, BEN)
	assert_eq(_scores.team_points(BEN), 1)
	assert_eq(_scores.personal(BEN), 1)
	assert_eq(_scores.team_points(ANA), 0)


func test_winner_is_the_top_scorer_whatever_their_id() -> void:
	_rules.on_tagged(ANA, BEN)
	_rules.on_tagged(BOT, BEN)
	_rules.on_tagged(ANA, BEN)
	_rules.on_tagged(BEN, BOT)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), BEN)


func test_a_bot_can_win() -> void:
	_rules.on_tagged(ANA, BOT)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), BOT)


func test_undecided_until_the_clock_runs_out() -> void:
	_rules.on_tagged(ANA, BEN)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)


func test_level_top_scores_on_the_clock_are_a_tie() -> void:
	_rules.on_tagged(ANA, BEN)
	_rules.on_tagged(BEN, ANA)
	_rules.on_clock_expired()
	assert_eq(_rules.match_result(), ModeRules.TIE)


func test_score_to_win_ends_it_early_when_set() -> void:
	_config.score_to_win = 2
	_rules.on_tagged(ANA, BOT)
	assert_eq(_rules.match_result(), ModeRules.UNDECIDED)
	_rules.on_tagged(BEN, BOT)
	assert_eq(_rules.match_result(), BOT)


func test_everyone_can_tag_everyone_else() -> void:
	for victim: int in _roster.all_members():
		for shooter: int in _roster.all_members():
			assert_eq(_rules.can_tag(victim, shooter), victim != shooter)


func test_can_tag_ignores_teams_entirely() -> void:
	var shared := TeamRoster.new()
	shared.add_team(0, "Shared", Color.WHITE)
	shared.add_member(1, 0, false, "A")
	shared.add_member(2, 0, false, "B")
	_rules.setup(_config, shared, _scores)
	assert_true(_rules.can_tag(1, 2))


func test_self_tag_scores_nothing() -> void:
	_rules.on_tagged(ANA, ANA)
	assert_eq(_scores.top_team_points(), 0)
	assert_eq(_scores.personal(ANA), 0)


func test_tag_by_someone_not_in_the_match_scores_nothing() -> void:
	_rules.on_tagged(ANA, 555)
	assert_eq(_scores.top_team_points(), 0)
	assert_eq(_scores.personal(555), 0)
