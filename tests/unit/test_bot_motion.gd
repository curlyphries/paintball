extends GutTest
## BotMotion: walking through the Navigator, giving up on a goal it can't get nearer
## to, and letting go of the path when the trip is over. The body in these tests
## only moves when a test moves it, and standing still is exactly what "stuck" looks like.

const TICK := 0.05
const GOAL := Vector3(0, 0, -20)

var _ctx: MatchContext
var _body: Combatant
var _motion: BotMotion
var _footing: BotFooting


func before_each() -> void:
	var map: Node3D = BotTestKit.make_plain_map()
	add_child_autofree(map)
	_ctx = BotTestKit.make_context(map)
	autofree(_ctx.events)
	_body = BotTestKit.make_body(_ctx, self, 100, BotTestKit.RED, Vector3.ZERO)
	autofree(_body)
	_footing = BotFooting.new()
	_footing.setup(_body)
	_motion = BotMotion.new()
	_motion.setup(_body, _ctx, _footing)


func test_travel_walks_toward_the_goal_through_the_navigator() -> void:
	assert_eq(_step(GOAL, true), BotMotion.Result.MOVING)
	assert_true(_body.navigator.is_active())
	assert_eq(_body.navigator.goal(), GOAL)
	assert_gt(_body.intent.move.y, 0.0, "forward, facing the way it walks")
	assert_true(_body.intent.sprint)
	assert_true(_motion.is_travelling())


func test_walking_a_path_is_told_apart_from_dodging_by_hand() -> void:
	await _add_floor(Vector3(60, 0.5, 60))
	_step(GOAL, false)
	assert_true(_motion.is_following_path(), "steering along the path")
	var seconds: float = 0.0
	while not _body.intent.jump and seconds < 5.0:
		_step(GOAL, false)
		seconds += TICK
	_step(GOAL, false)
	assert_false(_motion.is_following_path(), "the hop and the dodge are done by hand")
	_motion.begin_frame()
	assert_false(_motion.is_following_path(), "and a frame with no travel is not a path either")


func test_a_goal_underfoot_is_arrived_at() -> void:
	assert_eq(_step(Vector3(0.3, 0, 0.2), false), BotMotion.Result.ARRIVED)
	assert_false(_motion.is_travelling())


func test_a_bot_that_gets_nowhere_jumps_then_reports_blocked() -> void:
	await _add_floor(Vector3(60, 0.5, 60))
	var jumped: bool = false
	var result: BotMotion.Result = BotMotion.Result.MOVING
	var seconds: float = 0.0
	while result == BotMotion.Result.MOVING and seconds < 10.0:
		_body.intent.jump = false
		result = _step(GOAL, false)
		jumped = jumped or _body.intent.jump
		seconds += TICK
	assert_eq(result, BotMotion.Result.BLOCKED)
	assert_true(jumped, "it should try to hop over whatever is in the way first")
	assert_lt(seconds, 5.0, "it must give up before the soak test calls it stuck")
	assert_false(_body.navigator.is_active(), "a blocked trip lets go of the path")
	assert_eq(_body.intent.move, Vector2.ZERO)


func test_a_stuck_bot_hops_straight_on_first() -> void:
	await _add_floor(Vector3(60, 0.5, 60))
	var seconds: float = 0.0
	while not _body.intent.jump and seconds < 5.0:
		_step(GOAL, false)
		seconds += TICK
	assert_almost_eq(seconds, BotMotion.WINDOW_SECONDS, 0.1, "about half a second of no progress")
	assert_gt(_body.intent.move.y, 0.9, "straight along the path: a hop clears a kerb")
	assert_almost_eq(_body.intent.move.x, 0.0, 0.3)


