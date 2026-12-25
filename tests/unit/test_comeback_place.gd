extends GutTest
## ReturnService, Combatant and PoofService when a tagged body comes back: it is gone at
## once in a puff of paint, waits the mode's own few seconds and poofs in again, somewhere
## new or at its own base as the match was set. In a mode with no way back it is gone
## until the round ends.

const FieldKit: GDScript = preload("res://tests/unit/field_kit.gd")
const ME := 1
const BOT := 2
const FOE := 51
const FRAME := 1.0 / 60.0
const RED := FieldKit.RED
const BLUE := FieldKit.BLUE

var _field: RefCounted
var _ctx: MatchContext
var _comebacks: ReturnService
var _poofs: PoofService
var _me: Combatant
var _bot: Combatant
var _foe: Combatant
var _back_in: Dictionary[int, Vector3] = {}
var _poofed: Array[int] = []
var _poof_colors: Array[Color] = []


func before_each() -> void:
	_field = FieldKit.new(self)
	_ctx = _field.ctx
	_field.add_floor()
	_field.world.add_child(BotTestKit.make_marked_map())
	_ctx.map = MapContract.from_map(_field.world, 2)
	_ctx.config.return_hold_seconds = 10.0
	_me = _field.add_body(ME, RED, Vector3(-5.0, 0.05, 0.0), false)
	_bot = _field.add_body(BOT, RED, Vector3(-8.0, 0.05, 4.0))
	_foe = _field.add_body(FOE, BLUE, Vector3(8.0, 0.05, 0.0))
	_ctx.local_id = ME
	_poofs = PoofService.new()
	_field.world.add_child(_poofs)
	_poofs.setup(_ctx)
	_comebacks = ReturnService.new()
	_field.world.add_child(_comebacks)
	_comebacks.set_physics_process(false)
	_comebacks.setup(_ctx)
	_back_in.clear()
	_poofed.clear()
	_poof_colors.clear()
	_ctx.events.combatant_back_in.connect(func(id: int, at: Vector3) -> void: _back_in[id] = at)
	_ctx.events.combatant_poofed.connect(_on_poofed)


func after_each() -> void:
	_field.close()


func test_there_are_two_ways_back_and_somewhere_new_is_the_usual_one() -> void:
	assert_eq(MatchOptions.WhenTagged.size(), 2, "somewhere new, or at your base: that's it")
	assert_eq(_ctx.rules.respawn_policy(), ModeConfig.RespawnPolicy.TIMED)
	assert_eq(_ctx.options.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW)
	assert_false(_ctx.comes_back_at_base(RED))
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	assert_true(_ctx.comes_back_at_base(RED))
	assert_true(_ctx.comes_back_at_base(BLUE))
	assert_false(_ctx.comes_back_at_base(7), "a team with no base has none to come back at")


func test_only_team_modes_that_bring_you_back_ask_where() -> void:
	var asking: Array[StringName] = []
	for config: ModeConfig in _ctx.catalog.modes:
		if config.asks_where_to_come_back():
			asking.append(config.key)
	assert_eq(asking, [&"tdm"] as Array[StringName])
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	_ctx.config = _ctx.catalog.mode(&"ffa").duplicate() as ModeConfig
	assert_false(_ctx.comes_back_at_base(RED), "free-for-all has no bases, whatever was picked")


func test_a_tagged_body_is_gone_at_once_in_a_puff_of_the_taggers_paint() -> void:
	var stood_at: Vector3 = _bot.global_position
	_tag(_bot)
	assert_eq(_bot.status, Combatant.Status.OUT)
	assert_false(_bot.is_visible_in_tree(), "nothing is left standing")
	assert_eq(_bot.collision_layer, PhysicsLayers.OUT, "paint and players pass through the spot")
	assert_almost_eq(_bot.global_position.distance_to(stood_at), 0.0, 0.01, "nothing moves it")
	assert_eq(_poofed, [BOT] as Array[int])
	assert_eq(_poof_colors[0], _ctx.roster.team_color(BLUE), "the tagger's colour")
	assert_eq(_poofs.count, 1)
	var burst: PoofBurst = _poofs.get_child(0) as PoofBurst
	assert_not_null(burst)
	assert_almost_eq(burst.global_position.distance_to(stood_at + Vector3.UP), 0.0, 0.1)


func test_it_poofs_out_the_same_way_in_a_match_set_to_your_base() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	_tag(_bot)
	assert_false(_bot.is_visible_in_tree(), "nobody is left standing in either kind of match")
	assert_eq(_poofs.count, 1)
	assert_eq(_poofed, [BOT] as Array[int])


