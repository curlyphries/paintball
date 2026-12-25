extends GutTest
## LookInput: dead zone, response curve, sensitivity, invert, zoom and the mouse-plus-stick merge.

const TOLERANCE := 0.0001

var _look: LookInput


func before_each() -> void:
	_look = LookInput.new()
	_look.settings = LookSettings.new()
	_look.settings.stick_dead_zone = 0.15
	_look.settings.stick_curve = 2.0
	_look.settings.stick_sensitivity_x = 3.0
	_look.settings.stick_sensitivity_y = 2.0
	_look.settings.mouse_sensitivity = 0.002
	_look.settings.zoom_multiplier = 0.5


func test_stick_inside_the_dead_zone_does_nothing() -> void:
	assert_eq(LookInput.shape_stick(_look.settings, Vector2(0.1, -0.1)), Vector2.ZERO)
	_look.inject_stick(Vector2(0.14, 0.0))
	assert_false(_look.is_stick_active(), "0.14 is drift, not a push")
	assert_eq(_look.take(1.0, 75.0, false, 1.0), Vector2.ZERO)


func test_full_tilt_gives_full_rate() -> void:
	var shaped: Vector2 = LookInput.shape_stick(_look.settings, Vector2(1.0, 0.0))
	assert_almost_eq(shaped.x, 1.0, TOLERANCE)
	assert_almost_eq(shaped.y, 0.0, TOLERANCE)


func test_curve_squares_the_tilt_past_the_dead_zone() -> void:
	# 0.575 is half way between the dead zone (0.15) and full tilt, and 0.5 squared is 0.25.
	var shaped: Vector2 = LookInput.shape_stick(_look.settings, Vector2(0.575, 0.0))
	assert_almost_eq(shaped.x, 0.25, TOLERANCE)
	_look.settings.stick_curve = 1.0
	shaped = LookInput.shape_stick(_look.settings, Vector2(0.575, 0.0))
	assert_almost_eq(shaped.x, 0.5, TOLERANCE, "a curve of 1 is a straight line")


func test_shape_matches_look_settings_shape_axis_on_one_axis() -> void:
	for raw: float in [-1.0, -0.6, -0.2, 0.0, 0.16, 0.5, 0.9]:
		var shaped: Vector2 = LookInput.shape_stick(_look.settings, Vector2(raw, 0.0))
		assert_almost_eq(shaped.x, _look.settings.shape_axis(raw), TOLERANCE, "raw %s" % raw)


func test_diagonal_push_keeps_its_direction_and_never_exceeds_one() -> void:
	var shaped: Vector2 = LookInput.shape_stick(_look.settings, Vector2(1.0, 1.0))
	assert_almost_eq(shaped.length(), 1.0, TOLERANCE, "a corner push is clamped to full tilt")
	assert_almost_eq(shaped.x, shaped.y, TOLERANCE)
	# A small diagonal that a per-axis dead zone would swallow still counts as a push.
	var small: Vector2 = LookInput.shape_stick(_look.settings, Vector2(0.14, 0.14))
	assert_gt(small.length(), 0.0, "the dead zone is a circle, not a cross")


func test_stick_right_turns_right_and_stick_up_looks_up() -> void:
	_look.inject_stick(Vector2(1.0, 0.0))
	var turn: Vector2 = _look.take(0.5, 75.0, false, 1.0)
	assert_almost_eq(turn.x, -1.5, TOLERANCE, "right is negative yaw: 3 rad/s for half a second")
	assert_almost_eq(turn.y, 0.0, TOLERANCE)
	_look.inject_stick(Vector2(0.0, -1.0))
	turn = _look.take(0.5, 75.0, false, 1.0)
	assert_almost_eq(
		turn.y, 1.0, TOLERANCE, "stick up is positive pitch: 2 rad/s for half a second"
	)


func test_invert_y_flips_the_stick_pitch_only() -> void:
	_look.settings.invert_y = true
	_look.inject_stick(Vector2(1.0, -1.0).normalized())
	var turn: Vector2 = _look.take(1.0, 75.0, false, 1.0)
	assert_lt(turn.y, 0.0, "inverted: stick up looks down")
	assert_lt(turn.x, 0.0, "yaw is not inverted")


func test_zoom_and_aim_slowdown_multiply_stick_speed() -> void:
	_look.inject_stick(Vector2(1.0, 0.0))
	assert_almost_eq(_look.stick_velocity(false, 1.0).x, -3.0, TOLERANCE)
	assert_almost_eq(_look.stick_velocity(true, 1.0).x, -1.5, TOLERANCE, "zoom multiplier 0.5")
	assert_almost_eq(_look.stick_velocity(false, 0.6).x, -1.8, TOLERANCE, "slowdown 0.6")
	assert_almost_eq(_look.stick_velocity(true, 0.6).x, -0.9, TOLERANCE, "both")


func test_mouse_travel_becomes_radians() -> void:
	_look.add_mouse_motion(Vector2(100.0, -50.0))
	var turn: Vector2 = _look.take(0.016, 75.0, false, 1.0)
	assert_almost_eq(turn.x, -0.2, TOLERANCE, "100 px right at 0.002 rad/px")
	assert_almost_eq(turn.y, 0.1, TOLERANCE, "50 px up looks up")


func test_mouse_sensitivity_scales_with_field_of_view() -> void:
	_look.add_mouse_motion(Vector2(100.0, 0.0))
	var zoomed: Vector2 = _look.take(0.016, 30.0, true, 1.0)
	assert_almost_eq(
		zoomed.x, -0.2 * 30.0 / 75.0, TOLERANCE, "slower when zoomed in: sens * fov / 75"
	)


func test_mouse_is_not_touched_by_zoom_multiplier_or_slowdown() -> void:
	_look.add_mouse_motion(Vector2(100.0, 0.0))
	var turn: Vector2 = _look.take(0.016, 75.0, true, 0.6)
	assert_almost_eq(turn.x, -0.2, TOLERANCE, "those two are stick-only")


func test_mouse_and_stick_add_together() -> void:
	_look.add_mouse_motion(Vector2(100.0, 0.0))
	_look.inject_stick(Vector2(1.0, 0.0))
	var turn: Vector2 = _look.take(0.1, 75.0, false, 1.0)
	assert_almost_eq(turn.x, -0.2 - 0.3, TOLERANCE)


func test_take_uses_up_the_mouse_and_preview_does_not() -> void:
	_look.add_mouse_motion(Vector2(10.0, 0.0))
	var first: Vector2 = _look.preview(0.0, 75.0, false, 1.0)
	var second: Vector2 = _look.preview(0.0, 75.0, false, 1.0)
	assert_eq(first, second, "preview leaves the travel waiting")
	assert_almost_eq(_look.take(0.0, 75.0, false, 1.0).x, -0.02, TOLERANCE)
	assert_eq(_look.take(0.0, 75.0, false, 1.0), Vector2.ZERO, "take used it up")


func test_clear_drops_waiting_mouse_travel() -> void:
	_look.add_mouse_motion(Vector2(500.0, 500.0))
	_look.clear()
	assert_eq(_look.take(0.016, 75.0, false, 1.0), Vector2.ZERO)


func test_no_pad_and_no_injected_stick_reads_zero() -> void:
	_look.pad_device = -1
	assert_eq(_look.raw_stick(), Vector2.ZERO)
	_look.inject_stick(Vector2(0.4, 0.2))
	assert_eq(_look.raw_stick(), Vector2(0.4, 0.2))
	_look.clear_injected_stick()
	assert_eq(_look.raw_stick(), Vector2.ZERO)
