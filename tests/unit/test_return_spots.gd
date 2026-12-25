extends GutTest
## ReturnSpots on a real field: a tagged body comes back at one of the map's places, never
## in the other team's base, near an enemy or where an enemy can see it, and another
## machine's claim to have come back somewhere is checked the same way.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const MATE := 2
const FOE := 51
const RED := FieldKit.RED
const BLUE := FieldKit.BLUE
const FAR_OFF := Vector3(0.0, -500.0, 0.0)

var _field: RefCounted
var _ctx: MatchContext
var _spots: ReturnSpots
var _me: Combatant
var _mate: Combatant
var _foe: Combatant


func before_each() -> void:
	await _start(&"tdm")


func after_each() -> void:
	_field.close()


func test_the_maps_places_are_on_offer() -> void:
	var places: Array[Vector3] = _spots.places()
	# Two bases, a post a side on the ground and six route stops (the two in the middle are
	# on both teams' routes, and are one place each). The posts up in the air are not on
	# the floor, so they are left out.
	assert_eq(places.size(), 10, str(places))
	assert_true(_has_place(Vector3(-25.0, 0.0, 0.0)), "your own base is one of them")
	assert_true(_has_place(Vector3(0.0, 0.0, 15.0)), "so is a stop on a route")
	assert_false(_has_place(Vector3(18.0, 3.0, 6.0)), "a post nobody can stand at is not")


func test_nobody_comes_back_in_the_other_teams_base_or_on_top_of_an_enemy() -> void:
	# The enemy stands in the middle with a wall on every side, so it sees nobody and
	# only how near it is can spoil a place.
	_foe.global_position = Vector3(0.0, 0.05, 0.0)
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var size := Vector3(0.5, 6.0, 6.0) if absf(side.x) > 0.5 else Vector3(6.0, 6.0, 0.5)
		_field.add_box(side * 2.5 + Vector3.UP * 2.0, size)
	await wait_physics_frames(2)
	var rules: ReturnRules = _ctx.return_rules()
	var seen: Dictionary[Vector3, bool] = {}
	for turn: int in 80:
		var spot: Vector3 = _come_back(_me)
		seen[spot] = true
		assert_false(_ctx.map.is_in_base(BLUE, spot), "never in the Blue base: %s" % spot)
		assert_gte(spot.distance_to(_foe.global_position), rules.enemy_distance, str(spot))
	assert_gt(seen.size(), 3, "and not always the same place")
	assert_eq(_spots.relaxed_counts.get(ReturnChooser.Level.EVERYTHING, 0), 80)


func test_nobody_comes_back_where_an_enemy_can_see_them() -> void:
	# The enemy stands at the Red end looking down the map. A long wall hides the north half.
	_foe.global_position = Vector3(-2.0, 0.05, 12.0)
	_field.add_box(Vector3(0.0, 2.0, 2.0), Vector3(120.0, 6.0, 0.5))
	await wait_physics_frames(2)
	for turn: int in 60:
		var spot: Vector3 = _come_back(_me)
		assert_lt(spot.z, 2.0, "behind the wall from the enemy: %s" % spot)


func test_nobody_comes_back_where_they_were_just_tagged() -> void:
	_foe.global_position = FAR_OFF
	var stop := Vector3(0.0, 0.0, -15.0)
	_me.global_position = stop + Vector3(1.0, 0.05, 0.0)
	_ctx.tags.apply_tag(ME, FOE, _me.chest_position())
	for turn: int in 60:
		var spot: Transform3D = _spots.pick(_me)
		assert_gt(spot.origin.distance_to(stop), _ctx.return_rules().tag_spot_distance)
		_spots.advance(10.0)