func test_the_puff_is_short_and_cleans_up_after_itself() -> void:
	_tag(_bot)
	var burst: PoofBurst = _poofs.get_child(0) as PoofBurst
	burst._process(0.2)
	assert_almost_eq(burst.progress(), 0.2 / PoofBurst.SECONDS, 0.01)
	assert_false(burst.is_queued_for_deletion())
	burst._process(PoofBurst.SECONDS)
	assert_true(burst.is_queued_for_deletion(), "gone in under a second")


func test_it_leaves_paint_on_the_floor() -> void:
	await wait_physics_frames(2)
	var before: int = _ctx.paint.active_count()
	_tag(_bot)
	assert_gt(_ctx.paint.active_count(), before)


func test_a_bot_waits_the_modes_own_seconds_and_comes_back_somewhere_new() -> void:
	var stood_at: Vector3 = _bot.global_position
	_foe.global_position = Vector3(8.0, 0.05, 0.0)
	_tag(_bot)
	assert_almost_eq(_comebacks.seconds_left(BOT), _ctx.config.respawn_seconds, 0.001)
	_run(_ctx.config.respawn_seconds - 0.2)
	assert_eq(_bot.status, Combatant.Status.OUT)
	assert_false(_bot.is_visible_in_tree())
	assert_almost_eq(_bot.global_position.distance_to(stood_at), 0.0, 0.01, "it went nowhere")
	_run(0.3)
	assert_true(_bot.is_in_play(), "a bot goes straight in when the wait is over")
	assert_true(_bot.is_visible_in_tree(), "and can be seen again")
	assert_true(_bot.is_protected(), "with a moment of protection")
	var spot: Vector3 = _back_in[BOT]
	assert_almost_eq(_bot.global_position.distance_to(spot), 0.0, 0.01)
	assert_gt(spot.distance_to(stood_at), _ctx.return_rules().tag_spot_distance)
	assert_gte(spot.distance_to(_foe.global_position), _ctx.return_rules().enemy_distance)
	assert_false(_ctx.map.is_in_base(BLUE, spot))
	assert_eq(_ctx.returns.problem_with(_bot, spot), "", "a place every machine would allow")


func test_set_to_your_base_a_bot_comes_back_at_its_own_base() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	var before: int = _picks_made()
	_tag(_bot)
	assert_almost_eq(_comebacks.seconds_left(BOT), _ctx.config.respawn_seconds, 0.001)
	_run(_ctx.config.respawn_seconds - 0.2)
	assert_eq(_bot.status, Combatant.Status.OUT, "the same wait as coming back somewhere new")
	_run(0.3)
	assert_true(_bot.is_in_play())
	assert_true(_bot.is_visible_in_tree())
	assert_true(_bot.is_protected(), "with the same moment of protection")
	assert_true(_ctx.map.is_in_base(RED, _back_in[BOT]), "inside its own base")
	assert_almost_eq(_bot.global_position.distance_to(_back_in[BOT]), 0.0, 0.01)
	assert_eq(_picks_made(), before, "the somewhere-new chooser was not asked")


func test_set_to_your_base_the_person_at_this_machine_is_held_then_comes_back_there() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	_tag(_me)
	assert_false(_me.is_visible_in_tree())
	_run(_ctx.config.respawn_seconds + 0.1)
	assert_eq(_me.status, Combatant.Status.OUT)
	assert_almost_eq(_comebacks.hold_left(ME), 10.0, 0.2, "ready when you are")
	_ctx.events.return_requested.emit(ME)
	assert_true(_me.is_in_play(), "the jump button puts you in")
	assert_true(_ctx.map.is_in_base(RED, _me.global_position), "at your own base")


func test_a_body_poofs_in_where_it_comes_back_in_its_own_colour() -> void:
	for choice: int in MatchOptions.WhenTagged.size():
		_ctx.options.when_tagged = choice as MatchOptions.WhenTagged
		_bot.put_in_play(Vector3(-8.0, 0.05, 4.0), 0.0)
		_bot._protected_left = 0.0
		var before: int = _poofs.arrivals
		_tag(_bot)
		_run(_ctx.config.respawn_seconds + 0.1)
		assert_eq(_poofs.arrivals, before + 1, "one puff for one return")
		var burst: PoofBurst = _poofs.get_child(_poofs.get_child_count() - 1) as PoofBurst
		var middle: Vector3 = _back_in[BOT] + Vector3.UP * PoofService.CHEST_HEIGHT
		assert_almost_eq(burst.global_position.distance_to(middle), 0.0, 0.01, "at the new place")
	assert_eq(_poofed.size(), 2, "coming back is not being tagged: the tag sound hears nothing")


