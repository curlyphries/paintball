extends GutTest
## MatchClock: counts a match down and says when time is up.

var _clock: MatchClock
var _ticks: Array[int]


func before_each() -> void:
	_clock = MatchClock.new()
	_ticks = []
	_clock.second_ticked.connect(func(seconds_left: int) -> void: _ticks.append(seconds_left))


func test_start_sets_the_time() -> void:
	_clock.start(90)
	assert_true(_clock.limited)
	assert_eq(_clock.seconds_left, 90.0)
	assert_false(_clock.has_expired())


func test_advance_counts_down() -> void:
	_clock.start(10)
	_clock.advance(1.5)
	assert_almost_eq(_clock.seconds_left, 8.5, 0.0001)
	_clock.advance(2.5)
	assert_almost_eq(_clock.seconds_left, 6.0, 0.0001)


func test_second_ticked_reports_each_whole_second_once() -> void:
	_clock.start(3)
	for i: int in 6:
		_clock.advance(0.5)
	var expected: Array[int] = [3, 2, 1, 0]
	assert_eq(_ticks, expected)


func test_second_ticked_skips_seconds_on_a_big_step() -> void:
	_clock.start(10)
	_clock.advance(0.25)
	_clock.advance(4.0)
	var expected: Array[int] = [10, 6]
	assert_eq(_ticks, expected)


func test_expired_fires_once() -> void:
	watch_signals(_clock)
	_clock.start(2)
	_clock.advance(1.0)
	assert_signal_not_emitted(_clock, "expired")
	_clock.advance(1.0)
	_clock.advance(1.0)
	_clock.advance(1.0)
	assert_signal_emit_count(_clock, "expired", 1)
	assert_true(_clock.has_expired())


func test_time_never_goes_below_zero() -> void:
	_clock.start(2)
	_clock.advance(50.0)
	assert_eq(_clock.seconds_left, 0.0)
	assert_true(_clock.has_expired())


func test_no_ticks_after_expiry() -> void:
	_clock.start(1)
	_clock.advance(1.0)
	var ticks_at_expiry: int = _ticks.size()
	_clock.advance(1.0)
	assert_eq(_ticks.size(), ticks_at_expiry)


func test_limit_zero_never_expires() -> void:
	watch_signals(_clock)
	_clock.start(0)
	_clock.advance(1000.0)
	assert_false(_clock.limited)
	assert_false(_clock.has_expired())
	assert_signal_not_emitted(_clock, "expired")
	assert_signal_not_emitted(_clock, "second_ticked")


func test_start_again_after_expiry_runs_a_fresh_clock() -> void:
	watch_signals(_clock)
	_clock.start(1)
	_clock.advance(1.0)
	_clock.start(5)
	assert_false(_clock.has_expired())
	assert_eq(_clock.seconds_left, 5.0)
	_clock.advance(5.0)
	assert_signal_emit_count(_clock, "expired", 2)


func test_a_clock_that_was_never_started_does_nothing() -> void:
	watch_signals(_clock)
	_clock.advance(10.0)
	assert_false(_clock.has_expired())
	assert_signal_not_emitted(_clock, "expired")


func test_format_shows_minutes_and_seconds() -> void:
	assert_eq(MatchClock.format(0), "00:00")
	assert_eq(MatchClock.format(5), "00:05")
	assert_eq(MatchClock.format(65), "01:05")
	assert_eq(MatchClock.format(300), "05:00")
	assert_eq(MatchClock.format(3599), "59:59")


func test_format_treats_negative_time_as_zero() -> void:
	assert_eq(MatchClock.format(-7), "00:00")
