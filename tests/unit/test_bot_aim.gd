extends GutTest
## BotAim: leading a moving target, holding fire for teammates and dead rounds, and
## turning to face without snapping.

const TICK := 1.0 / 60.0
const BOT_ID := 100
const MATE_ID := 101
const ENEMY_ID := 200

var _ctx: MatchContext
var _body: Combatant
var _enemy: Combatant
var _aim: BotAim
var _profile: BotProfile


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_profile = _ctx.catalog.bot_profile(&"normal")
	_body = BotTestKit.make_body(_ctx, self, BOT_ID, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_enemy = BotTestKit.make_body(_ctx, self, ENEMY_ID, BotTestKit.BLUE, Vector3(0, 0, -20))
	autofree(_enemy)
	_aim = BotAim.new()
	# A perfect shot, so these tests see the aim maths and not the wobble.
	_aim.setup(_body, _ctx, _profile, 1.0)


func test_a_still_target_is_aimed_at_where_it_stands() -> void:
	var point: Vector3 = _aim.aim_point(_enemy, BotPercept.Part.CHEST)
	assert_almost_eq(point.x, _enemy.chest_position().x, 0.001)
	assert_almost_eq(point.z, _enemy.chest_position().z, 0.001)
	assert_gt(point.y, _enemy.chest_position().y, "a touch high, because paintballs drop")
	assert_lt(point.y - _enemy.chest_position().y, 0.5)


func test_a_moving_target_is_led_by_the_profiles_share_of_its_travel() -> void:
	_enemy.velocity = Vector3(4.0, 0.0, 0.0)
	var def: WeaponDef = _body.weapon_mount.current
	var flight: float = _body.eye_position().distance_to(_enemy.chest_position()) / def.muzzle_speed
	var point: Vector3 = _aim.aim_point(_enemy, BotPercept.Part.CHEST)
	assert_almost_eq(point.x, 4.0 * flight * _profile.lead_factor, 0.02)
	assert_gt(point.x, 0.0, "ahead of the target, the way it is going")


func test_the_aim_point_follows_the_part_that_was_seen() -> void:
	var high: Vector3 = _aim.aim_point(_enemy, BotPercept.Part.HIGH)
	var low: Vector3 = _aim.aim_point(_enemy, BotPercept.Part.LOW)
	assert_gt(high.y, _aim.aim_point(_enemy, BotPercept.Part.CHEST).y)
	assert_lt(low.y, 0.6)


func test_tracking_turns_onto_the_target_and_fires() -> void:
	_body.intent.look_yaw = 1.2
	var fired: bool = _track_for(2.0, true)
	var wanted: float = Navigator.yaw_toward(_body.global_position, _enemy.global_position)
	assert_almost_eq(angle_difference(_body.intent.look_yaw, wanted), 0.0, 0.03)
	assert_true(_aim.on_target())
	assert_true(fired)


func test_turning_is_smooth_not_a_snap() -> void:
	_body.intent.look_yaw = PI
	_aim.begin_frame()
	_aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
	assert_gt(
		absf(angle_difference(_body.intent.look_yaw, 0.0)), 2.5, "one frame is not a half turn"
	)
	assert_false(_aim.on_target())
	assert_false(_body.intent.fire, "no shooting while still swinging round")


func test_no_fire_when_told_not_to() -> void:
	assert_false(_track_for(2.0, false))


func test_no_fire_before_the_round_is_live() -> void:
	_ctx.phase = MatchStage.Phase.COUNTDOWN
	assert_false(_track_for(2.0, true))


func test_no_fire_with_a_teammate_in_the_line_of_fire() -> void:
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(0.3, 0, -8)
	)
	autofree(mate)
	assert_false(_track_for(2.0, true), "a teammate 0.3 m off the line is too close")
	mate.global_position = Vector3(2.0, 0, -8)
	# Long enough to cover the longest breath between bursts.
	assert_true(_track_for(_profile.burst_pause_max + 2.0, true), "two metres clear is fine")


func test_a_teammate_behind_the_target_or_out_does_not_block() -> void:
	var eye: Vector3 = _body.eye_position()
	var point: Vector3 = _enemy.chest_position()
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(0, 0, -30)
	)
	autofree(mate)
	assert_true(_aim.line_is_clear(eye, point), "past the target")
	mate.global_position = Vector3(0, 0, 6)
	assert_true(_aim.line_is_clear(eye, point), "behind the shooter")
	mate.global_position = Vector3(0, 0, -8)
	assert_false(_aim.line_is_clear(eye, point), "right in the way")
	mate.status = Combatant.Status.OUT
	assert_true(_aim.line_is_clear(eye, point), "paint passes through someone who is out")