func test_a_stuck_bot_does_not_hop_sideways_off_a_walkway() -> void:
	# A strip two metres wide with nothing either side: any sideways hop lands in the air.
	await _add_floor(Vector3(2, 0.5, 60))
	var sideways_hop: bool = false
	var result: BotMotion.Result = BotMotion.Result.MOVING
	var seconds: float = 0.0
	while result == BotMotion.Result.MOVING and seconds < 10.0:
		_body.intent.jump = false
		result = _step(GOAL, false)
		sideways_hop = sideways_hop or (_body.intent.jump and absf(_body.intent.move.x) > 0.5)
		seconds += TICK
	assert_eq(result, BotMotion.Result.BLOCKED, "it still tries both sides and gives up")
	assert_false(sideways_hop, "no hop toward a spot with no floor under it")


func test_a_goal_that_keeps_walking_is_not_a_failed_trip() -> void:
	# Forty-five seconds behind somebody walking away: always moving, never arriving.
	var result: BotMotion.Result = BotMotion.Result.MOVING
	for step: int in 900:
		_body.global_position += Vector3(0, 0, -1.0) * TICK
		result = _step(_body.global_position + Vector3(0, 0, -10), false)
		if result != BotMotion.Result.MOVING:
			break
	assert_eq(result, BotMotion.Result.MOVING, "chasing a walking target is not being blocked")


func test_a_bot_walking_to_and_fro_on_the_spot_reports_blocked() -> void:
	# What a path that flips between two ways round does to a bot: two metres one way,
	# two metres back, always moving and never getting anywhere.
	var seconds: float = 0.0
	var result: BotMotion.Result = BotMotion.Result.MOVING
	while result == BotMotion.Result.MOVING and seconds < 60.0:
		var way: float = 1.0 if fmod(seconds, 1.0) < 0.5 else -1.0
		_body.global_position += Vector3(way * 4.0, 0, 0) * TICK
		result = _step(GOAL, false)
		seconds += TICK
	assert_eq(result, BotMotion.Result.BLOCKED)
	assert_between(seconds, BotMotion.NO_HEADWAY_SECONDS - 0.5, BotMotion.NO_HEADWAY_SECONDS + 0.5)


func test_a_goal_that_stays_put_is_given_up_on_in_the_end() -> void:
	# Walking a wide circle for a minute: always getting somewhere, never getting there.
	var seconds: float = 0.0
	var result: BotMotion.Result = BotMotion.Result.MOVING
	while result == BotMotion.Result.MOVING and seconds < 60.0:
		var angle: float = seconds / 10.0
		_body.global_position = Vector3(cos(angle), 0, sin(angle)) * 10.0
		result = _step(GOAL, false)
		seconds += TICK
	assert_eq(result, BotMotion.Result.BLOCKED)
	assert_between(seconds, BotMotion.GIVE_UP_SECONDS - 1.0, BotMotion.GIVE_UP_SECONDS + 1.0)


func test_a_path_that_ends_beside_an_unreachable_goal_counts_as_there() -> void:
	var navigator: FakeNavigator = _use_fake_navigator()
	navigator.reachable = false
	navigator.left = BotMotion.CLOSE_ENOUGH - 0.5
	assert_eq(_step(GOAL, false), BotMotion.Result.ARRIVED, "the goal is inside something")


func test_a_path_that_ends_far_from_an_unreachable_goal_hops_once_then_gives_up() -> void:
	await _add_floor(Vector3(60, 0.5, 60))
	var navigator: FakeNavigator = _use_fake_navigator()
	navigator.reachable = false
	navigator.left = 15.0
	assert_eq(_step(GOAL, false), BotMotion.Result.MOVING)
	assert_true(_body.intent.jump, "off the crate top it is standing on, toward the goal")
	assert_gt(_body.intent.move.y, 0.5, "walking straight at the goal")
	var result: BotMotion.Result = BotMotion.Result.MOVING
	var seconds: float = 0.0
	while result == BotMotion.Result.MOVING and seconds < 5.0:
		result = _step(GOAL, false)
		seconds += TICK
	assert_eq(result, BotMotion.Result.BLOCKED, "still no path after the hop: give up")
	assert_almost_eq(seconds, BotMotion.HOP_SECONDS, 0.2)


