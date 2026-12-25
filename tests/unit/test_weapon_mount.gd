extends GutTest
## WeaponMount: loadout, ammo, fire interval, reloading and pellet spread.

const ORIGIN := Vector3(1.0, 2.0, 3.0)
const AIM := Vector3.FORWARD
## Two random turns of up to `spread` each can add up to this much more than `spread`.
const TWO_AXIS_FACTOR := 1.4143

var _mount: WeaponMount
var _pistol: WeaponDef
var _shotgun: WeaponDef
var _rifle: WeaponDef
var _rng: RandomNumberGenerator


func before_each() -> void:
	_pistol = _weapon(&"pistol", 3, 0.5, 1.0)
	_shotgun = _weapon(&"shotgun", 2, 1.0, 2.0)
	_shotgun.pellets = 6
	_shotgun.spread = 0.08
	_rifle = _weapon(&"rifle", 30, 0.1, 2.0)
	_rng = RandomNumberGenerator.new()
	_rng.seed = 20261223
	_mount = WeaponMount.new()
	add_child_autofree(_mount)
	_mount.set_loadout([_pistol, _shotgun, _rifle], &"pistol")


func test_loadout_starts_on_the_asked_for_marker_with_full_magazines() -> void:
	assert_eq(_mount.current, _pistol)
	assert_eq(_mount.ammo(), 3)
	assert_true(_mount.can_fire())
	assert_false(_mount.is_reloading())


func test_loadout_falls_back_to_the_first_marker() -> void:
	_mount.set_loadout([_shotgun, _rifle], &"no_such_marker")
	assert_eq(_mount.current, _shotgun)


func test_an_empty_mount_does_nothing() -> void:
	var empty := WeaponMount.new()
	add_child_autofree(empty)
	watch_signals(empty)
	assert_null(empty.current)
	assert_eq(empty.ammo(), 0)
	assert_false(empty.can_fire())
	assert_false(empty.try_fire(ORIGIN, AIM, _rng))
	empty.cycle(1)
	empty.start_reload()
	empty.tick(1.0)
	assert_signal_not_emitted(empty, "fired")
	assert_signal_not_emitted(empty, "reload_started")


func test_equip_switches_marker_and_tells_listeners() -> void:
	watch_signals(_mount)
	_mount.equip(&"shotgun")
	assert_eq(_mount.current, _shotgun)
	assert_signal_emitted_with_parameters(_mount, "weapon_changed", [_shotgun])
	assert_signal_emitted_with_parameters(_mount, "ammo_changed", [2, 2])


func test_equip_of_an_unknown_marker_keeps_the_current_one() -> void:
	watch_signals(_mount)
	_mount.equip(&"no_such_marker")
	assert_eq(_mount.current, _pistol)
	assert_signal_not_emitted(_mount, "weapon_changed")


func test_equip_of_the_current_marker_is_silent() -> void:
	watch_signals(_mount)
	_mount.equip(&"pistol")
	assert_signal_not_emitted(_mount, "weapon_changed")


func test_cycle_steps_forward_and_wraps() -> void:
	_mount.cycle(1)
	assert_eq(_mount.current, _shotgun)
	_mount.cycle(1)
	assert_eq(_mount.current, _rifle)
	_mount.cycle(1)
	assert_eq(_mount.current, _pistol)


func test_cycle_steps_backward_and_wraps() -> void:
	_mount.cycle(-1)
	assert_eq(_mount.current, _rifle)
	_mount.cycle(-1)
	assert_eq(_mount.current, _shotgun)


func test_firing_uses_one_from_the_magazine_and_reports_it() -> void:
	watch_signals(_mount)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	assert_eq(_mount.ammo(), 2)
	assert_signal_emitted_with_parameters(_mount, "ammo_changed", [2, 3])
	assert_signal_emit_count(_mount, "fired", 1)
	var fired: Array = get_signal_parameters(_mount, "fired")
	assert_eq(fired[0], _pistol)
	assert_eq(fired[1], ORIGIN)