func test_a_teammate_on_a_platform_above_or_below_the_shot_does_not_block() -> void:
	var eye: Vector3 = _body.eye_position()
	var point: Vector3 = _enemy.chest_position()
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(0, 3, -8)
	)
	autofree(mate)
	assert_true(_aim.line_is_clear(eye, point), "on a platform three metres above the line")
	mate.global_position = Vector3(0, -3, -8)
	assert_true(_aim.line_is_clear(eye, point), "on the floor below a shot between platforms")
	mate.global_position = Vector3(0, 0, -8)
	assert_false(_aim.line_is_clear(eye, point), "on the same level it is still in the way")
	# Shooting down off a platform over a teammate's head.
	_body.global_position = Vector3(0, 4, 0)
	assert_true(_aim.line_is_clear(_body.eye_position(), point), "the shot passes over its head")
	mate.global_position = Vector3(0, 0, -19)
	assert_false(_aim.line_is_clear(_body.eye_position(), point), "but not where it comes down")


func test_a_low_shot_is_held_for_a_teammates_legs() -> void:
	var mate: Combatant = BotTestKit.make_body(
		_ctx, self, MATE_ID, BotTestKit.RED, Vector3(0, 0, -17)
	)
	autofree(mate)
	var low: Vector3 = BotPercept.part_position(_enemy, BotPercept.Part.LOW)
	assert_false(
		_aim.line_is_clear(_body.eye_position(), low), "the whole body counts, not the chest"
	)


func test_is_firing_is_true_only_while_the_trigger_is_pulled() -> void:
	assert_false(_aim.is_firing())
	_track_for(2.0, false)
	assert_false(_aim.is_firing(), "tracking without leave to fire")
	var seen_firing: bool = false
	for step: int in 180:
		_body.intent.fire = false
		_aim.begin_frame()
		_aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		assert_eq(_aim.is_firing(), _body.intent.fire)
		seen_firing = seen_firing or _aim.is_firing()
	assert_true(seen_firing)
	_aim.begin_frame()
	assert_false(_aim.is_firing(), "a frame that has not aimed yet has not fired")


func test_a_ball_that_would_pass_well_wide_is_not_fired() -> void:
	# A poor shot wobbles a long way off the target. The balls it would spray past it
	# are held back, and every ball it does fire is one that could land.
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _profile, 0.0)
	var mount: WeaponMount = _body.weapon_mount
	var eye: Vector3 = _body.eye_position()
	var chest: Vector3 = _enemy.chest_position()
	var distance: float = eye.distance_to(chest)
	var want_yaw: float = Navigator.yaw_toward(eye, chest)
	var want_pitch: float = asin((chest - eye).normalized().y)
	var slack: float = _profile.wasted_ball_margin + mount.current.spread * distance + 0.05
	var fired: int = 0
	for step: int in 3600:
		_body.intent.fire = false
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		mount.tick(TICK)
		if not _body.intent.fire:
			continue
		if mount.try_fire(eye, Vector3.FORWARD, _ctx.rng):
			fired += 1
		mount.refill_all()
		var across: float = absf(angle_difference(want_yaw, _body.intent.look_yaw)) * distance
		var up_or_down: float = absf(_body.intent.look_pitch - want_pitch) * distance
		assert_lte(across, BotAim.BODY_HALF_WIDTH + slack, "a fired ball passes close to the body")
		assert_lte(up_or_down, BotAim.BODY_HALF_HEIGHT + slack)
	assert_gt(fired, 0, "it still shoots")
	assert_gt(aim.balls_passed_up, 0, "and it passes up the ones that could not land")


func test_passing_a_ball_up_costs_as_long_as_firing_it() -> void:
	# Or holding fire would let a slow marker wait for its aim to come good and then
	# shoot at once: fewer balls, but more tags. Passed-up balls keep the same beat.
	_body.weapon_mount.equip(&"sniper")
	var mount: WeaponMount = _body.weapon_mount
	var beat: float = mount.current.fire_interval * mount.fire_interval_mult
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _profile, 0.0)
	var fired: int = 0
	var seconds: float = 120.0
	for step: int in ceili(seconds / TICK):
		_body.intent.fire = false
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		mount.tick(TICK)
		if _body.intent.fire and mount.try_fire(_body.eye_position(), Vector3.FORWARD, _ctx.rng):
			fired += 1
			mount.refill_all()
	assert_gt(aim.balls_passed_up, 5)
	assert_lte(
		fired + aim.balls_passed_up, ceili(seconds / beat) + 1, "never faster than the marker"
	)


