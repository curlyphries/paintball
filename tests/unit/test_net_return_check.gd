extends GutTest
## RemoteBodies and where a tagged body may come back: another machine's word that its body
## is back in is only taken if the place is one of the map's and is not one its team is
## barred from, or, in a match set to that, if it is on its own base. OTHER is on Blue, so
## the Red base is barred to it.

const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
const HOST := 1
const GUEST := 2
const OTHER := 3
## Somebody else whose states keep arriving: the host's own body.
const GUEST_FRIEND := 1

var _fixture: RefCounted
var _ctx: MatchContext
var _bodies: RemoteBodies
var _stats: NetStats
var _now_msec: int = 100000


func before_each() -> void:
	_fixture = Fixture.new(self, GUEST, &"tdm")
	_ctx = _fixture.ctx
	_stats = NetStats.new()
	_bodies = RemoteBodies.new()
	_bodies.setup(_ctx, _stats)
	_bodies.clock = func() -> int: return _now_msec
	_fixture.go_live()
	_add_places()


func after_each() -> void:
	_fixture.close()


func test_an_honest_return_at_one_of_the_maps_places_is_believed() -> void:
	var place := Vector3(0.0, 0.0, -15.0)
	_tag_and_wait(OTHER)
	_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
	assert_true(_fixture.body(OTHER).is_in_play())
	assert_eq(_stats.returns_refused, 0)
	_tag_and_wait(OTHER)
	# A crowded place moves its body a step to the side. That is still the place.
	var aside: Vector3 = place + Vector3(1.3, 0.0, 0.0)
	_bodies.apply_back_in({"id": OTHER, "position": aside, "yaw": 0.0}, false)
	assert_true(_fixture.body(OTHER).is_in_play())
	assert_eq(_stats.returns_refused, 0)


func test_a_return_that_is_not_at_any_of_the_maps_places_is_refused() -> void:
	_tag_and_wait(OTHER)
	var nowhere := Vector3(7.0, 0.0, 4.0)
	_bodies.apply_back_in({"id": OTHER, "position": nowhere, "yaw": 0.0}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT)
	assert_eq(_stats.returns_refused, 1)
	assert_string_contains(_bodies.last_refusal, "from anywhere a body comes back in")


func test_a_body_cannot_claim_to_come_back_in_the_other_teams_base() -> void:
	var red_base: Vector3 = _ctx.map.base_position(Fixture.RED)
	_tag_and_wait(OTHER)
	_bodies.apply_back_in({"id": OTHER, "position": red_base, "yaw": 0.0}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT)
	assert_eq(_stats.returns_refused, 1)
	assert_string_contains(_bodies.last_refusal, "other team's base")
	# Its owner keeps saying it is in play there. Here it stays out for as long as it
	# stands there, however long that is.
	for step: int in 60:
		_now_msec += 200
		_state(OTHER, red_base, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, "twelve seconds of saying so")
	# Once it is somewhere it could have come back, it is believed like any other body.
	var outside := Vector3(-15.0, 0.0, -15.0)
	for step: int in 7:
		_now_msec += 200
		_state(OTHER, outside, false)
	assert_true(_fixture.body(OTHER).is_in_play())
	assert_almost_eq(_fixture.body(OTHER).global_position.distance_to(outside), 0.0, 0.5)


func test_a_body_whose_return_was_lost_is_still_put_right_wherever_it_has_got_to() -> void:
	var red_base: Vector3 = _ctx.map.base_position(Fixture.RED)
	_tag_and_wait(OTHER)
	# No return ever arrived, and by now the body has walked into the Red base. Nothing
	# was refused, so its owner's word is taken after the usual second.
	for step: int in 7:
		_now_msec += 200
		_state(OTHER, red_base, false)
	assert_true(_fixture.body(OTHER).is_in_play())
	assert_eq(_stats.returns_refused, 0)


