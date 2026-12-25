extends GutTest
## ReturnService: this machine's player is held ready before going back in, and nobody
## else is.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const BOT := 2
const FOE := 11
const FRAME := 1.0 / 60.0
const HOLD := 10.0

var _field: RefCounted
var _ctx: MatchContext
var _comebacks: ReturnService
var _me: Combatant
var _bot: Combatant
var _back_in: Array[int] = []


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_ctx.config.respawn_seconds = 3.0
	_ctx.config.return_hold_seconds = HOLD
	_ctx.map = MapContract.new()
	_me = _field.add_body(ME, FieldKit.RED, Vector3(0.0, 0.05, 0.0), false)
	_bot = _field.add_body(BOT, FieldKit.RED, Vector3(4.0, 0.05, 0.0))
	_field.add_body(FOE, FieldKit.BLUE, Vector3(0.0, 0.05, -20.0))
	_ctx.local_id = ME
	_comebacks = ReturnService.new()
	_field.world.add_child(_comebacks)
	_comebacks.set_physics_process(false)
	_comebacks.setup(_ctx)
	_back_in.clear()
	_ctx.events.combatant_back_in.connect(func(id: int, _at: Vector3) -> void: _back_in.append(id))


func after_each() -> void:
	_field.close()


func test_the_local_player_is_held_ready_when_the_timer_ends() -> void:
	_tag(_me)
	_run(2.9)
	assert_eq(_comebacks.hold_left(ME), -1.0, "not ready before the timer ends")
	assert_gt(_comebacks.seconds_left(ME), 0.0)
	_run(0.2)
	assert_eq(_me.status, Combatant.Status.OUT, "the timer ending does not put you in")
	assert_almost_eq(_comebacks.hold_left(ME), HOLD, 0.2)
	assert_eq(_comebacks.seconds_left(ME), -1.0)
	assert_eq(_back_in, [] as Array[int])


func test_asking_while_held_puts_you_in_at_once() -> void:
	_tag(_me)
	_run(3.5)
	_ctx.events.return_requested.emit(ME)
	assert_true(_me.is_in_play(), "the button put you in")
	assert_eq(_back_in, [ME] as Array[int])
	assert_eq(_comebacks.hold_left(ME), -1.0)
	_run(HOLD + 1.0)
	assert_eq(_back_in, [ME] as Array[int], "and you are only put in once")


func test_asking_before_you_are_ready_does_nothing() -> void:
	_tag(_me)
	_ctx.events.return_requested.emit(ME)
	_run(1.5)
	_ctx.events.return_requested.emit(ME)
	assert_eq(_me.status, Combatant.Status.OUT, "a press during the wait is not a way in")
	assert_almost_eq(_comebacks.seconds_left(ME), 1.5, 0.1, "and the wait is no shorter for it")
	_run(2.0)
	assert_eq(_me.status, Combatant.Status.OUT, "nor is it remembered once you are ready")
	assert_gt(_comebacks.hold_left(ME), 0.0)


func test_a_mode_with_no_wait_still_locks_the_button_for_a_moment() -> void:
	_ctx.config.respawn_seconds = 0.0
	_tag(_me)
	assert_almost_eq(_comebacks.seconds_left(ME), ReturnService.LOCK_SECONDS, 0.001)
	_ctx.events.return_requested.emit(ME)
	_run(ReturnService.LOCK_SECONDS - 0.1)
	_ctx.events.return_requested.emit(ME)
	assert_eq(_me.status, Combatant.Status.OUT, "a press as the tag landed skips nothing")
	_run(0.2)
	_ctx.events.return_requested.emit(ME)
	assert_true(_me.is_in_play(), "after the lock the button works")


func test_when_the_hold_runs_out_you_go_in_by_yourself() -> void:
	_tag(_me)
	_run(3.0 + HOLD - 0.3)
	assert_eq(_me.status, Combatant.Status.OUT)
	assert_between(_comebacks.hold_left(ME), 0.0, 0.5)
	_run(0.6)
	assert_true(_me.is_in_play(), "ten seconds is the longest anybody waits")
	assert_eq(_back_in, [ME] as Array[int])