func test_ammo_is_remembered_per_marker_across_switches() -> void:
	_mount.try_fire(ORIGIN, AIM, _rng)
	_draw(&"shotgun")
	assert_eq(_mount.ammo(), 2, "the shotgun is untouched")
	# The wait from the pistol shot carries over the swap, so let it run out.
	_mount.tick(1.0)
	_mount.try_fire(ORIGIN, AIM, _rng)
	assert_eq(_mount.ammo(), 1)
	_draw(&"pistol")
	assert_eq(_mount.ammo(), 2, "the pistol kept its count")
	_mount.cycle(1)
	_mount.tick(WeaponMount.SWAP_SECONDS)
	assert_eq(_mount.ammo(), 1, "and so did the shotgun")


func test_switching_markers_does_not_skip_the_wait_between_shots() -> void:
	_mount.equip(&"rifle")
	_mount.tick(WeaponMount.SWAP_SECONDS)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	_mount.cycle(1)
	_mount.cycle(-1)
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng), "swapping away and back is not a reset")


func test_a_freshly_drawn_marker_takes_a_moment_to_fire() -> void:
	_mount.equip(&"shotgun")
	assert_false(_mount.can_fire())
	_mount.tick(WeaponMount.SWAP_SECONDS)
	assert_true(_mount.can_fire())


func test_cannot_fire_again_inside_the_fire_interval() -> void:
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	assert_false(_mount.can_fire())
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng))
	_mount.tick(0.45)
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng), "0.45 s into a 0.5 s interval")
	assert_eq(_mount.ammo(), 2)
	_mount.tick(0.1)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	assert_eq(_mount.ammo(), 1)


func test_fire_interval_mult_stretches_the_interval() -> void:
	_mount.fire_interval_mult = 2.0
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	_mount.tick(0.6)
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng), "0.6 s into a doubled 0.5 s interval")
	_mount.tick(0.5)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))


func test_emptying_the_magazine_starts_a_reload_by_itself() -> void:
	watch_signals(_mount)
	_fire_until_empty()
	assert_eq(_mount.ammo(), 0)
	assert_true(_mount.is_reloading())
	assert_signal_emit_count(_mount, "reload_started", 1)
	assert_signal_emitted_with_parameters(_mount, "reload_started", [1.0])
	assert_signal_emit_count(_mount, "fired", 3)


func test_cannot_fire_while_reloading() -> void:
	_fire_until_empty()
	_mount.tick(0.6)
	assert_false(_mount.can_fire())
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng))


func test_reload_finishes_after_reload_time_of_ticks() -> void:
	watch_signals(_mount)
	_fire_until_empty()
	_mount.tick(0.5)
	assert_true(_mount.is_reloading(), "half way through a 1 s reload")
	assert_signal_not_emitted(_mount, "reload_finished")
	_mount.tick(0.5)
	assert_false(_mount.is_reloading())
	assert_eq(_mount.ammo(), 3)
	assert_signal_emit_count(_mount, "reload_finished", 1)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))


func test_reload_by_hand_tops_up_a_part_used_magazine() -> void:
	watch_signals(_mount)
	_mount.try_fire(ORIGIN, AIM, _rng)
	_mount.start_reload()
	assert_true(_mount.is_reloading())
	_mount.tick(1.0)
	assert_eq(_mount.ammo(), 3)
	assert_signal_emit_count(_mount, "reload_started", 1)


func test_reload_with_a_full_magazine_does_nothing() -> void:
	watch_signals(_mount)
	_mount.start_reload()
	assert_false(_mount.is_reloading())
	assert_signal_not_emitted(_mount, "reload_started")


func test_asking_to_reload_twice_does_not_restart_it() -> void:
	watch_signals(_mount)
	_mount.try_fire(ORIGIN, AIM, _rng)
	_mount.start_reload()
	_mount.tick(0.75)
	_mount.start_reload()
	_mount.tick(0.25)
	assert_false(_mount.is_reloading())
	assert_signal_emit_count(_mount, "reload_started", 1)


func test_switching_marker_cancels_a_reload() -> void:
	watch_signals(_mount)
	_fire_until_empty()
	_draw(&"shotgun")
	assert_false(_mount.is_reloading())
	_mount.tick(5.0)
	_draw(&"pistol")
	assert_eq(_mount.ammo(), 0, "the pistol was never reloaded")
	assert_signal_not_emitted(_mount, "reload_finished")


func test_pulling_the_trigger_on_an_empty_marker_starts_a_reload() -> void:
	_fire_until_empty()
	_draw(&"shotgun")
	_draw(&"pistol")
	watch_signals(_mount)
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng))
	assert_true(_mount.is_reloading())
	assert_signal_emit_count(_mount, "reload_started", 1)
	assert_signal_not_emitted(_mount, "fired")


