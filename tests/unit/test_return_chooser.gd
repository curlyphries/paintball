extends GutTest
## ReturnChooser: a tagged player comes back at a random place that no rule spoils, the
## rules are let go in one fixed order when nothing passes, and a body is always placed.

const SEED := 20261224

var _rules: ReturnRules
var _rng: RandomNumberGenerator
var _chooser: ReturnChooser
var _scene: ReturnScene


func before_each() -> void:
	_rules = ReturnRules.new()
	_rules.enemy_distance = 18.0
	_rules.tag_spot_distance = 8.0
	_rules.crowd_distance = 2.5
	_rules.sight_distance = 70.0
	_rng = RandomNumberGenerator.new()
	_rng.seed = SEED
	_chooser = ReturnChooser.new(_rules)
	_scene = ReturnScene.new()


func test_no_places_is_no_pick() -> void:
	assert_eq(_chooser.pick(_scene, _rng), -1)


func test_with_nothing_to_spoil_them_every_place_gets_its_turn() -> void:
	_scene.places = _row(6)
	var seen: Dictionary[int, bool] = {}
	for turn: int in 200:
		seen[_chooser.pick(_scene, _rng)] = true
		assert_eq(_chooser.relaxed, ReturnChooser.Level.EVERYTHING)
	assert_eq(seen.size(), 6, "random, not always the same one")


func test_the_same_seed_gives_the_same_picks() -> void:
	_scene.places = _row(8)
	var first: Array[int] = _picks(20)
	_rng.seed = SEED
	assert_eq(_picks(20), first)


func test_a_place_near_an_enemy_is_thrown_out() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(40, 0, 0)]
	_scene.enemies = [Vector3(10, 0, 0)]
	for turn: int in 30:
		assert_eq(_chooser.pick(_scene, _rng), 1, "17.99 m is too near, 30 m is fine")
	assert_eq(_chooser.relaxed, ReturnChooser.Level.EVERYTHING)


func test_a_place_an_enemy_can_see_is_thrown_out() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(0, 0, 60)]
	_scene.enemies = [Vector3(30, 0, 0)]
	_scene.sees = func(_enemy: int, place: Vector3) -> bool: return place.z < 1.0
	for turn: int in 30:
		assert_eq(_chooser.pick(_scene, _rng), 1)


func test_an_enemy_too_far_off_to_matter_does_not_spoil_a_place_by_seeing_it() -> void:
	_scene.places = [Vector3(0, 0, 0)]
	_scene.enemies = [Vector3(90, 0, 0)]
	_scene.sees = func(_enemy: int, _place: Vector3) -> bool: return true
	assert_eq(_chooser.pick(_scene, _rng), 0)
	assert_eq(_chooser.relaxed, ReturnChooser.Level.EVERYTHING)


func test_the_other_teams_base_is_thrown_out() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(50, 0, 0)]
	_scene.bar(Vector3(52, 0, 0), 6.0)
	for turn: int in 30:
		assert_eq(_chooser.pick(_scene, _rng), 0)


func test_the_spot_you_were_just_tagged_at_is_thrown_out() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(50, 0, 0)]
	_scene.tag_spot = Vector3(3, 0, 0)
	for turn: int in 30:
		assert_eq(_chooser.pick(_scene, _rng), 1)


func test_a_place_somebody_stands_on_is_thrown_out() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(50, 0, 0)]
	_scene.taken = [Vector3(1, 0, 0)]
	for turn: int in 30:
		assert_eq(_chooser.pick(_scene, _rng), 1)


func test_two_players_in_the_same_instant_never_get_the_same_place() -> void:
	_scene.places = _row(4)
	for turn: int in 50:
		_scene.taken.clear()
		var first: int = _chooser.pick(_scene, _rng)
		# What the match does: the place just handed out is taken for the next one.
		_scene.taken.append(_scene.places[first])
		var second: int = _chooser.pick(_scene, _rng)
		assert_ne(second, first)
		assert_eq(_chooser.relaxed, ReturnChooser.Level.EVERYTHING)


func test_the_tag_spot_is_the_first_rule_to_go() -> void:
	_scene.places = [Vector3(0, 0, 0)]
	_scene.tag_spot = Vector3(1, 0, 0)
	assert_eq(_chooser.pick(_scene, _rng), 0)
	assert_eq(_chooser.relaxed, ReturnChooser.Level.TAG_SPOT)