func test_where_bodies_come_back_at_their_base_a_spot_there_is_believed() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	for spot: Transform3D in _ctx.map.base_spawns(Fixture.BLUE):
		_tag_and_wait(OTHER)
		# A crowded spot moves its body a step to the side. That is still the spot.
		var aside: Vector3 = spot.origin + Vector3(Spawner.CROWDED_SHIFT, 0.0, 0.0)
		_bodies.apply_back_in({"id": OTHER, "position": aside, "yaw": 0.0}, false)
		assert_true(_fixture.body(OTHER).is_in_play(), str(spot.origin))
	assert_eq(_stats.returns_refused, 0)


func test_where_bodies_come_back_at_their_base_nowhere_else_is_believed() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	# A fine place to come back somewhere new, and the other team's base.
	for place: Vector3 in [Vector3(0.0, 0.0, -15.0), _ctx.map.base_position(Fixture.RED)]:
		_stats.returns_refused = 0
		_tag_and_wait(OTHER)
		_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
		assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, str(place))
		assert_eq(_stats.returns_refused, 1)
		assert_string_contains(_bodies.last_refusal, "its own base")
		_bodies.apply_back_in(
			{"id": OTHER, "position": _ctx.map.base_spawns(Fixture.BLUE)[0].origin, "yaw": 0.0},
			false
		)
		assert_true(_fixture.body(OTHER).is_in_play(), "and its own base is believed after all")


func test_the_least_time_out_follows_the_modes_wait() -> void:
	var place := Vector3(0.0, 0.0, -15.0)
	_ctx.config.respawn_seconds = 1.5
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": place}, false)
	_now_msec += 1000
	_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT, "sooner than the wait")
	assert_string_contains(_bodies.last_refusal, "sooner")
	_now_msec += 300
	_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
	assert_true(_fixture.body(OTHER).is_in_play(), "1.3 s is most of a 1.5 s wait")


## Gives the fixture's bare field a map with bases, posts and routes, and the service
## that knows its places.
func _add_places() -> void:
	_fixture.world.add_child(BotTestKit.make_marked_map())
	_ctx.map = MapContract.from_map(_fixture.world, 2)
	_ctx.returns = ReturnSpots.new()
	_ctx.returns.setup(_ctx)


## Tags a body and lets long enough pass that a return is not too soon.
func _tag_and_wait(id: int) -> void:
	var spot: Vector3 = _fixture.body(id).global_position
	_bodies.apply_tag({"id": id, "by": HOST, "position": spot}, false)
	_now_msec += 4000


## A browser tab left in the background stops, and gets everything it missed in one lump
## when it wakes: the tag and the return that followed it three seconds later arrive in
## the same moment. That return is honest, so it is believed.
func test_a_machine_that_has_just_woken_does_not_call_an_honest_return_too_soon() -> void:
	var place := Vector3(0.0, 0.0, -15.0)
	var spot: Vector3 = _fixture.body(OTHER).global_position
	# Awake: states come in ten times a second.
	for step: int in 5:
		_now_msec += 100
		_state(GUEST_FRIEND, _fixture.body(GUEST_FRIEND).global_position, false)
	# Asleep for twelve seconds. Then the tag and the return, read one after the other.
	_now_msec += 12000
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": spot}, false)
	_now_msec += 5
	_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
	assert_true(_fixture.body(OTHER).is_in_play(), "an honest return, read late")
	assert_eq(_stats.returns_refused, 0)
	# Awake again, a return on the heels of a tag is as unbelievable as it ever was.
	for step: int in 30:
		_now_msec += 100
		_state(GUEST_FRIEND, _fixture.body(GUEST_FRIEND).global_position, false)
	_bodies.apply_tag({"id": OTHER, "by": HOST, "position": place}, false)
	_now_msec += 300
	_bodies.apply_back_in({"id": OTHER, "position": place, "yaw": 0.0}, false)
	assert_eq(_fixture.body(OTHER).status, Combatant.Status.OUT)
	assert_eq(_stats.returns_refused, 1)
	assert_string_contains(_bodies.last_refusal, "sooner")


func _state(id: int, position: Vector3, out: bool) -> void:
	var entry: Dictionary = {
		"id": id,
		"position": position,
		"yaw": 0.0,
		"pitch": 0.0,
		"crouch": false,
		"sprint": false,
		"out": out,
		"weapon": &"",
	}
	_bodies.apply_state(entry, false)