func test_two_bodies_coming_back_in_the_same_instant_get_different_places() -> void:
	_foe.global_position = FAR_OFF
	for turn: int in 60:
		_ctx.tags.apply_tag(ME, FOE, _me.chest_position())
		_ctx.tags.apply_tag(MATE, FOE, _mate.chest_position())
		var first: Transform3D = _spots.pick(_me)
		var second: Transform3D = _spots.pick(_mate)
		assert_gt(
			first.origin.distance_to(second.origin),
			_ctx.return_rules().crowd_distance,
			"turn %d" % turn
		)
		_me.put_in_play(first.origin, 0.0)
		_mate.put_in_play(second.origin, 0.0)
		_spots.advance(10.0)


## A place an enemy was given a blink ago has no body on it yet. It still counts as an
## enemy, so the two sides are a safe distance apart when they both appear.
func test_an_enemy_who_came_back_a_moment_ago_keeps_you_a_safe_distance_off() -> void:
	var rules: ReturnRules = _ctx.return_rules()
	for turn: int in 60:
		_foe.global_position = FAR_OFF
		_ctx.tags.apply_tag(FOE, ME, _foe.chest_position())
		_ctx.tags.apply_tag(ME, FOE, _me.chest_position())
		var theirs: Transform3D = _spots.pick(_foe)
		var mine: Transform3D = _spots.pick(_me)
		assert_gte(
			mine.origin.distance_to(theirs.origin),
			rules.enemy_distance,
			"turn %d: %s and %s" % [turn, mine.origin, theirs.origin]
		)
		_foe.put_in_play(FAR_OFF, 0.0)
		_me.put_in_play(mine.origin, 0.0)
		_spots.advance(10.0)


func test_a_teammate_who_came_back_a_moment_ago_only_keeps_their_own_place() -> void:
	_foe.global_position = FAR_OFF
	var near: int = 0
	for turn: int in 80:
		_ctx.tags.apply_tag(ME, FOE, _me.chest_position())
		_ctx.tags.apply_tag(MATE, FOE, _mate.chest_position())
		var first: Transform3D = _spots.pick(_me)
		var second: Transform3D = _spots.pick(_mate)
		if first.origin.distance_to(second.origin) < _ctx.return_rules().enemy_distance:
			near += 1
		_me.put_in_play(first.origin, 0.0)
		_mate.put_in_play(second.origin, 0.0)
		_spots.advance(10.0)
	assert_gt(near, 0, "friends may land near each other")


func test_a_body_is_placed_even_when_an_enemy_stands_on_every_place() -> void:
	var id: int = 60
	for place: Vector3 in _spots.places():
		_field.add_body(id, BLUE, place + Vector3(0.0, 0.05, 0.0))
		id += 1
	var spot: Transform3D = _spots.pick(_me)
	assert_false(_ctx.map.is_in_base(BLUE, spot.origin), "still not in their base")
	assert_gte(_spots.relaxed_counts.get(ReturnChooser.Level.TAKEN, 0), 1)


func test_an_honest_return_is_believed_and_a_step_to_the_side_is_too() -> void:
	for place: Vector3 in _spots.places():
		if _ctx.map.is_in_base(BLUE, place):
			continue
		assert_eq(_spots.problem_with(_me, place), "", str(place))
		assert_eq(_spots.problem_with(_me, place + Vector3(1.3, 0.0, 0.0)), "", "a step aside")


func test_a_return_nowhere_near_a_place_is_not_believed() -> void:
	var problem: String = _spots.problem_with(_me, Vector3(7.0, 0.0, 3.0))
	assert_string_contains(problem, "from anywhere a body comes back in")


func test_a_return_in_the_other_teams_base_is_not_believed() -> void:
	var base: Vector3 = _ctx.map.base_position(BLUE)
	assert_string_contains(_spots.problem_with(_me, base), "other team's base")
	assert_ne(_spots.barred_problem(_me, base), "")
	assert_eq(_spots.problem_with(_foe, base), "", "it is their own base: fine for them")


