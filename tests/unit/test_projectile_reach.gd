extends GutTest
## ProjectileService: a marker's range, what a ball does to what it hits, and what one
## pull of the trigger counts as.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const SHOOTER := 1
const ENEMY := 3
const EYE := Vector3(0.0, 1.6, 0.0)
## Long enough for the slowest ball in these tests to get where it is going.
const FLIGHT_FRAMES := 90

var _field: RefCounted
var _ctx: MatchContext


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_body(SHOOTER, FieldKit.RED, Vector3.ZERO)


func after_each() -> void:
	_field.close()


func test_a_target_inside_the_markers_range_is_tagged() -> void:
	var def: WeaponDef = _flat_marker(20.0)
	var enemy: Combatant = _field.add_body(ENEMY, FieldKit.BLUE, Vector3(0.0, 0.0, -18.0))
	_fire(def, Vector3.FORWARD)
	await wait_physics_frames(FLIGHT_FRAMES)
	assert_eq(enemy.status, Combatant.Status.OUT)


func test_a_target_well_past_the_markers_range_is_safe() -> void:
	_field.add_floor()
	var def: WeaponDef = _flat_marker(20.0)
	var enemy: Combatant = _field.add_body(ENEMY, FieldKit.BLUE, Vector3(0.0, 0.0, -30.0))
	_fire(def, Vector3.FORWARD)
	await wait_physics_frames(FLIGHT_FRAMES)
	assert_eq(enemy.status, Combatant.Status.IN_PLAY, "the ball dived before it got there")
	assert_eq(_ctx.projectiles.active_count(), 0, "and is not still flying")
	assert_gt(_ctx.paint.active_count(), 0, "it came down on the floor")


func test_a_ball_inside_its_range_paints_the_wall_it_hits() -> void:
	_field.add_box(Vector3(0.0, 5.0, -15.5), Vector3(40.0, 10.0, 1.0))
	_fire(_flat_marker(20.0), Vector3.FORWARD)
	await wait_physics_frames(FLIGHT_FRAMES)
	assert_gt(_ctx.paint.active_count(), 0)
	assert_eq(_ctx.projectiles.active_count(), 0)


func test_a_wall_nobody_can_see_stops_the_ball_and_takes_no_paint() -> void:
	var wall: StaticBody3D = _field.add_box(Vector3(0.0, 5.0, -10.5), Vector3(40.0, 10.0, 1.0))
	wall.add_to_group(ProjectileService.UNSEEN_GROUP)
	var enemy: Combatant = _field.add_body(ENEMY, FieldKit.BLUE, Vector3(0.0, 0.0, -15.0))
	_fire(_flat_marker(20.0), Vector3.FORWARD)
	await wait_physics_frames(FLIGHT_FRAMES)
	assert_eq(_ctx.projectiles.active_count(), 0, "it went no further")
	assert_eq(_ctx.paint.active_count(), 0, "and left nothing hanging in the air")
	assert_eq(enemy.status, Combatant.Status.IN_PLAY)


func test_the_longest_tag_is_how_far_the_paintball_flew() -> void:
	var def: WeaponDef = _flat_marker(20.0)
	_field.add_body(ENEMY, FieldKit.BLUE, Vector3(0.0, 0.0, -18.0))
	_fire(def, Vector3.FORWARD)
	# The shooter is somewhere else entirely by the time it lands.
	_ctx.combatants.find(SHOOTER).global_position = Vector3(90.0, 0.0, 0.0)
	await wait_physics_frames(FLIGHT_FRAMES)
	assert_between(float(_row(SHOOTER)["longest_tag"]), 16.5, 18.5)
	assert_almost_eq(_ctx.tags.tag_metres, float(_row(SHOOTER)["longest_tag"]), 0.001)


func test_one_pull_counts_as_one_shot_however_many_balls_it_lets_go() -> void:
	var shooter: Combatant = _ctx.combatants.find(SHOOTER)
	var eight := PackedVector3Array()
	for ball: int in _field.marker(&"shotgun").pellets:
		eight.append(Vector3.FORWARD)
	_ctx.report_shot(shooter, _field.marker(&"shotgun"), EYE, eight)
	assert_eq(_ctx.projectiles.active_count(), eight.size(), "every ball of it is in the air")
	assert_eq(_row(SHOOTER)["shots_fired"], 1, "but it is one shot, so accuracy is fair")


func test_every_real_marker_reaches_as_far_as_bots_like_to_shoot_it() -> void:
	for def: WeaponDef in _ctx.catalog.weapons:
		assert_gte(def.range_metres, def.good_range_max, "%s" % def.key)
		assert_gt(def.range_metres, 0.0, "%s" % def.key)


## A marker that shoots one ball dead straight and fast, with the range a test asks for.
func _flat_marker(reach: float) -> WeaponDef:
	var def: WeaponDef = _field.marker(&"rifle")
	def.spread = 0.0
	def.muzzle_speed = 60.0
	def.range_metres = reach
	return def


func _row(id: int) -> Dictionary:
	for row: Dictionary in _ctx.stats.scoreboard():
		if row["id"] == id:
			return row
	return {}


func _fire(def: WeaponDef, direction: Vector3) -> void:
	_ctx.projectiles.fire(SHOOTER, def, EYE, PackedVector3Array([direction]))
