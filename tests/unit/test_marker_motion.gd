extends GutTest
## MarkerMotion: the small moves of a held marker. Each one happens, points the right way,
## stays small and is over quickly.

const FRAME := 1.0 / 60.0

var _motion: MarkerMotion


func before_each() -> void:
	_motion = MarkerMotion.new()


func test_a_marker_nobody_touches_is_still() -> void:
	_run(0.5)
	assert_true(_motion.is_still())
	assert_eq(_motion.pose(), Transform3D.IDENTITY)


func test_a_shot_kicks_back_and_up_then_recovers_fast() -> void:
	_motion.fire(1.0)
	_run(FRAME)
	assert_gt(_motion.shift.z, 0.03, "back toward the shoulder")
	assert_gt(_motion.shift.y, 0.0, "and up")
	assert_gt(_motion.tilt.x, 0.05, "muzzle up")
	assert_false(_motion.is_still())
	_run(0.35)
	assert_lt(_motion.shift.length(), 0.002, "gone a third of a second later")
	_run(0.4)
	assert_true(_motion.is_still())


func test_a_long_burst_never_piles_the_kick_past_its_limit() -> void:
	for shot: int in 40:
		_motion.fire(1.0)
		_run(0.05)
	assert_lt(_motion.shift.z, MarkerMotion.KICK_BACK * MarkerMotion.KICK_LIMIT + 0.001)
	assert_lt(absf(_motion.tilt.z), 0.1, "and it shakes, it does not roll over")


func test_a_marker_that_kicks_harder_moves_further() -> void:
	var hard := MarkerMotion.new()
	_motion.fire(0.7)
	hard.fire(1.7)
	_motion.step(FRAME, Vector2.ZERO, 0.0, 0.0, true, false, false)
	hard.step(FRAME, Vector2.ZERO, 0.0, 0.0, true, false, false)
	assert_gt(hard.shift.z, _motion.shift.z * 2.0)


func test_turning_right_leaves_the_marker_trailing_left() -> void:
	for frame: int in 20:
		_motion.step(FRAME, Vector2(0.04, 0.0), 0.0, 0.0, true, false, false)
	assert_lt(_motion.shift.x, -0.005)
	assert_lte(absf(_motion.shift.x), MarkerMotion.SWAY_LIMIT + 0.0001, "but never far")
	_run(0.6)
	assert_almost_eq(_motion.shift.x, 0.0, 0.001, "and it catches up when the turn stops")


func test_looking_up_leaves_the_marker_trailing_low() -> void:
	for frame: int in 20:
		_motion.step(FRAME, Vector2(0.0, 0.04), 0.0, 0.0, true, false, false)
	assert_lt(_motion.shift.y, -0.005)


func test_walking_bobs_gently_and_standing_does_not() -> void:
	var lowest: float = 0.0
	var highest: float = 0.0
	for frame: int in 90:
		_motion.step(FRAME, Vector2.ZERO, MarkerMotion.WALK_SPEED, 0.0, true, false, false)
		lowest = minf(lowest, _motion.shift.y)
		highest = maxf(highest, _motion.shift.x)
	assert_lt(lowest, -0.003, "it dips with each step")
	assert_gt(highest, 0.002, "and rocks side to side")
	assert_gt(lowest, -0.02, "but only a little")
	_run(1.2)
	assert_true(_motion.is_still(), "standing still, it settles")


func test_sprinting_tips_the_marker_down_and_across() -> void:
	for frame: int in 40:
		_motion.step(FRAME, Vector2.ZERO, 9.5, 0.0, true, true, false)
	assert_lt(_motion.tilt.x, -0.2, "muzzle down")
	assert_gt(_motion.tilt.y, 0.3, "and swung across the body")
	assert_lt(_motion.shift.y, -0.03)


func test_aiming_tucks_the_marker_in_and_holds_it_steadier() -> void:
	var loose := MarkerMotion.new()
	for frame: int in 40:
		_motion.step(FRAME, Vector2(0.03, 0.0), 0.0, 0.0, true, false, true)
		loose.step(FRAME, Vector2(0.03, 0.0), 0.0, 0.0, true, false, false)
	assert_lt(_motion.shift.x, MarkerMotion.AIM_SHIFT.x * 0.8, "in toward the middle")
	assert_gt(_motion.shift.z, 0.04, "and closer")
	var aim_sway: float = absf(_motion.shift.x - MarkerMotion.AIM_SHIFT.x)
	assert_lt(aim_sway, absf(loose.shift.x) * 0.5, "with less sway than from the hip")


func test_aiming_wins_over_sprinting() -> void:
	for frame: int in 40:
		_motion.step(FRAME, Vector2.ZERO, 9.5, 0.0, true, true, true)
	assert_gt(_motion.tilt.x, -0.05, "the muzzle stays up")


func test_a_reload_leans_the_marker_over_and_ends_with_a_slap_in_exactly_its_time() -> void:
	_motion.start_reload(1.5)
	assert_true(_motion.is_reloading())
	_run(1.5 * 0.4)
	assert_gt(_motion.tilt.z, 0.2, "leant over two fifths of the way through")
	assert_lt(_motion.shift.y, -0.05, "and lowered")
	_run(1.5 * 0.38)
	var before_slap: float = _motion.shift.y
	_run(1.5 * 0.04)
	assert_lt(_motion.shift.y, before_slap - 0.01, "the slap pushes it down")
	_run(1.5 * 0.18 + FRAME)
	assert_almost_eq(_motion.tilt.z, 0.0, 0.01, "upright again when the time is up")
	_motion.end_reload()
	assert_false(_motion.is_reloading())


func test_a_reload_called_off_puts_the_marker_straight_back() -> void:
	_motion.start_reload(2.0)
	_run(0.8)
	assert_gt(_motion.tilt.z, 0.2)
	_motion.end_reload()
	_run(FRAME)
	assert_true(_motion.is_still())
	assert_eq(_motion.pose(), Transform3D.IDENTITY)


func test_nothing_ever_carries_the_marker_far_from_where_it_is_held() -> void:
	var furthest: float = 0.0
	_motion.start_reload(1.0)
	for frame: int in 240:
		if frame % 6 == 0:
			_motion.fire(1.7)
		var turn := Vector2(sin(float(frame) * 0.3), cos(float(frame) * 0.2)) * 0.2
		var sprinting: bool = frame % 80 < 40
		_motion.step(FRAME, turn, 9.5, 7.0, frame % 50 < 30, sprinting, frame % 120 > 90)
		furthest = maxf(furthest, _motion.shift.length())
	assert_lt(furthest, 0.25, "always close to where it is held")


func _run(seconds: float) -> void:
	var frames: int = roundi(seconds / FRAME)
	for frame: int in frames:
		_motion.step(FRAME, Vector2.ZERO, 0.0, 0.0, true, false, false)