func test_with_everyone_on_their_own_no_base_is_barred() -> void:
	var base: Vector3 = _ctx.map.base_position(BLUE)
	assert_true(_spots.scene_for(_me).is_barred(base), "with two teams the other base is")
	_field.close()
	await _start(&"ffa")
	assert_true(_spots.scene_for(_me).barred.is_empty())
	assert_eq(_spots.barred_problem(_me, base), "")


## Another machine put its body on the place this machine had just given one of its own.
## The body with the higher id is the one that moves, and it only moves a step.
func test_the_higher_id_steps_aside_when_two_machines_pick_the_same_place() -> void:
	_foe.global_position = FAR_OFF
	var spot: Vector3 = _come_back(_mate, false)
	_ctx.events.combatant_back_in.emit(ME, spot)
	var moved: float = _mate.global_position.distance_to(spot)
	assert_between(moved, 0.5, 2.0, "a step to the side, %.1f m" % moved)
	assert_eq(_spots.problem_with(_mate, _mate.global_position), "", "still a believable place")
	_spots.advance(10.0)
	var again: Vector3 = _come_back(_me, false)
	_ctx.events.combatant_back_in.emit(MATE, again)
	assert_almost_eq(_me.global_position.distance_to(again), 0.0, 0.01, "the lower id stays put")
	_spots.advance(10.0)
	var later: Vector3 = _come_back(_mate)
	_ctx.events.combatant_back_in.emit(ME, later)
	assert_almost_eq(_mate.global_position.distance_to(later), 0.0, 0.01, "old news moves nobody")


func _start(mode_key: StringName) -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_ctx.config = _ctx.catalog.mode(mode_key).duplicate() as ModeConfig
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_field.add_floor()
	_field.world.add_child(BotTestKit.make_marked_map())
	await _add_walkable_floor()
	_ctx.map = MapContract.from_map(_field.world, 2)
	_me = _field.add_body(ME, RED, Vector3(-25.0, 0.05, 2.0), false)
	_mate = _field.add_body(MATE, RED, Vector3(-25.0, 0.05, -2.0))
	_foe = _field.add_body(FOE, BLUE, Vector3(25.0, 0.05, 0.0))
	_ctx.local_id = ME
	_spots = ReturnSpots.new()
	_spots.setup(_ctx)
	_ctx.returns = _spots


func _has_place(wanted: Vector3) -> bool:
	for place: Vector3 in _spots.places():
		if place.distance_to(wanted) < 0.6:
			return true
	return false


## A flat sheet of walkable mesh under the whole field, in the tree and ready for queries.
func _add_walkable_floor() -> void:
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array(
		[Vector3(-40, 0, -30), Vector3(40, 0, -30), Vector3(40, 0, 30), Vector3(-40, 0, 30)]
	)
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	_field.world.add_child(region)
	var nav_map: RID = _field.world.get_world_3d().navigation_map
	var far_corner := Vector3(38.0, 0.0, 28.0)
	for frame: int in 30:
		await wait_physics_frames(1)
		NavigationServer3D.map_force_update(nav_map)
		var reached: bool = (
			NavigationServer3D.map_get_closest_point(nav_map, far_corner).distance_to(far_corner)
			< 0.6
		)
		var nothing_stale: bool = (
			NavigationServer3D.map_get_closest_point(nav_map, Vector3(65, 0, 65)).x < 41.0
		)
		if reached and nothing_stale:
			return


## Tags a body where it stands, brings it back and says where it landed. Unless told not
## to, it then lets enough time pass that the place is free again for the next turn.
func _come_back(body: Combatant, let_time_pass: bool = true) -> Vector3:
	_ctx.tags.apply_tag(body.id, FOE, body.chest_position())
	var spot: Transform3D = _spots.pick(body)
	body.put_in_play(spot.origin, spot.basis.get_euler().y)
	_ctx.events.combatant_back_in.emit(body.id, spot.origin)
	if let_time_pass:
		_spots.advance(10.0)
	return spot.origin