func test_then_the_line_of_sight() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(0, 0, 40)]
	_scene.enemies = [Vector3(30, 0, 0), Vector3(30, 0, 30)]
	_scene.sees = func(_enemy: int, _place: Vector3) -> bool: return true
	# 30 m from the nearer enemy against 31.6 m: seen either way, so the furthest is taken.
	assert_eq(_chooser.pick(_scene, _rng), 1)
	assert_eq(_chooser.relaxed, ReturnChooser.Level.IN_SIGHT)


func test_then_half_the_safe_distance() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(4, 0, 0)]
	_scene.enemies = [Vector3(14, 0, 0)]
	assert_eq(_chooser.pick(_scene, _rng), 0, "14 m and 10 m both pass at 9 m: take 14")
	assert_eq(_chooser.relaxed, ReturnChooser.Level.HALF_DISTANCE)


func test_then_any_distance_and_still_the_furthest() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(2, 0, 0)]
	_scene.enemies = [Vector3(8, 0, 0)]
	assert_eq(_chooser.pick(_scene, _rng), 0)
	assert_eq(_chooser.relaxed, ReturnChooser.Level.ANY_DISTANCE)


func test_then_a_place_somebody_is_standing_on() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(30, 0, 0)]
	_scene.taken = [Vector3(0, 0, 0), Vector3(30, 0, 0)]
	_scene.enemies = [Vector3(0, 0, 0)]
	assert_eq(_chooser.pick(_scene, _rng), 1, "the one furthest from the enemy")
	assert_eq(_chooser.relaxed, ReturnChooser.Level.TAKEN)


func test_the_other_teams_base_is_only_used_when_the_map_has_nowhere_else() -> void:
	_scene.places = [Vector3(0, 0, 0), Vector3(50, 0, 0)]
	_scene.bar(Vector3(50, 0, 0), 6.0)
	# An enemy and a teammate both on the only other place: that still beats their base.
	_scene.enemies = [Vector3(0.5, 0, 0)]
	_scene.taken = [Vector3(0.5, 0, 0), Vector3(0, 0, 0.5)]
	assert_eq(_chooser.pick(_scene, _rng), 0)
	assert_eq(_chooser.relaxed, ReturnChooser.Level.TAKEN)
	_scene.places = [Vector3(50, 0, 0)]
	assert_eq(_chooser.pick(_scene, _rng), 0, "never fails to place a body")
	assert_eq(_chooser.relaxed, ReturnChooser.Level.BARRED)


func test_every_scene_gets_a_place_whatever_is_in_it() -> void:
	for turn: int in 300:
		var scene := ReturnScene.new()
		for index: int in _rng.randi_range(1, 12):
			scene.places.append(_anywhere())
		for index: int in _rng.randi_range(0, 8):
			scene.enemies.append(_anywhere())
		for index: int in _rng.randi_range(0, 8):
			scene.taken.append(_anywhere())
		scene.bar(_anywhere(), _rng.randf_range(2.0, 30.0))
		scene.tag_spot = _anywhere()
		scene.sees = func(enemy: int, _place: Vector3) -> bool: return enemy % 2 == 0
		var index: int = _chooser.pick(scene, _rng)
		assert_between(index, 0, scene.places.size() - 1)


func test_no_line_is_looked_along_twice_in_one_pick() -> void:
	_scene.places = _row(5)
	_scene.enemies = [Vector3(100, 0, 30)]
	_rules.sight_distance = 500.0
	var asked: Array[int] = [0]
	_scene.sees = func(_enemy: int, _place: Vector3) -> bool:
		asked[0] += 1
		return true
	_chooser.pick(_scene, _rng)
	assert_eq(asked[0], 5, "once a place, though two levels of rules asked")


func _row(count: int) -> Array[Vector3]:
	var places: Array[Vector3] = []
	for index: int in count:
		places.append(Vector3(float(index) * 10.0, 0.0, 0.0))
	return places


func _picks(count: int) -> Array[int]:
	var picks: Array[int] = []
	for turn: int in count:
		picks.append(_chooser.pick(_scene, _rng))
	return picks


func _anywhere() -> Vector3:
	return Vector3(_rng.randf_range(-40.0, 40.0), 0.0, _rng.randf_range(-40.0, 40.0))
