extends GutTest
## LookSettings.shape_axis: dead zone, sign, response curve and clamping for a stick axis.

const CLOSE := 0.0001

var _look: LookSettings


func before_each() -> void:
	_look = LookSettings.new()
	_look.stick_dead_zone = 0.2
	_look.stick_curve = 2.0


func test_centre_is_zero() -> void:
	assert_eq(_look.shape_axis(0.0), 0.0)


func test_tilt_inside_the_dead_zone_is_ignored() -> void:
	assert_eq(_look.shape_axis(0.1), 0.0)
	assert_eq(_look.shape_axis(-0.1), 0.0)
	assert_eq(_look.shape_axis(0.19), 0.0)


func test_tilt_exactly_on_the_dead_zone_edge_is_ignored() -> void:
	assert_eq(_look.shape_axis(0.2), 0.0)
	assert_eq(_look.shape_axis(-0.2), 0.0)


func test_output_starts_from_zero_just_past_the_dead_zone() -> void:
	var just_past: float = _look.shape_axis(0.21)
	assert_gt(just_past, 0.0)
	assert_lt(just_past, 0.01, "no jump when the stick leaves the dead zone")


func test_sign_follows_the_stick() -> void:
	assert_gt(_look.shape_axis(0.6), 0.0)
	assert_lt(_look.shape_axis(-0.6), 0.0)


func test_left_and_right_are_mirror_images() -> void:
	for raw: float in [0.25, 0.5, 0.75, 1.0]:
		assert_almost_eq(_look.shape_axis(-raw), -_look.shape_axis(raw), CLOSE)


func test_full_tilt_is_full_speed() -> void:
	assert_almost_eq(_look.shape_axis(1.0), 1.0, CLOSE)
	assert_almost_eq(_look.shape_axis(-1.0), -1.0, CLOSE)


func test_linear_curve_rescales_the_live_range() -> void:
	_look.stick_curve = 1.0
	# 0.6 is half way between the 0.2 dead zone and full tilt.
	assert_almost_eq(_look.shape_axis(0.6), 0.5, CLOSE)
	assert_almost_eq(_look.shape_axis(0.4), 0.25, CLOSE)


func test_squared_curve_softens_small_movements() -> void:
	assert_almost_eq(_look.shape_axis(0.6), 0.25, CLOSE)
	assert_almost_eq(_look.shape_axis(-0.6), -0.25, CLOSE)


func test_a_higher_curve_gives_finer_control_mid_stick() -> void:
	_look.stick_curve = 1.0
	var linear: float = _look.shape_axis(0.5)
	_look.stick_curve = 3.0
	var cubed: float = _look.shape_axis(0.5)
	assert_lt(cubed, linear)


func test_output_is_clamped_past_full_tilt() -> void:
	assert_almost_eq(_look.shape_axis(1.5), 1.0, CLOSE)
	assert_almost_eq(_look.shape_axis(-3.0), -1.0, CLOSE)


func test_output_never_leaves_minus_one_to_one() -> void:
	for step: int in range(-30, 31):
		var shaped: float = _look.shape_axis(step / 20.0)
		assert_between(shaped, -1.0, 1.0)


func test_more_tilt_never_means_less_speed() -> void:
	var previous: float = -1.0
	for step: int in range(-20, 21):
		var shaped: float = _look.shape_axis(step / 20.0)
		assert_gte(shaped, previous, "at raw %.2f" % (step / 20.0))
		previous = shaped


func test_no_dead_zone_passes_small_tilts_through() -> void:
	_look.stick_dead_zone = 0.0
	_look.stick_curve = 1.0
	assert_eq(_look.shape_axis(0.0), 0.0)
	assert_almost_eq(_look.shape_axis(0.05), 0.05, CLOSE)


func test_shipped_defaults_are_sane() -> void:
	var defaults := LookSettings.new()
	assert_between(defaults.stick_dead_zone, 0.0, 0.5)
	assert_gte(defaults.stick_curve, 1.0)
	assert_eq(defaults.shape_axis(defaults.stick_dead_zone * 0.5), 0.0)
	assert_almost_eq(defaults.shape_axis(1.0), 1.0, CLOSE)
