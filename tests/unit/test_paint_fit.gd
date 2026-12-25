extends GutTest
## PaintService: a mark only shows where there is surface under it, paint that misses an
## edge goes round it or on to what is behind, and there is only ever so much of it.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const PAINT := Color.RED
## A corner is tested this far in from where the mark stops, so a ray down the very edge
## of a box is not what decides it.
const INSET := 0.06

var _field: RefCounted
var _paint: PaintService


func before_each() -> void:
	_field = FieldKit.new(self)
	_paint = _field.ctx.paint
	_paint.reseed(20261223)
	_field.add_floor()


func after_each() -> void:
	_field.close()


func test_a_mark_on_open_ground_is_all_there() -> void:
	await wait_physics_frames(2)
	_paint.splat(Vector3(3.0, 0.0, 3.0), Vector3.UP, PAINT)
	assert_eq(_paint.active_count(), 3, "the mark and its two drops")
	assert_gt(_size(0), _whole(), "nothing was cut off it")
	_assert_nothing_hangs()


func test_a_mark_on_a_post_thinner_than_itself_does_not_hang_in_the_air() -> void:
	_field.add_box(Vector3(0.0, 1.5, -5.0), Vector3(0.15, 3.0, 0.15))
	_field.add_box(Vector3(0.0, 1.5, -6.25), Vector3(6.0, 3.0, 0.5))
	await wait_physics_frames(2)
	# Marks come in different sizes. None of them may hang, whatever size comes up.
	for try: int in 12:
		_paint.splat(Vector3(0.0, 0.8 + 0.12 * try, -4.925), Vector3.BACK, PAINT)
	_assert_nothing_hangs()
	_paint.clear()
	_paint.splat(Vector3(0.0, 1.5, -4.925), Vector3.BACK, PAINT)
	assert_almost_eq(
		_span(0, Vector3.RIGHT), 0.15, 0.02, "the mark is as wide as the post and no wider"
	)
	assert_gt(_span(0, Vector3.UP), _whole(), "and as tall as it ever was")
	_assert_nothing_hangs()
	var behind: int = 0
	for index: int in _paint.active_count():
		if absf(_centre(index).z + 6.0) < 0.05:
			behind += 1
	assert_gte(behind, 2, "the paint that missed the post is on the wall behind it")


func test_a_mark_on_a_railing_is_cut_top_and_bottom() -> void:
	_field.add_box(Vector3(0.0, 1.0, -5.0), Vector3(4.0, 0.08, 0.08))
	await wait_physics_frames(2)
	_paint.splat(Vector3(0.3, 1.0, -4.96), Vector3.BACK, PAINT)
	assert_almost_eq(_span(0, Vector3.UP), 0.08, 0.02, "no taller than the rail")
	assert_gt(_span(0, Vector3.RIGHT), _whole(), "and as long as it ever was")
	_assert_nothing_hangs()


func test_a_mark_at_the_edge_of_a_crate_stops_there_and_runs_round_it() -> void:
	_field.add_box(Vector3(0.0, 0.5, 0.0), Vector3(1.0, 1.0, 1.0))
	await wait_physics_frames(2)
	_paint.splat(Vector3(0.4, 1.0, 0.0), Vector3.UP, PAINT)
	_assert_nothing_hangs()
	assert_true(_has_mark_facing(Vector3.UP, 0.9), "paint on top of the crate")
	assert_true(_has_mark_facing(Vector3.RIGHT, 0.9), "and round the edge, on its side")
	var top: PackedVector3Array = _paint.mark_corners(0)
	for corner: Vector3 in top:
		assert_lt(corner.x, 0.51, "the mark on top ends at the crate's edge")


func test_a_mark_turns_to_match_an_edge_that_runs_at_a_slant() -> void:
	var crate: StaticBody3D = _field.add_box(Vector3(0.0, 0.5, 0.0), Vector3(1.6, 1.0, 1.6))
	crate.rotation.y = deg_to_rad(30.0)
	await wait_physics_frames(2)
	var edge: Vector3 = crate.global_transform.basis.x
	for try: int in 12:
		var along: Vector3 = crate.global_transform.basis.z * (0.1 * try - 0.55)
		_paint.splat(Vector3(0.0, 1.0, 0.0) + edge * 0.7 + along, Vector3.UP, PAINT)
	_assert_nothing_hangs()


func test_a_full_batch_paints_over_its_oldest_marks_and_never_grows() -> void:
	await wait_physics_frames(2)
	var most: int = _paint.rules.capacity_persistent
	assert_lte(most, 1000, "the budget for paint that stays all match")
	assert_lt(_paint.rules.capacity_short, most, "a field wiped every round needs less")
	# Three marks a splat, so this is enough to fill the batch and go round again.
	for turn: int in ceili(most / 3.0) + 20:
		_paint.splat(Vector3(0.1 * (turn % 90), 0.0, 1.0), Vector3.UP, PAINT)
	assert_eq(_paint.active_count(), most, "full, and never over")
	_paint.clear()
	assert_eq(_paint.active_count(), 0)


func test_paint_with_no_world_to_feel_still_leaves_its_mark() -> void:
	var loose := PaintService.new()
	autofree(loose)
	loose.setup(false)
	loose.splat(Vector3.ZERO, Vector3.UP, PAINT)
	assert_eq(loose.active_count(), 3, "a mark with two drops")


## Every corner of every mark has something solid right under it.
func _assert_nothing_hangs() -> void:
	var space: PhysicsDirectSpaceState3D = _field.world.get_world_3d().direct_space_state
	var hanging: int = 0
	for index: int in _paint.active_count():
		var normal: Vector3 = _paint.mark_normal(index)
		var middle: Vector3 = _centre(index)
		for corner: Vector3 in _paint.mark_corners(index):
			var spot: Vector3 = corner + (middle - corner).normalized() * INSET
			var query := PhysicsRayQueryParameters3D.create(
				spot + normal * 0.05, spot - normal * 0.12, PhysicsLayers.WORLD
			)
			if space.intersect_ray(query).is_empty():
				hanging += 1
	assert_eq(hanging, 0, "corners of marks with nothing under them")


func _has_mark_facing(way: Vector3, at_least: float) -> bool:
	for index: int in _paint.active_count():
		if _paint.mark_normal(index).dot(way) >= at_least:
			return true
	return false


func _centre(index: int) -> Vector3:
	var corners: PackedVector3Array = _paint.mark_corners(index)
	return (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25


## A mark is at least this wide, in metres, unless something cut it.
func _whole() -> float:
	return _paint.rules.splat_radius_min * 2.0 - 0.001


## The longer side of the part of a mark that shows, in metres.
func _size(index: int) -> float:
	var corners: PackedVector3Array = _paint.mark_corners(index)
	return maxf(corners[0].distance_to(corners[1]), corners[1].distance_to(corners[2]))


## How far the part of a mark that shows reaches along one direction, end to end.
func _span(index: int, along: Vector3) -> float:
	var low: float = INF
	var high: float = -INF
	for corner: Vector3 in _paint.mark_corners(index):
		low = minf(low, corner.dot(along))
		high = maxf(high, corner.dot(along))
	return high - low
