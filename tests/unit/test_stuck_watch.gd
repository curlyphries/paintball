extends GutTest
## StuckWatch: the count the soak and the pacing run use for bodies that want to move
## and get nowhere. It has to see a body that wiggles on the spot, and leave alone one
## that is walking, standing still on purpose or following somebody.

const TICK := 1.0 / 60.0

var _ctx: MatchContext
var _body: Combatant
var _watch: StuckWatch


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_body = BotTestKit.make_body(_ctx, self, 100, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_watch = StuckWatch.new()


func test_a_body_walking_to_its_goal_is_not_stuck() -> void:
	_body.navigator.go_to(Vector3(0, 0, -200))
	for step: int in 900:
		_body.global_position += Vector3(0, 0, -4.0) * TICK
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 0)


func test_a_body_that_does_not_move_at_all_is_stuck() -> void:
	_body.navigator.go_to(Vector3(0, 0, -200))
	for step: int in 330:
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 1, "five seconds with a goal and no ground gained")


func test_a_body_that_walks_to_and_fro_on_the_spot_is_stuck() -> void:
	# What the old count missed: plenty of ground covered, none of it gained.
	_body.navigator.go_to(Vector3(0, 0, -200))
	for step: int in 660:
		var way: float = 1.0 if posmod(step, 48) < 24 else -1.0
		_body.global_position += Vector3(way * 3.0, 0, 0) * TICK
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 2, "two five-second stretches of to and fro")
	assert_string_contains(_watch.lines[0], "covered")


func test_a_body_with_nowhere_to_go_is_not_stuck() -> void:
	for step: int in 660:
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 0, "standing still on purpose is not a jam")


func test_a_goal_that_moves_starts_the_count_again() -> void:
	# Following somebody who circles: the body turns on the spot and that is fine.
	for step: int in 660:
		var angle: float = step * TICK
		_body.navigator.go_to(Vector3(cos(angle), 0, sin(angle)) * 40.0)
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 0)


func test_a_body_that_is_out_is_not_going_anywhere_and_is_never_stuck() -> void:
	_body.status = Combatant.Status.OUT
	_body.navigator.go_to(Vector3(0, 0, -200))
	_body.intent.move = Vector2(0.0, 1.0)
	for step: int in 660:
		_watch.advance(_ctx, TICK, step * TICK)
	assert_eq(_watch.count, 0, "gone from the field: there is nothing to jam")
	assert_eq(_watch.locked_count, 0)
