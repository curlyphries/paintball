extends GutTest
## WeaponMount: the slots a loadout sits in, markers handed over by another machine and
## firing at exactly a marker's rate.

const ORIGIN := Vector3(1.0, 2.0, 3.0)
const AIM := Vector3.FORWARD

var _mount: WeaponMount
var _pistol: WeaponDef
var _shotgun: WeaponDef
var _rifle: WeaponDef
var _rng: RandomNumberGenerator


func before_each() -> void:
	_pistol = _weapon(&"pistol", 3, 0.5, 1.0)
	_shotgun = _weapon(&"shotgun", 2, 1.0, 2.0)
	_rifle = _weapon(&"rifle", 30, 0.1, 2.0)
	_rng = RandomNumberGenerator.new()
	_rng.seed = 20261223
	_mount = WeaponMount.new()
	add_child_autofree(_mount)
	_mount.set_loadout([_pistol, _shotgun, _rifle], &"pistol")


func test_slots_follow_the_order_the_markers_were_given() -> void:
	assert_eq(_mount.slot_key(0), &"pistol")
	assert_eq(_mount.slot_key(2), &"rifle")
	assert_eq(_mount.slot_key(3), &"", "an empty slot has no key")
	assert_eq(_mount.slot_key(-1), &"")
	assert_eq(_mount.loadout(), [_pistol, _shotgun, _rifle])


func test_find_only_finds_what_is_carried() -> void:
	assert_eq(_mount.find(&"shotgun"), _shotgun)
	assert_null(_mount.find(&"sniper"))


func test_holds_means_the_same_markers_in_the_same_slots() -> void:
	assert_true(_mount.holds([_pistol, _shotgun, _rifle]))
	assert_false(_mount.holds([_shotgun, _pistol, _rifle]))
	assert_false(_mount.holds([_pistol, _shotgun]))


func test_adopting_a_new_marker_adds_it_with_a_full_magazine() -> void:
	var sniper: WeaponDef = _weapon(&"sniper", 5, 1.0, 3.0)
	_mount.adopt(sniper)
	assert_eq(_mount.find(&"sniper"), sniper)
	assert_eq(_mount.current, _pistol, "what is in the hands does not change")
	_mount.equip(&"sniper")
	assert_eq(_mount.ammo(), 5)


func test_adopting_a_marker_that_is_carried_already_changes_nothing() -> void:
	_mount.try_fire(ORIGIN, AIM, _rng)
	watch_signals(_mount)
	_mount.adopt(_pistol)
	assert_eq(_mount.loadout(), [_pistol, _shotgun, _rifle], "the same slots")
	assert_eq(_mount.current, _pistol)
	assert_eq(_mount.ammo(), 2, "and no fresh paint for nothing")
	assert_signal_not_emitted(_mount, "weapon_changed")


func test_a_marker_held_down_fires_at_its_own_rate_not_rounded_to_whole_frames() -> void:
	var fast: WeaponDef = _weapon(&"fast", 500, 0.075, 1.0)
	_mount.set_loadout([fast], &"fast")
	var shots: int = 0
	# Six seconds of 60 frames a second with the trigger held: 0.075 s is four and a half frames.
	for frame: int in 360:
		_mount.tick(1.0 / 60.0)
		if _mount.try_fire(ORIGIN, AIM, _rng):
			shots += 1
	assert_between(shots, 79, 81, "80 shots in six seconds, not the 72 that five-frame gaps give")


func test_time_spent_not_firing_is_not_saved_up() -> void:
	var slow: WeaponDef = _weapon(&"slow", 50, 0.5, 1.0)
	_mount.set_loadout([slow], &"slow")
	for frame: int in 120:
		_mount.tick(1.0 / 60.0)
	assert_true(_mount.try_fire(ORIGIN, AIM, _rng))
	_mount.tick(1.0 / 60.0)
	assert_false(_mount.try_fire(ORIGIN, AIM, _rng), "two idle seconds do not buy a second shot")


func _weapon(key: StringName, magazine: int, fire_interval: float, reload_time: float) -> WeaponDef:
	var def := WeaponDef.new()
	def.key = key
	def.magazine = magazine
	def.fire_interval = fire_interval
	def.reload_time = reload_time
	def.pellets = 1
	def.spread = 0.01
	return def
