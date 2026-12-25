extends GutTest
## Ballistics: how a paintball falls and slows, the angle that lands it on a spot, and that
## the real markers fly differently enough to tell apart.

const STEP := 1.0 / 60.0

var _catalog: GameCatalog


func before_all() -> void:
	_catalog = GameCatalog.load_default()


func _marker(speed: float, drop: float, drag: float) -> WeaponDef:
	var def := WeaponDef.new()
	def.muzzle_speed = speed
	def.drop = drop
	def.drag = drag
	def.range_metres = 500.0
	return def


## Flies a ball in small steps and returns where it is after covering metres over the ground.
func _fly(def: WeaponDef, pitch: float, metres: float) -> Vector3:
	var velocity := Vector3(0.0, sin(pitch), -cos(pitch)) * def.muzzle_speed
	var at := Vector3.ZERO
	for _step: int in 3000:
		var next: Vector3 = at + Ballistics.travel(velocity, def, STEP)
		if -next.z >= metres:
			var share: float = (metres + at.z) / maxf(at.z - next.z, 0.0001)
			return at.lerp(next, share)
		velocity = Ballistics.velocity_after(velocity, def, STEP)
		at = next
	return at


func test_with_no_drag_a_ball_keeps_its_speed_and_falls_like_a_stone() -> void:
	var def: WeaponDef = _marker(50.0, 8.0, 0.0)
	var velocity: Vector3 = Ballistics.velocity_after(Vector3(0, 0, -50), def, 0.5)
	assert_almost_eq(velocity, Vector3(0.0, -4.0, -50.0), Vector3.ONE * 0.0001)
	var moved: Vector3 = Ballistics.travel(Vector3(0, 0, -50), def, 0.5)
	assert_almost_eq(moved, Vector3(0.0, -1.0, -25.0), Vector3.ONE * 0.0001)
	assert_almost_eq(Ballistics.flight_time(def, 25.0), 0.5, 0.0001)
	assert_almost_eq(Ballistics.drop_at(def, 25.0), 1.0, 0.0001)


func test_drag_slows_the_ball_and_never_turns_it_round() -> void:
	var def: WeaponDef = _marker(50.0, 0.0, 0.5)
	var after: Vector3 = Ballistics.velocity_after(Vector3(0, 0, -50), def, 1.0)
	assert_almost_eq(after.z, -50.0 * exp(-0.5), 0.0001)
	assert_lt(Ballistics.travel(Vector3(0, 0, -50), def, 100.0).z, 0.0, "still forward")
	assert_almost_eq(Ballistics.travel(Vector3(0, 0, -50), def, 100.0).z, -100.0, 0.01)
	assert_eq(Ballistics.flight_time(def, 150.0), Ballistics.NEVER, "the air stops it first")
	assert_gt(Ballistics.flight_time(def, 40.0), 40.0 / 50.0, "slower than with no air")


func test_one_big_step_lands_where_many_small_ones_do() -> void:
	var def: WeaponDef = _marker(60.0, 9.0, 0.4)
	var start := Vector3(3.0, 12.0, -55.0)
	var at := Vector3.ZERO
	var velocity: Vector3 = start
	for _step: int in 90:
		at += Ballistics.travel(velocity, def, STEP)
		velocity = Ballistics.velocity_after(velocity, def, STEP)
	assert_almost_eq(at, Ballistics.travel(start, def, 1.5), Vector3.ONE * 0.001)
	assert_almost_eq(velocity, Ballistics.velocity_after(start, def, 1.5), Vector3.ONE * 0.001)


func test_the_fall_the_stats_quote_is_the_fall_a_level_shot_really_has() -> void:
	for def: WeaponDef in _catalog.weapons:
		var metres: float = minf(30.0, def.range_metres)
		var landed: Vector3 = _fly(def, 0.0, metres)
		assert_almost_eq(-landed.y, Ballistics.drop_at(def, metres), 0.02, "%s" % def.key)


func test_the_launch_angle_lands_the_ball_on_the_spot() -> void:
	for def: WeaponDef in _catalog.weapons:
		for metres: float in [10.0, 30.0, 50.0]:
			if def.range_metres < metres:
				continue
			for height: float in [-3.0, 0.0, 4.0]:
				var pitch: float = Ballistics.launch_pitch(def, metres, height)
				var landed: Vector3 = _fly(def, pitch, metres)
				var where: String = "%s at %d m, %d m up" % [def.key, metres, height]
				assert_almost_eq(landed.y, height, 0.05, where)


func test_a_spot_out_of_reach_gets_the_steepest_useful_angle_not_nonsense() -> void:
	var weak: WeaponDef = _marker(12.0, 10.0, 0.3)
	var pitch: float = Ballistics.launch_pitch(weak, 200.0, 0.0)
	assert_almost_eq(pitch, Ballistics.MAX_LAUNCH, 0.0001)
	assert_false(is_nan(pitch))


func test_aim_point_is_straight_above_the_target() -> void:
	var rifle: WeaponDef = _catalog.weapon(&"rifle")
	var eye := Vector3(0.0, 1.6, 0.0)
	var target := Vector3(12.0, 1.0, -38.0)
	var point: Vector3 = Ballistics.aim_point(rifle, eye, target)
	assert_almost_eq(point.x, target.x, 0.0001)
	assert_almost_eq(point.z, target.z, 0.0001)
	assert_gt(point.y, target.y + 0.3, "40 m out the rifle has to be held well over")


func test_the_scoped_marker_flies_flat_and_the_close_up_ones_fall_soonest() -> void:
	for def: WeaponDef in _catalog.weapons:
		assert_gt(def.drop, 0.0, "%s has some weight to its ball" % def.key)
		assert_gte(def.drag, 0.0, "%s" % def.key)
	var rifle: WeaponDef = _catalog.weapon(&"rifle")
	var scoped: float = Ballistics.drop_at(_catalog.weapon(&"sniper"), 40.0)
	assert_lt(scoped, 0.25, "the scoped marker flies nearly flat at 40 m")
	assert_between(
		Ballistics.drop_at(rifle, 40.0),
		0.4,
		1.2,
		"the all-rounder sags enough to see, not enough to lob"
	)
	for key: StringName in [&"smg", &"shotgun", &"pistol"]:
		var near: float = Ballistics.drop_at(_catalog.weapon(key), 15.0)
		assert_gt(near, Ballistics.drop_at(rifle, 15.0) * 1.5, "%s falls sooner" % key)


func test_every_marker_can_reach_the_end_of_its_own_range() -> void:
	for def: WeaponDef in _catalog.weapons:
		var seconds: float = Ballistics.flight_time(def, def.range_metres)
		assert_lt(seconds, ProjectileService.LIFETIME, "%s gets there before it fades" % def.key)
		var up: float = Ballistics.launch_pitch(def, def.good_range_max, 0.0)
		assert_lt(
			up, 0.6, "%s reaches as far as bots shoot it without pointing at the sky" % def.key
		)
