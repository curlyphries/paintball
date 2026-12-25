extends GutTest
## AimSlowdown: the cone around the crosshair, the range, and the ease in and out.

const TOLERANCE := 0.0001
const EYE := Vector3(0.0, 1.6, 0.0)
const AHEAD := Vector3(0.0, 0.0, -1.0)
const STANDING := 1.8


func _pick(feet: Array[Vector3], forward: Vector3 = AHEAD) -> int:
	var heights := PackedFloat32Array()
	for i: int in feet.size():
		heights.append(STANDING)
	return AimSlowdown.pick(EYE, forward, PackedVector3Array(feet), heights)


func test_target_dead_ahead_is_picked() -> void:
	assert_eq(_pick([Vector3(0.0, 0.0, -10.0)]), 0)


func test_target_well_off_to_the_side_is_not_picked() -> void:
	# 2 m sideways at 10 m is about 11 degrees off, far outside 2.5 degrees.
	assert_eq(_pick([Vector3(2.0, 0.0, -10.0)]), -1)


func test_crosshair_just_beside_the_body_still_counts() -> void:
	# 0.6 m sideways at 20 m: 1.7 degrees to the centre line, about 0.7 past the body's edge.
	assert_eq(_pick([Vector3(0.6, 0.0, -20.0)]), 0)


func test_aiming_at_the_head_or_feet_counts_as_on_the_body() -> void:
	var feet: Vector3 = Vector3(0.0, 0.0, -6.0)
	var at_head: Vector3 = (feet + Vector3.UP * 1.7 - EYE).normalized()
	var at_shins: Vector3 = (feet + Vector3.UP * 0.3 - EYE).normalized()
	assert_eq(_pick([feet], at_head), 0)
	assert_eq(_pick([feet], at_shins), 0)
	assert_almost_eq(AimSlowdown.angle_off(EYE, at_head, feet, STANDING), 0.0, TOLERANCE)


func test_target_behind_the_camera_is_ignored() -> void:
	assert_eq(_pick([Vector3(0.0, 0.0, 10.0)]), -1)


func test_target_past_the_range_is_ignored() -> void:
	assert_eq(_pick([Vector3(0.0, 0.0, -(AimSlowdown.MAX_RANGE + 5.0))]), -1)
	assert_eq(_pick([Vector3(0.0, 0.0, -(AimSlowdown.MAX_RANGE - 5.0))]), 0)


func test_the_body_nearest_the_crosshair_wins() -> void:
	var picked: int = _pick([Vector3(0.9, 0.0, -30.0), Vector3(0.0, 0.0, -30.0)])
	assert_eq(picked, 1)


func test_no_targets_picks_nothing() -> void:
	assert_eq(_pick([]), -1)


func test_aim_point_is_on_the_body_at_crosshair_height() -> void:
	var point: Vector3 = AimSlowdown.aim_point(EYE, AHEAD, Vector3(0.3, 0.0, -10.0), STANDING)
	assert_almost_eq(point.x, 0.3, TOLERANCE)
	assert_almost_eq(point.y, 1.6, 0.01, "level aim meets the body at eye height")
	assert_almost_eq(point.z, -10.0, TOLERANCE)


func test_slowdown_eases_in_over_80_ms() -> void:
	var slow := AimSlowdown.new()
	assert_almost_eq(slow.multiplier(0.6), 1.0, TOLERANCE, "starts at full speed")
	assert_almost_eq(slow.advance(0.04, true, 0.6), 0.8, TOLERANCE, "half way after 40 ms")
	assert_almost_eq(slow.advance(0.04, true, 0.6), 0.6, TOLERANCE, "fully slowed after 80 ms")
	assert_almost_eq(slow.advance(1.0, true, 0.6), 0.6, TOLERANCE, "and no slower than the factor")
	assert_true(slow.is_slowing())


func test_slowdown_eases_out_over_200_ms() -> void:
	var slow := AimSlowdown.new()
	slow.advance(1.0, true, 0.6)
	assert_almost_eq(slow.advance(0.1, false, 0.6), 0.8, TOLERANCE, "half way back after 100 ms")
	assert_almost_eq(slow.advance(0.1, false, 0.6), 1.0, TOLERANCE, "full speed after 200 ms")
	assert_false(slow.is_slowing())


func test_reset_returns_to_full_speed_at_once() -> void:
	var slow := AimSlowdown.new()
	slow.advance(1.0, true, 0.6)
	slow.reset()
	assert_almost_eq(slow.multiplier(0.6), 1.0, TOLERANCE)