func test_the_wait_after_a_passed_up_ball_runs_down_between_bursts() -> void:
	# A slow marker passes a ball up, then has no shot for longer than its beat (a
	# teammate walks through). When the shot comes back nothing is still owed.
	_body.weapon_mount.equip(&"sniper")
	var mount: WeaponMount = _body.weapon_mount
	var beat: float = mount.current.fire_interval * mount.fire_interval_mult
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _profile, 0.0)
	var passed: bool = false
	for step: int in 7200:
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		mount.tick(TICK)
		if aim.balls_passed_up > 0:
			passed = true
			break
	assert_true(passed, "test setup: a poor shot should pass a ball up before long")
	for step: int in ceili(beat / TICK) + 1:
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, false)
		mount.tick(TICK)
	var before: int = aim.balls_passed_up
	var had_a_shot: bool = false
	for step: int in 7200:
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		if aim.has_shot():
			had_a_shot = true
			break
	assert_true(had_a_shot, "test setup: the shot should come back")
	assert_true(
		aim.is_firing() or aim.balls_passed_up > before,
		"nothing is still owed: it fires, or passes up a fresh ball, on the first frame"
	)


func test_an_easy_bot_fires_every_ball_wide_or_not() -> void:
	# Easy keeps the spray it always had: near misses are a new player's warning.
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _ctx.catalog.bot_profile(&"easy"), 0.0)
	var fired: int = 0
	for step: int in 3600:
		_body.intent.fire = false
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		if _body.intent.fire:
			fired += 1
	assert_gt(fired, 0)
	assert_eq(aim.balls_passed_up, 0)
	assert_gt(_ctx.catalog.bot_profile(&"easy").wasted_ball_margin, 100.0)
	assert_eq(_profile.wasted_ball_margin, 0.6, "normal holds back a ball 0.6 m wide")


func test_a_passed_up_ball_still_counts_as_having_somebody_to_shoot_at() -> void:
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _profile, 0.0)
	var held_with_a_shot: bool = false
	for step: int in 3600:
		_body.intent.fire = false
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, true)
		assert_eq(aim.is_firing(), _body.intent.fire)
		if aim.is_firing():
			assert_true(aim.has_shot())
		held_with_a_shot = held_with_a_shot or (aim.has_shot() and not aim.is_firing())
	assert_true(held_with_a_shot, "so the team does not go hunting in the middle of a fight")


func test_aim_numbers_a_designer_tunes_come_from_the_profile() -> void:
	assert_eq(_profile.aim_error, 0.35, "moving them to data must not change them")
	assert_eq(_profile.turn_rate, 6.5)
	assert_eq(Vector2(_profile.burst_seconds_min, _profile.burst_seconds_max), Vector2(0.4, 0.9))
	assert_eq(Vector2(_profile.burst_pause_min, _profile.burst_pause_max), Vector2(2.2, 4.0))
	var sloppy: BotProfile = _profile.duplicate() as BotProfile
	sloppy.aim_error = 0.7
	assert_gt(_widest_error(0.4, sloppy), _widest_error(0.4, _profile) * 1.3)
	var slow: BotProfile = _profile.duplicate() as BotProfile
	slow.turn_rate = 1.0
	_body.intent.look_yaw = PI
	var aim := BotAim.new()
	aim.setup(_body, _ctx, slow, 1.0)
	for step: int in 60:
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, false)
	assert_false(aim.on_target(), "a second is not enough to turn right round at 1 rad/s")


func test_an_enemy_in_the_line_of_fire_does_not_hold_fire() -> void:
	var other: Combatant = BotTestKit.make_body(_ctx, self, 201, BotTestKit.BLUE, Vector3(0, 0, -8))
	autofree(other)
	assert_true(_aim.line_is_clear(_body.eye_position(), _enemy.chest_position()))


func test_a_worse_shot_wanders_further_off_the_target() -> void:
	assert_lt(_widest_error(1.0), 0.01, "a perfect shot does not wobble")
	assert_gt(_widest_error(0.4), _widest_error(0.8))


func test_facing_a_spot_turns_without_shooting() -> void:
	_body.intent.look_yaw = 0.0
	for step: int in 120:
		_aim.begin_frame()
		_aim.face(Vector3(-10, 0, 0), TICK)
		assert_false(_body.intent.fire)
	assert_almost_eq(angle_difference(_body.intent.look_yaw, PI * 0.5), 0.0, 0.03)


func _track_for(seconds: float, may_fire: bool) -> bool:
	var fired: bool = false
	for step: int in ceili(seconds / TICK):
		_body.intent.fire = false
		_aim.begin_frame()
		_aim.track(_enemy, BotPercept.Part.CHEST, TICK, may_fire)
		fired = fired or _body.intent.fire
	return fired


## The furthest the look strays from dead-on over a few seconds of tracking.
func _widest_error(accuracy: float, profile: BotProfile = null) -> float:
	var aim := BotAim.new()
	aim.setup(_body, _ctx, _profile if profile == null else profile, accuracy)
	_body.intent.look_yaw = Navigator.yaw_toward(_body.global_position, _enemy.global_position)
	var wanted: float = _body.intent.look_yaw
	var widest: float = 0.0
	for step: int in 600:
		aim.begin_frame()
		aim.track(_enemy, BotPercept.Part.CHEST, TICK, false)
		if step > 60:
			widest = maxf(widest, absf(angle_difference(_body.intent.look_yaw, wanted)))
	return widest
