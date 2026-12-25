extends GutTest
## TagAuthority: decides whether a paintball hit takes someone out. Uses real
## Combatant bodies in a hand-built MatchContext, with no map and no brains.

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const RED := 0
const BLUE := 1
const RED_SHOOTER := 1
const RED_MATE := 2
const BLUE_VICTIM := 3
const HIT_AT := Vector3(4.0, 1.2, 0.0)
## Physics frames that outlast the protection of a body that has just come in (the
## protection_seconds in data/returns.tres) at 60 a second.
const PROTECTION_FRAMES := 2 * 60 + 6

var _ctx: MatchContext
var _bodies: Dictionary[int, Combatant] = {}


func before_each() -> void:
	_bodies.clear()
	_ctx = _build_context()
	_spawn(RED_SHOOTER, RED, Vector3(0.0, 0.0, 0.0), true)
	_spawn(RED_MATE, RED, Vector3(2.0, 0.0, 0.0), true)
	_spawn(BLUE_VICTIM, BLUE, Vector3(4.0, 0.0, 0.0), true)
	watch_signals(_ctx.events)


func after_each() -> void:
	_ctx.combatants.clear()
	_ctx = null


func test_a_hit_on_an_enemy_in_play_takes_them_out() -> void:
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.OUT)
	assert_eq(_bodies[BLUE_VICTIM].last_shooter_id, RED_SHOOTER)
	assert_signal_emit_count(_ctx.events, "combatant_tagged", 1)
	assert_signal_emitted_with_parameters(
		_ctx.events, "combatant_tagged", [BLUE_VICTIM, RED_SHOOTER, HIT_AT]
	)


func test_a_tag_reaches_the_score_and_the_stats() -> void:
	await _put_everyone_in_play()
	_ctx.stats.record_shot_fired(RED_SHOOTER)
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_ctx.scores.team_points(RED), 1)
	assert_eq(_ctx.scores.personal(RED_SHOOTER), 1)
	assert_eq(_ctx.stats.accuracy_percent(RED_SHOOTER), 100.0)
	assert_eq(_ctx.stats.tag_out_ratio(RED_SHOOTER), 1.0)


func test_the_tag_is_as_long_as_the_paintballs_flight() -> void:
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT, &"rifle", 33.0)
	assert_almost_eq(_ctx.tags.tag_metres, 33.0, 0.001)
	assert_almost_eq(float(_ctx.stats.top_player()["longest_tag"]), 33.0, 0.001)


func test_a_tag_told_without_its_flight_is_measured_from_the_shooter() -> void:
	await _put_everyone_in_play()
	_ctx.tags.apply_tag(BLUE_VICTIM, RED_SHOOTER, HIT_AT)
	var metres: float = _bodies[RED_SHOOTER].global_position.distance_to(HIT_AT)
	assert_almost_eq(_ctx.tags.tag_metres, metres, 0.001)


func test_a_protected_combatant_cannot_be_tagged() -> void:
	_bodies[BLUE_VICTIM].put_in_play(Vector3(4.0, 0.0, 0.0), 0.0)
	assert_true(_bodies[BLUE_VICTIM].is_protected(), "fresh back in play means protected")
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.IN_PLAY)
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")
	assert_eq(_ctx.scores.team_points(RED), 0)


func test_protection_wears_off() -> void:
	_bodies[BLUE_VICTIM].put_in_play(Vector3(4.0, 0.0, 0.0), 0.0)
	await wait_physics_frames(PROTECTION_FRAMES)
	assert_false(_bodies[BLUE_VICTIM].is_protected())


func test_a_held_combatant_cannot_be_tagged() -> void:
	await _put_everyone_in_play()
	_bodies[BLUE_VICTIM].hold_at(Vector3(4.0, 0.0, 0.0), 0.0)
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.HOLD)
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")


func test_an_out_combatant_cannot_be_tagged_again() -> void:
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	_ctx.tags.apply_tag(BLUE_VICTIM, RED_SHOOTER, HIT_AT)
	assert_signal_emit_count(_ctx.events, "combatant_tagged", 1)
	assert_eq(_ctx.scores.team_points(RED), 1, "no second point for someone already out")
	assert_eq(_ctx.stats.tag_out_ratio(RED_SHOOTER), 1.0)


