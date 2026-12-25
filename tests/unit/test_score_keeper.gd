extends GutTest
## ScoreKeeper: team points, personal tags, who is ahead.

const RED := 0
const BLUE := 1

var _scores: ScoreKeeper


func before_each() -> void:
	_scores = ScoreKeeper.new()
	var teams: Array[int] = [RED, BLUE]
	_scores.reset(teams)


func test_reset_starts_every_team_on_zero() -> void:
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_scores.top_team_points(), 0)


func test_team_points_add_up() -> void:
	_scores.add_team_points(RED, 1)
	_scores.add_team_points(RED, 2)
	_scores.add_team_points(BLUE, 1)
	assert_eq(_scores.team_points(RED), 3)
	assert_eq(_scores.team_points(BLUE), 1)
	assert_eq(_scores.top_team_points(), 3)


func test_personal_points_add_up() -> void:
	_scores.add_personal(7, 1)
	_scores.add_personal(7, 1)
	assert_eq(_scores.personal(7), 2)


func test_unknown_ids_score_zero() -> void:
	assert_eq(_scores.team_points(9), 0)
	assert_eq(_scores.personal(9), 0)


func test_reset_wipes_old_points() -> void:
	_scores.add_team_points(RED, 4)
	_scores.add_personal(7, 4)
	var teams: Array[int] = [RED, BLUE]
	_scores.reset(teams)
	assert_eq(_scores.team_points(RED), 0)
	assert_eq(_scores.personal(7), 0)


func test_leader_is_the_team_with_most_points() -> void:
	_scores.add_team_points(BLUE, 2)
	_scores.add_team_points(RED, 1)
	assert_eq(_scores.leader(), BLUE)


func test_level_scores_are_a_tie() -> void:
	_scores.add_team_points(RED, 3)
	_scores.add_team_points(BLUE, 3)
	assert_eq(_scores.leader(), ScoreKeeper.TIE)


func test_nil_nil_is_a_tie() -> void:
	assert_eq(_scores.leader(), ScoreKeeper.TIE)


func test_a_tie_below_the_top_does_not_hide_the_leader() -> void:
	var teams: Array[int] = [0, 1, 2]
	_scores.reset(teams)
	_scores.add_team_points(0, 1)
	_scores.add_team_points(1, 1)
	_scores.add_team_points(2, 5)
	assert_eq(_scores.leader(), 2)


func test_three_way_top_score_is_a_tie() -> void:
	var teams: Array[int] = [0, 1, 2]
	_scores.reset(teams)
	_scores.add_team_points(0, 2)
	_scores.add_team_points(1, 2)
	_scores.add_team_points(2, 1)
	assert_eq(_scores.leader(), ScoreKeeper.TIE)


func test_tie_is_not_a_team_id_or_no_team() -> void:
	assert_lt(ScoreKeeper.TIE, 0)
	assert_ne(ScoreKeeper.TIE, TeamRoster.NO_TEAM)


func test_snapshot_round_trip() -> void:
	_scores.add_team_points(RED, 4)
	_scores.add_team_points(BLUE, 2)
	_scores.add_personal(1, 3)
	_scores.add_personal(100, 1)
	var copy := ScoreKeeper.new()
	copy.apply_snapshot(_scores.snapshot())
	assert_eq(copy.team_points(RED), 4)
	assert_eq(copy.team_points(BLUE), 2)
	assert_eq(copy.personal(1), 3)
	assert_eq(copy.personal(100), 1)
	assert_eq(copy.leader(), RED)
	assert_eq(copy.snapshot(), _scores.snapshot())


func test_snapshot_is_a_copy() -> void:
	_scores.add_team_points(RED, 4)
	var data: Dictionary = _scores.snapshot()
	var teams: Dictionary = data["teams"]
	teams[RED] = 99
	assert_eq(_scores.team_points(RED), 4)


func test_apply_snapshot_replaces_what_was_there() -> void:
	_scores.add_team_points(BLUE, 9)
	_scores.add_personal(5, 9)
	_scores.apply_snapshot({"teams": {RED: 1}, "personal": {}})
	assert_eq(_scores.team_points(RED), 1)
	assert_eq(_scores.team_points(BLUE), 0)
	assert_eq(_scores.personal(5), 0)


func test_apply_snapshot_accepts_text_keys() -> void:
	_scores.apply_snapshot({"teams": {"0": 2, "1": 5}, "personal": {"12": 5}})
	assert_eq(_scores.team_points(RED), 2)
	assert_eq(_scores.team_points(BLUE), 5)
	assert_eq(_scores.personal(12), 5)


func test_changed_fires_on_every_kind_of_update() -> void:
	watch_signals(_scores)
	_scores.add_team_points(RED, 1)
	assert_signal_emit_count(_scores, "changed", 1)
	_scores.add_personal(1, 1)
	assert_signal_emit_count(_scores, "changed", 2)
	_scores.apply_snapshot(_scores.snapshot())
	assert_signal_emit_count(_scores, "changed", 3)
	var teams: Array[int] = [RED, BLUE]
	_scores.reset(teams)
	assert_signal_emit_count(_scores, "changed", 4)


func test_reading_scores_does_not_fire_changed() -> void:
	watch_signals(_scores)
	_scores.team_points(RED)
	_scores.personal(1)
	_scores.leader()
	_scores.top_team_points()
	_scores.snapshot()
	assert_signal_not_emitted(_scores, "changed")
