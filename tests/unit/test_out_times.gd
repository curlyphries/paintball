extends GutTest
## OutTimes: the count the soak and the pacing run use for tagged bodies that were not
## brought back in. A body out for the mode's wait is fine. One out for longer was left
## stuck out, unless the mode keeps tagged bodies out until the next round.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const BOT := 2
const FOE := 11
const FRAME := 1.0 / 60.0

var _field: RefCounted
var _ctx: MatchContext
var _bot: Combatant
var _times: OutTimes


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_ctx.map = MapContract.new()
	_ctx.config.respawn_seconds = 3.0
	_bot = _field.add_body(BOT, FieldKit.RED, Vector3(4.0, 0.05, 0.0))
	_field.add_body(FOE, FieldKit.BLUE, Vector3(0.0, 0.05, -20.0))
	_times = OutTimes.new()
	_times.setup(_ctx)


func after_each() -> void:
	_field.close()


func test_a_body_brought_back_after_the_modes_wait_was_not_left_out() -> void:
	var comebacks := ReturnService.new()
	_field.world.add_child(comebacks)
	comebacks.set_physics_process(false)
	comebacks.setup(_ctx)
	_tag()
	for frame: int in roundi(6.0 / FRAME):
		comebacks._physics_process(FRAME)
		_times.advance(FRAME, frame * FRAME)
	assert_true(_bot.is_in_play())
	assert_eq(_times.tagged, 1)
	assert_eq(_times.came_back, 1)
	assert_eq(_times.out_now(), 0)
	assert_almost_eq(_times.longest, 3.0, 0.1, "out for the mode's wait and no longer")
	assert_eq(_times.left_out, 0)
	assert_string_contains(_times.line(), "tagged=1 came_back=1 out_now=0")
	assert_string_contains(_times.line(), "left_out=0")


func test_a_body_nobody_brings_back_is_counted_once_and_named() -> void:
	_tag()
	_run(3.5)
	assert_eq(_times.left_out, 0, "a little over the wait is not left out")
	_run(20.0)
	assert_eq(_bot.status, Combatant.Status.OUT, "test setup: nothing here brings it back")
	assert_eq(_times.left_out, 1, "counted once, however long it goes on")
	assert_eq(_times.lines.size(), 1)
	assert_string_contains(_times.lines[0], "Body 2 (id 2) left out for more than 4.0 s")
	assert_eq(_times.out_now(), 1)
	assert_gt(_times.longest, 20.0)


func test_being_left_out_a_second_time_is_counted_again() -> void:
	_tag()
	_run(10.0)
	_bot.put_in_play(Vector3(4.0, 0.05, 0.0), 0.0)
	_bot._protected_left = 0.0
	_ctx.events.combatant_back_in.emit(BOT, _bot.global_position)
	_tag()
	_run(10.0)
	assert_eq(_times.left_out, 2)


func test_in_last_team_standing_out_until_the_next_round_is_the_rule() -> void:
	_ctx.config = _ctx.catalog.mode(&"elimination").duplicate() as ModeConfig
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_ctx.rules.on_round_started(_ctx.combatants.in_play_ids())
	_tag()
	_run(60.0)
	assert_eq(_times.left_out, 0, "nobody comes back in this mode, so nobody was left out")
	# The next round stands everybody up again without a word about it.
	_bot.hold_at(Vector3(4.0, 0.05, 0.0), 0.0)
	_run(1.0)
	assert_eq(_times.out_now(), 0)


func _tag() -> void:
	_ctx.tags.apply_tag(BOT, FOE, _bot.chest_position())


func _run(seconds: float) -> void:
	for frame: int in roundi(seconds / FRAME):
		_times.advance(FRAME, frame * FRAME)