func test_bots_are_never_held() -> void:
	_tag(_bot)
	assert_eq(_comebacks.hold_seconds(BOT), 0.0)
	_run(2.9)
	assert_eq(_bot.status, Combatant.Status.OUT)
	_run(0.2)
	assert_true(_bot.is_in_play(), "a bot comes back the moment its timer ends")
	assert_eq(_comebacks.hold_left(BOT), -1.0)


func test_a_bot_covering_for_the_local_player_is_not_held_either() -> void:
	_ctx.local_id = BOT
	_tag(_bot)
	_run(3.1)
	assert_true(_bot.is_in_play())


func test_a_mode_with_no_hold_puts_the_player_straight_back() -> void:
	_ctx.config.return_hold_seconds = 0.0
	_ctx.config.respawn_seconds = 1.5
	_tag(_me)
	assert_almost_eq(_comebacks.seconds_left(ME), 1.5, 0.001, "and no lock is added")
	_run(1.6)
	assert_true(_me.is_in_play())


func test_every_mode_that_brings_you_back_holds_you_for_ten_seconds() -> void:
	for config: ModeConfig in _ctx.catalog.modes:
		if config.respawn_policy == ModeConfig.RespawnPolicy.TIMED:
			assert_eq(config.return_hold_seconds, 10.0, String(config.key))


func test_a_round_ending_while_you_are_held_lets_go_of_you() -> void:
	_tag(_me)
	_run(4.0)
	assert_gt(_comebacks.hold_left(ME), 0.0)
	# What MatchFlow does between rounds: forget every return, then place everybody.
	_comebacks.reset()
	_me.put_in_play(Vector3(2.0, 0.05, 2.0), 0.0)
	assert_eq(_comebacks.hold_left(ME), -1.0)
	_ctx.events.return_requested.emit(ME)
	_run(HOLD + 1.0)
	assert_eq(_back_in, [] as Array[int], "the old hold never places you a second time")
	assert_almost_eq(_me.global_position.x, 2.0, 0.01, "you stay where the new round put you")


func test_a_hold_left_over_from_before_never_cuts_the_next_wait_short() -> void:
	_tag(_me)
	_run(4.0)
	# Something else put the player back in: online, the host does that for a body it covers.
	_me.put_in_play(Vector3(2.0, 0.05, 2.0), 0.0)
	_me._protected_left = 0.0
	_run(0.5)
	assert_eq(_comebacks.hold_left(ME), -1.0, "the hold went with the body")
	_tag(_me)
	_run(2.5)
	assert_eq(_me.status, Combatant.Status.OUT, "tagged again, the whole wait is served again")
	assert_almost_eq(_comebacks.seconds_left(ME), 0.5, 0.1)


func test_the_hold_stands_still_and_ignores_the_button_once_play_stops() -> void:
	_tag(_me)
	_run(4.0)
	var left: float = _comebacks.hold_left(ME)
	_ctx.phase = MatchStage.Phase.MATCH_OVER
	_run(HOLD + 1.0)
	_ctx.events.return_requested.emit(ME)
	assert_eq(_me.status, Combatant.Status.OUT, "nobody comes back in after the whistle")
	assert_eq(_comebacks.hold_left(ME), left)


func test_handing_the_bots_to_another_host_keeps_your_own_hold() -> void:
	_tag(_me)
	_tag(_bot)
	_run(3.5)
	_comebacks.keep_only(ME)
	assert_gt(_comebacks.hold_left(ME), 0.0)
	_comebacks.release(ME)
	assert_eq(_comebacks.hold_left(ME), -1.0)


func _tag(victim: Combatant) -> void:
	_ctx.tags.apply_tag(victim.id, FOE, victim.chest_position())


## Runs the clock by hand, so a test is exact and takes no real time.
func _run(seconds: float) -> void:
	for frame: int in roundi(seconds / FRAME):
		_comebacks._physics_process(FRAME)