func test_the_navigators_word_decides_whether_a_finished_path_got_there() -> void:
	var navigator: FakeNavigator = _use_fake_navigator()
	navigator.reachable = true
	navigator.left = 15.0
	assert_eq(_step(GOAL, false), BotMotion.Result.ARRIVED, "a path led there and it is walked")


func test_no_hop_toward_an_unreachable_goal_past_the_edge() -> void:
	# Floor from z = +5 to z = -5 only. The goal is out past the edge at z = -20.
	await _add_floor(Vector3(10, 0.5, 10))
	_body.global_position = Vector3(0, 0, -2.5)
	var navigator: FakeNavigator = _use_fake_navigator()
	navigator.reachable = false
	navigator.left = 17.5
	assert_eq(_step(GOAL, false), BotMotion.Result.MOVING)
	assert_false(_body.intent.jump, "a jump from here comes down past the edge")


func test_a_frame_without_travel_lets_go_of_the_path() -> void:
	_step(GOAL, false)
	_motion.begin_frame()
	_motion.end_frame()
	assert_false(_body.navigator.is_active(), "or the soak test would think it is still trying")
	assert_false(_motion.is_travelling())


func test_keep_facing_sidesteps_along_the_path_without_turning() -> void:
	# Facing -X, with the goal off to the bot's right down -Z.
	# Half a second: long enough to line up on the path, too short to count as stuck.
	_body.intent.look_yaw = PI * 0.5
	for step: int in 10:
		_motion.begin_frame()
		_body.intent.move = Vector2.ZERO
		_motion.travel(GOAL, false, TICK, true)
	assert_almost_eq(_body.intent.look_yaw, PI * 0.5, 0.0001, "the aim owns the yaw here")
	assert_gt(_body.intent.move.x, 0.8, "walking to its right is walking at the goal")
	assert_almost_eq(_body.intent.move.y, 0.0, 0.2)


func test_a_teammate_on_top_of_the_bot_gets_a_sideways_nudge() -> void:
	var mate: Combatant = BotTestKit.make_body(_ctx, self, 101, BotTestKit.RED, Vector3(0.4, 0, 0))
	autofree(mate)
	_step(GOAL, false)
	assert_lt(_body.intent.move.x, 0.0, "the teammate is on the right, so ease left")
	mate.global_position = Vector3(5, 0, 0)
	for step: int in 10:
		_step(GOAL, false)
	assert_almost_eq(_body.intent.move.x, 0.0, 0.001, "nobody near, no nudge")


## Swaps the body's Navigator for one that says its path has ended wherever the body is.
func _use_fake_navigator() -> FakeNavigator:
	var fake := FakeNavigator.new()
	add_child_autofree(fake)
	_body.navigator = fake
	return fake


## A floor whose top is at the body's feet, centred under the origin.
func _add_floor(size: Vector3) -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	floor_body.add_child(shape)
	add_child_autofree(floor_body)
	floor_body.global_position = Vector3(0, -size.y * 0.5, 0)
	await wait_physics_frames(3)


func _step(goal: Vector3, sprint: bool) -> BotMotion.Result:
	_motion.begin_frame()
	_body.intent.move = Vector2.ZERO
	_body.intent.sprint = false
	return _motion.travel(goal, sprint, TICK)


## A Navigator whose path is always finished, for testing what BotMotion makes of that.
class FakeNavigator:
	extends Navigator

	var reachable: bool = true
	var left: float = 0.0
	var _going: bool = false

	func go_to(_position: Vector3) -> void:
		_going = true

	func stop() -> void:
		_going = false

	func is_active() -> bool:
		return _going

	func arrived() -> bool:
		return true

	func is_reachable() -> bool:
		return reachable

	func distance_left() -> float:
		return left
