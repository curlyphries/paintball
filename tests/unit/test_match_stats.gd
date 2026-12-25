extends GutTest
## MatchStats: tags, outs, streaks, accuracy and the scoreboard order.

var _stats: MatchStats


func before_each() -> void:
	_stats = MatchStats.new()
	_stats.register(1, "Ana", 0)
	_stats.register(2, "Ben", 1)
	_stats.register(3, "Cy", 1)


func test_register_keeps_name_and_team() -> void:
	var row: Dictionary = _row(2)
	assert_eq(row["name"], "Ben")
	assert_eq(row["team"], 1)


func test_a_fresh_row_is_all_zeros() -> void:
	var row: Dictionary = _row(1)
	for key: String in ["tags", "outs", "shots_fired", "shots_hit", "streak", "best_streak"]:
		assert_eq(row[key], 0, key)


func test_a_tag_counts_for_the_shooter_and_against_the_victim() -> void:
	_stats.record_tag(2, 1)
	assert_eq(_row(1)["tags"], 1)
	assert_eq(_row(1)["outs"], 0)
	assert_eq(_row(2)["outs"], 1)
	assert_eq(_row(2)["tags"], 0)


func test_streak_grows_with_each_tag() -> void:
	_stats.record_tag(2, 1)
	_stats.record_tag(3, 1)
	_stats.record_tag(2, 1)
	assert_eq(_row(1)["streak"], 3)
	assert_eq(_row(1)["best_streak"], 3)


func test_getting_tagged_ends_the_streak_but_keeps_the_best() -> void:
	_stats.record_tag(2, 1)
	_stats.record_tag(3, 1)
	_stats.record_tag(1, 2)
	assert_eq(_row(1)["streak"], 0)
	assert_eq(_row(1)["best_streak"], 2)
	_stats.record_tag(2, 1)
	assert_eq(_row(1)["streak"], 1)
	assert_eq(_row(1)["best_streak"], 2, "a shorter new streak does not replace the best")


func test_tagging_yourself_is_an_out_with_no_credit() -> void:
	_stats.record_tag(1, 1)
	assert_eq(_row(1)["outs"], 1)
	assert_eq(_row(1)["tags"], 0)
	assert_eq(_row(1)["best_streak"], 0)


func test_a_shooter_nobody_registered_gets_no_row() -> void:
	_stats.record_tag(1, 99)
	assert_eq(_row(1)["outs"], 1)
	assert_eq(_stats.scoreboard().size(), 3)


func test_accuracy_is_hits_over_shots_as_a_percentage() -> void:
	for i: int in 4:
		_stats.record_shot_fired(1)
	_stats.record_shot_hit(1)
	assert_almost_eq(_stats.accuracy_percent(1), 25.0, 0.001)


func test_accuracy_never_reads_over_a_hundred() -> void:
	_stats.record_shot_fired(1)
	for hit: int in 3:
		_stats.record_shot_hit(1)
	assert_eq(_stats.accuracy_percent(1), 100.0)


func test_accuracy_is_zero_before_any_shot() -> void:
	assert_eq(_stats.accuracy_percent(1), 0.0)


func test_ratio_is_tags_over_outs() -> void:
	_stats.record_tag(2, 1)
	_stats.record_tag(3, 1)
	_stats.record_tag(2, 1)
	_stats.record_tag(1, 2)
	_stats.record_tag(1, 3)
	assert_almost_eq(_stats.tag_out_ratio(1), 1.5, 0.001)


func test_ratio_is_the_tag_count_when_never_out() -> void:
	_stats.record_tag(2, 1)
	_stats.record_tag(3, 1)
	assert_eq(_stats.tag_out_ratio(1), 2.0)
	assert_eq(_stats.tag_out_ratio(3), 0.0)


func test_scoreboard_is_sorted_by_tags() -> void:
	_stats.record_tag(1, 2)
	_stats.record_tag(1, 2)
	_stats.record_tag(2, 3)
	var expected: Array[int] = [2, 3, 1]
	assert_eq(_board_ids(), expected)


func test_level_on_tags_the_one_with_fewer_outs_is_ahead() -> void:
	_stats.record_tag(2, 1)
	_stats.record_tag(1, 3)
	_stats.record_tag(1, 2)
	# One tag each. Cy has never been out, Ben once, Ana twice.
	var expected: Array[int] = [3, 2, 1]
	assert_eq(_board_ids(), expected)


func test_a_tag_on_a_teammate_earns_nothing() -> void:
	# Ben and Cy are on the same team.
	_stats.record_tag(3, 2)
	assert_eq(_row(2)["tags"], 0)
	assert_eq(_row(3)["outs"], 1)


func test_all_level_goes_by_name() -> void:
	var stats := MatchStats.new()
	stats.register(30, "Cy", 0)
	stats.register(10, "Ben", 0)
	stats.register(20, "Ana", 1)
	var ids: Array[int] = []
	for row: Dictionary in stats.scoreboard():
		ids.append(int(row["id"]))
	var expected: Array[int] = [20, 10, 30]
	assert_eq(ids, expected)


func test_nobody_can_have_a_negative_place_in_the_table() -> void:
	_stats.record_tag(1, 2)
	_stats.record_tag(1, 2)
	var row: Dictionary = _row(1)
	assert_eq(row["tags"], 0)
	assert_eq(row["outs"], 2)
	assert_false(row.has("score"), "there is no separate score to go below zero")


func test_scoreboard_rows_carry_the_worked_out_numbers() -> void:
	_stats.record_shot_fired(1)
	_stats.record_shot_fired(1)
	_stats.record_shot_hit(1)
	_stats.record_tag(2, 1)
	var row: Dictionary = _row(1)
	assert_eq(row["id"], 1)
	assert_almost_eq(float(row["accuracy"]), 50.0, 0.001)
	assert_almost_eq(float(row["ratio"]), 1.0, 0.001)


func test_scoreboard_rows_are_copies() -> void:
	var board: Array[Dictionary] = _stats.scoreboard()
	board[0]["tags"] = 50
	assert_eq(_row(int(board[0]["id"]))["tags"], 0)


func test_top_player_is_the_top_of_the_scoreboard() -> void:
	_stats.record_tag(1, 3)
	_stats.record_tag(2, 3)
	var top: Dictionary = _stats.top_player()
	assert_eq(top["id"], 3)
	assert_eq(top["name"], "Cy")


func test_top_player_of_an_empty_match_is_empty() -> void:
	var stats := MatchStats.new()
	assert_eq(stats.top_player().size(), 0)


func _row(id: int) -> Dictionary:
	for row: Dictionary in _stats.scoreboard():
		if int(row["id"]) == id:
			return row
	return {}


func _board_ids() -> Array[int]:
	var ids: Array[int] = []
	for row: Dictionary in _stats.scoreboard():
		ids.append(int(row["id"]))
	return ids


func test_the_longest_tag_is_kept_for_the_shooter() -> void:
	_stats.record_tag(2, 1, 12.5)
	_stats.record_tag(3, 1, 31.0)
	_stats.record_tag(2, 1, 8.0)
	assert_almost_eq(float(_row(1)["longest_tag"]), 31.0, 0.001)
	assert_eq(float(_row(2)["longest_tag"]), 0.0)