func test_refill_all_fills_every_marker_and_ends_a_reload() -> void:
	_fire_until_empty()
	_draw(&"shotgun")
	_mount.try_fire(ORIGIN, AIM, _rng)
	_mount.start_reload()
	_mount.refill_all()
	assert_false(_mount.is_reloading())
	assert_eq(_mount.ammo(), 2)
	assert_true(_mount.can_fire())
	_draw(&"pistol")
	assert_eq(_mount.ammo(), 3)


func test_one_trigger_pull_fires_every_pellet() -> void:
	_draw(&"shotgun")
	watch_signals(_mount)
	_mount.try_fire(ORIGIN, AIM, _rng)
	var directions: PackedVector3Array = _fired_directions()
	assert_eq(directions.size(), 6)
	assert_eq(_mount.ammo(), 1, "six pellets cost one shell")


func test_a_scatter_shot_still_counts_as_one_from_the_hopper() -> void:
	_mount.equip(&"shotgun")
	_mount.tick(1.0)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	assert_eq(_mount.ammo(), 1)


func test_pellets_stay_inside_the_spread() -> void:
	var limit: float = _shotgun.spread * TWO_AXIS_FACTOR
	for aim: Vector3 in [Vector3.FORWARD, Vector3(1.0, 0.4, -0.3).normalized(), Vector3.UP]:
		for directions: PackedVector3Array in _fire_shotgun_volleys(aim, 40):
			for pellet: Vector3 in directions:
				assert_almost_eq(pellet.length(), 1.0, 0.0001)
				assert_lt(pellet.angle_to(aim), limit, "aim %s" % aim)


func test_pellets_actually_spread_out() -> void:
	var widest: float = 0.0
	for directions: PackedVector3Array in _fire_shotgun_volleys(AIM, 20):
		for pellet: Vector3 in directions:
			widest = maxf(widest, pellet.angle_to(AIM))
	assert_gt(widest, _shotgun.spread * 0.5, "120 pellets should not all hug the centre")


func test_zero_spread_shoots_dead_straight() -> void:
	_pistol.spread = 0.0
	watch_signals(_mount)
	_mount.try_fire(ORIGIN, AIM * 5.0, _rng)
	var directions: PackedVector3Array = _fired_directions()
	assert_eq(directions.size(), 1)
	assert_almost_eq(directions[0], AIM, Vector3.ONE * 0.0001)


func test_same_seed_gives_the_same_pellets() -> void:
	var first: Array[PackedVector3Array] = _fire_shotgun_volleys(AIM, 1)
	_rng.seed = 20261223
	var second: Array[PackedVector3Array] = _fire_shotgun_volleys(AIM, 1)
	assert_eq(first[0], second[0])


## Switches marker and waits out the moment it takes to bring the new one up.
func _draw(key: StringName) -> void:
	_mount.equip(key)
	_mount.tick(WeaponMount.SWAP_SECONDS)


## Fires the shotgun `count` times along `aim`, refilling as needed, and returns each volley.
func _fire_shotgun_volleys(aim: Vector3, count: int) -> Array[PackedVector3Array]:
	var volleys: Array[PackedVector3Array] = []
	_draw(&"shotgun")
	watch_signals(_mount)
	for i: int in count:
		_mount.refill_all()
		_mount.try_fire(ORIGIN, aim, _rng)
		volleys.append(_fired_directions())
	return volleys


func _fired_directions() -> PackedVector3Array:
	var parameters: Array = get_signal_parameters(_mount, "fired")
	var directions: PackedVector3Array = parameters[2]
	return directions


## Empties the pistol's three-shot magazine, waiting out the interval between shots.
func _fire_until_empty() -> void:
	for i: int in _pistol.magazine:
		assert_true(_mount.try_fire(ORIGIN, AIM, _rng), "shot %d" % i)
		if i < _pistol.magazine - 1:
			_mount.tick(_pistol.fire_interval)


func _weapon(key: StringName, magazine: int, fire_interval: float, reload_time: float) -> WeaponDef:
	var def := WeaponDef.new()
	def.key = key
	def.magazine = magazine
	def.fire_interval = fire_interval
	def.reload_time = reload_time
	def.pellets = 1
	def.spread = 0.01
	return def
