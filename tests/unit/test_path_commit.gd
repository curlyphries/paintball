extends GutTest
## PathCommit: how long a walker keeps its path before asking for a fresh one, and how
## that wait grows when fresh paths keep turning the walker right round.

const NORTH := Vector3(0, 0, -1)
const SOUTH := Vector3(0, 0, 1)
const EAST := Vector3(1, 0, 0)

var _commit: PathCommit


func before_each() -> void:
	_commit = PathCommit.new()


func test_the_wait_starts_short() -> void:
	assert_eq(_commit.seconds(), PathCommit.BASE_SECONDS)


func test_a_fresh_path_that_goes_the_same_way_keeps_the_short_wait() -> void:
	assert_eq(_commit.note_fresh_path(NORTH, NORTH), PathCommit.BASE_SECONDS)
	assert_eq(_commit.note_fresh_path(NORTH, EAST), PathCommit.BASE_SECONDS, "a corner is fine")
	assert_eq(_commit.about_faces, 0)


func test_a_fresh_path_that_turns_right_round_doubles_the_wait() -> void:
	assert_eq(_commit.note_fresh_path(NORTH, SOUTH), PathCommit.BASE_SECONDS * 2.0)
	assert_eq(_commit.note_fresh_path(SOUTH, NORTH), PathCommit.BASE_SECONDS * 4.0)
	assert_eq(_commit.about_faces, 2)


func test_the_wait_stops_growing() -> void:
	var way: Vector3 = NORTH
	for flip: int in 12:
		_commit.note_fresh_path(way, -way)
		way = -way
	assert_eq(_commit.seconds(), PathCommit.MAX_SECONDS)


func test_no_heading_yet_is_not_an_about_face() -> void:
	assert_eq(_commit.note_fresh_path(Vector3.ZERO, SOUTH), PathCommit.BASE_SECONDS)
	assert_eq(_commit.note_fresh_path(NORTH, Vector3.ZERO), PathCommit.BASE_SECONDS)


func test_a_new_goal_starts_short_again() -> void:
	_commit.note_goal(Vector3(10, 0, 10))
	_commit.note_fresh_path(NORTH, SOUTH)
	_commit.note_goal(Vector3(10.5, 0, 10))
	assert_gt(
		_commit.seconds(), PathCommit.BASE_SECONDS, "a goal that only creeps is the same trip"
	)
	_commit.note_goal(Vector3(30, 0, 10))
	assert_eq(_commit.seconds(), PathCommit.BASE_SECONDS)


func test_stopping_starts_short_again() -> void:
	_commit.note_fresh_path(NORTH, SOUTH)
	_commit.reset()
	assert_eq(_commit.seconds(), PathCommit.BASE_SECONDS)


func test_the_navigator_forgets_the_wait_when_it_stops() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	var ctx: MatchContext = BotTestKit.make_context(map)
	autofree(ctx.events)
	var body: Combatant = BotTestKit.make_body(ctx, self, 100, BotTestKit.RED, Vector3.ZERO)
	autofree(body)
	body.navigator.go_to(Vector3(0, 0, -20))
	assert_true(body.navigator.is_active())
	assert_eq(body.navigator.about_faces(), 0, "a straight walk has no about-faces")
	body.navigator.stop()
	assert_false(body.navigator.is_active())