func test_a_teammate_hit_does_not_count() -> void:
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[RED_MATE], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[RED_MATE].status, Combatant.Status.IN_PLAY)
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")
	assert_eq(_ctx.stats.accuracy_percent(RED_SHOOTER), 0.0)


func test_a_teammate_hit_counts_with_friendly_fire_but_scores_nothing() -> void:
	_ctx.config.friendly_fire = true
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[RED_MATE], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[RED_MATE].status, Combatant.Status.OUT)
	assert_eq(_ctx.scores.team_points(RED), 0)
	assert_eq(_ctx.scores.team_points(BLUE), 0)


func test_you_cannot_tag_yourself() -> void:
	await _put_everyone_in_play()
	_ctx.tags.report_hit(_bodies[RED_SHOOTER], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[RED_SHOOTER].status, Combatant.Status.IN_PLAY)


func test_hits_outside_the_playing_phase_do_not_count() -> void:
	await _put_everyone_in_play()
	_ctx.phase = MatchStage.Phase.ROUND_OVER
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.IN_PLAY)
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")


func test_a_body_this_machine_does_not_own_is_not_tagged_locally() -> void:
	await _put_everyone_in_play()
	_bodies[BLUE_VICTIM].is_locally_owned = false
	_ctx.stats.record_shot_fired(RED_SHOOTER)
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.IN_PLAY, "its owner decides")
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")
	assert_eq(_ctx.scores.team_points(RED), 0)
	assert_eq(_ctx.stats.accuracy_percent(RED_SHOOTER), 100.0, "the hit still counts as a hit")


func test_the_owner_saying_so_tags_a_body_we_do_not_own() -> void:
	await _put_everyone_in_play()
	_bodies[BLUE_VICTIM].is_locally_owned = false
	_ctx.tags.apply_tag(BLUE_VICTIM, RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].status, Combatant.Status.OUT)
	assert_signal_emit_count(_ctx.events, "combatant_tagged", 1)
	assert_eq(_ctx.scores.team_points(RED), 1)


func test_apply_tag_for_someone_who_is_not_here_does_nothing() -> void:
	await _put_everyone_in_play()
	_ctx.tags.apply_tag(999, RED_SHOOTER, HIT_AT)
	assert_signal_not_emitted(_ctx.events, "combatant_tagged")
	assert_eq(_ctx.scores.team_points(RED), 0)


func test_being_tagged_moves_the_body_to_the_out_layer() -> void:
	await _put_everyone_in_play()
	assert_eq(_bodies[BLUE_VICTIM].collision_layer, PhysicsLayers.COMBATANT)
	_ctx.tags.report_hit(_bodies[BLUE_VICTIM], RED_SHOOTER, HIT_AT)
	assert_eq(_bodies[BLUE_VICTIM].collision_layer, PhysicsLayers.OUT)


## Puts all three bodies in play and waits out their spawn protection.
func _put_everyone_in_play() -> void:
	for id: int in _bodies:
		_bodies[id].put_in_play(_bodies[id].global_position, 0.0)
	await wait_physics_frames(PROTECTION_FRAMES)


func _build_context() -> MatchContext:
	var ctx := MatchContext.new()
	ctx.options = MatchOptions.new()
	ctx.config = ModeConfig.new()
	ctx.config.kind = ModeConfig.Kind.TEAM_DEATHMATCH
	ctx.config.friendly_fire = false
	ctx.events = MatchEvents.new()
	add_child_autofree(ctx.events)
	ctx.roster = TeamRoster.new()
	ctx.roster.add_team(RED, "Red", Color.RED)
	ctx.roster.add_team(BLUE, "Blue", Color.BLUE)
	ctx.scores = ScoreKeeper.new()
	ctx.stats = MatchStats.new()
	ctx.clock = MatchClock.new()
	ctx.rules = TdmRules.new()
	ctx.tags = TagAuthority.new(ctx)
	ctx.phase = MatchStage.Phase.PLAYING
	return ctx


func _spawn(id: int, team_id: int, at: Vector3, owned: bool) -> void:
	_ctx.roster.add_member(id, team_id, false, "Body %d" % id)
	_ctx.stats.register(id, "Body %d" % id, team_id)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	var body: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	body.setup(_ctx, id, "Body %d" % id, team_id, owned)
	add_child_autofree(body)
	body.global_position = at
	_ctx.combatants.add(body)
	_bodies[id] = body
