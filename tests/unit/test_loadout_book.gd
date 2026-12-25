extends GutTest
## LoadoutBook: the main marker each body brings next, plus what rides along.

const ME := 1

var _book: LoadoutBook
var _events: MatchEvents
var _rifle: WeaponDef
var _smg: WeaponDef
var _sniper: WeaponDef
var _pistol: WeaponDef


func before_each() -> void:
	_events = MatchEvents.new()
	add_child_autofree(_events)
	_book = LoadoutBook.new()
	_book.setup(_events)
	_rifle = _weapon(&"rifle")
	_smg = _weapon(&"smg")
	_sniper = _weapon(&"sniper")
	_pistol = _weapon(&"pistol")
	watch_signals(_events)


func test_somebody_unknown_has_no_choices_and_carries_nothing() -> void:
	assert_false(_book.has_choices(ME))
	assert_eq(_book.defs_for(ME).size(), 0)
	assert_null(_book.picked(ME))
	assert_false(_book.choose(ME, 0))


func test_the_first_marker_is_picked_until_told_otherwise() -> void:
	_book.offer(ME, [_rifle, _smg], [_pistol])
	assert_eq(_book.picked(ME), _rifle)
	assert_eq(_book.defs_for(ME), [_rifle, _pistol])


func test_an_offer_can_start_on_the_marker_last_used() -> void:
	_book.offer(ME, [_rifle, _smg, _sniper], [_pistol], &"sniper")
	assert_eq(_book.picked(ME), _sniper)
	_book.offer(ME, [_rifle, _smg], [_pistol], &"no_such")
	assert_eq(_book.picked(ME), _rifle, "an unknown key falls back to the first")


func test_choosing_changes_what_is_carried_and_tells_everyone_once() -> void:
	_book.offer(ME, [_rifle, _smg], [_pistol])
	assert_true(_book.choose(ME, 1))
	assert_eq(_book.defs_for(ME), [_smg, _pistol])
	assert_true(_book.choose(ME, 1), "picking it again is fine")
	assert_signal_emit_count(_events, "loadout_chosen", 2, "the offer and the one real change")


func test_a_slot_with_nothing_in_it_changes_nothing() -> void:
	_book.offer(ME, [_rifle, _smg], [_pistol])
	assert_false(_book.choose(ME, 2))
	assert_false(_book.choose(ME, -1))
	assert_eq(_book.picked(ME), _rifle)


func test_stepping_wraps_around_both_ways() -> void:
	_book.offer(ME, [_rifle, _smg, _sniper], [_pistol])
	_book.step(ME, -1)
	assert_eq(_book.picked(ME), _sniper)
	_book.step(ME, 1)
	assert_eq(_book.picked(ME), _rifle)


func test_stepping_with_one_marker_does_nothing() -> void:
	_book.offer(ME, [_rifle], [_pistol])
	_book.step(ME, 1)
	assert_eq(_book.picked(ME), _rifle)
	assert_signal_emit_count(_events, "loadout_chosen", 1)


func test_the_backup_is_not_carried_twice() -> void:
	_book.offer(ME, [_pistol], [_rifle, _pistol])
	assert_eq(_book.defs_for(ME), [_pistol, _rifle])


func test_forgetting_somebody_takes_their_choices_away() -> void:
	_book.offer(ME, [_rifle], [_pistol])
	_book.forget(ME)
	assert_false(_book.has_choices(ME))
	assert_eq(_book.defs_for(ME).size(), 0)


func test_it_works_with_nobody_listening() -> void:
	var quiet := LoadoutBook.new()
	quiet.offer(ME, [_rifle, _smg], [])
	assert_true(quiet.choose(ME, 1))
	assert_eq(quiet.defs_for(ME), [_smg])


func _weapon(key: StringName) -> WeaponDef:
	var def := WeaponDef.new()
	def.key = key
	return def