func test_coming_back_leaves_no_paint_on_the_floor() -> void:
	await wait_physics_frames(2)
	_tag(_bot)
	var after_tag: int = _ctx.paint.active_count()
	_run(_ctx.config.respawn_seconds + 0.1)
	assert_true(_bot.is_in_play())
	assert_eq(_ctx.paint.active_count(), after_tag, "a splat only marks where somebody was tagged")


func test_the_person_at_this_machine_is_held_ready_then_jumps_in_somewhere_new() -> void:
	var stood_at: Vector3 = _me.global_position
	_tag(_me)
	assert_false(_me.is_visible_in_tree())
	_ctx.events.return_requested.emit(ME)
	assert_eq(_me.status, Combatant.Status.OUT, "a press before the wait is over is no way in")
	_run(_ctx.config.respawn_seconds + 0.1)
	assert_eq(_me.status, Combatant.Status.OUT)
	assert_almost_eq(_comebacks.hold_left(ME), 10.0, 0.2, "ready when you are")
	_run(2.0)
	assert_eq(_me.status, Combatant.Status.OUT, "nothing puts you in while there is time")
	_ctx.events.return_requested.emit(ME)
	assert_true(_me.is_in_play(), "the jump button does")
	assert_true(_me.is_visible_in_tree())
	assert_gt(_me.global_position.distance_to(stood_at), _ctx.return_rules().tag_spot_distance)


func test_the_protection_after_coming_back_is_the_number_in_the_data() -> void:
	var seconds: float = _ctx.return_rules().protection_seconds
	assert_almost_eq(seconds, 2.0, 0.001, "data/returns.tres")
	_bot.put_in_play(_bot.global_position, 0.0)
	assert_true(_bot.is_protected())
	for frame: int in roundi(seconds * 60.0) - 6:
		_bot._physics_process(FRAME)
	assert_true(_bot.is_protected(), "still protected just before it ends")
	for frame: int in 12:
		_bot._physics_process(FRAME)
	assert_false(_bot.is_protected())


func test_in_last_team_standing_a_tagged_body_is_gone_until_the_round_ends() -> void:
	_ctx.config = _ctx.catalog.mode(&"elimination").duplicate() as ModeConfig
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_ctx.rules.on_round_started(_ctx.combatants.in_play_ids())
	# Whatever the match was set to: nobody comes back in this mode.
	for choice: int in MatchOptions.WhenTagged.size():
		_ctx.options.when_tagged = choice as MatchOptions.WhenTagged
		assert_false(_ctx.comes_back_at_base(RED))
	_tag(_bot)
	assert_false(_bot.is_visible_in_tree(), "gone at once")
	assert_eq(_poofs.count, 1)
	_run(30.0)
	assert_eq(_bot.status, Combatant.Status.OUT, "and out until the round ends")
	assert_eq(_comebacks.seconds_left(BOT), -1.0)
	assert_eq(_comebacks.hold_left(BOT), -1.0)
	assert_eq(_poofs.arrivals, 0)
	_bot.hold_at(Vector3(-20.0, 0.05, 0.0), 0.0)
	assert_true(_bot.is_visible_in_tree(), "the next round's countdown brings it back to be seen")


func test_in_free_for_all_you_come_back_somewhere_new_whatever_was_picked() -> void:
	_ctx.options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	_ctx.config = _ctx.catalog.mode(&"ffa").duplicate() as ModeConfig
	_ctx.rules = ModeFactory.create(_ctx.config)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	var before: int = _picks_made()
	_tag(_bot)
	assert_false(_bot.is_visible_in_tree())
	_run(_ctx.config.respawn_seconds + 0.1)
	assert_true(_bot.is_in_play())
	assert_eq(_picks_made(), before + 1, "the one chooser picked the place")
	assert_gte(
		_bot.global_position.distance_to(_foe.global_position), _ctx.return_rules().enemy_distance
	)


## How many places the somewhere-new chooser has handed out so far.
func _picks_made() -> int:
	var total: int = 0
	for level: int in _ctx.returns.relaxed_counts:
		total += _ctx.returns.relaxed_counts[level]
	return total


func _tag(victim: Combatant) -> void:
	_ctx.tags.apply_tag(victim.id, FOE, victim.chest_position())


func _on_poofed(id: int, _position: Vector3, color: Color) -> void:
	_poofed.append(id)
	_poof_colors.append(color)


## Runs the clock by hand, so a test is exact and takes no real time.
func _run(seconds: float) -> void:
	for frame: int in roundi(seconds / FRAME):
		_comebacks._physics_process(FRAME)
