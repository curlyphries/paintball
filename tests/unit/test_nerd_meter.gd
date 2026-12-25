extends GutTest
## NerdMeter: the numbers on the nerd stats panel.

var _meter: NerdMeter


func before_each() -> void:
	_meter = NerdMeter.new()


func test_nothing_to_say_before_two_samples() -> void:
	assert_eq(_meter.shots_per_second(), 0.0)
	assert_eq(_meter.accuracy_percent(), -1.0)
	_meter.sample(0.0, 10, 2)
	assert_eq(_meter.shots_per_second(), 0.0)
	assert_eq(_meter.accuracy_percent(), -1.0)


func test_shots_a_second_and_accuracy_over_the_window() -> void:
	_meter.sample(10.0, 100, 20)
	_meter.sample(11.0, 108, 22)
	_meter.sample(12.0, 116, 24)
	assert_almost_eq(_meter.shots_per_second(), 8.0, 0.001)
	assert_almost_eq(_meter.accuracy_percent(), 25.0, 0.001)


func test_old_shots_fall_out_of_the_window() -> void:
	_meter.sample(0.0, 0, 0)
	_meter.sample(1.0, 50, 50)
	for second: int in range(2, 12):
		_meter.sample(float(second), 50, 50)
	assert_eq(_meter.shots_per_second(), 0.0, "the burst was more than five seconds ago")
	assert_eq(_meter.accuracy_percent(), -1.0, "no shots lately, so no accuracy to show")


func test_no_shots_in_the_window_shows_no_accuracy() -> void:
	_meter.sample(0.0, 30, 3)
	_meter.sample(1.0, 30, 3)
	assert_eq(_meter.accuracy_percent(), -1.0)


func test_reset_forgets_everything() -> void:
	_meter.sample(0.0, 0, 0)
	_meter.sample(1.0, 9, 9)
	_meter.reset()
	assert_eq(_meter.shots_per_second(), 0.0)


func test_frame_time_and_speed() -> void:
	assert_almost_eq(NerdMeter.frame_ms(60.0), 16.667, 0.001)
	assert_eq(NerdMeter.frame_ms(0.0), 0.0)
	assert_almost_eq(NerdMeter.ground_speed(Vector3(3.0, -20.0, 4.0)), 5.0, 0.001)
