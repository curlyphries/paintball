extends GutTest
## OutWatch: what the local player's camera looks at while they are out. Real bodies in a
## hand-built MatchContext, with no map.

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const RED := 0
const BLUE := 1
const ME := 1
const MATE_A := 2
const MATE_B := 3
const SHOOTER := 4

var _ctx: MatchContext
var _bodies: Dictionary[int, Combatant] = {}
var _watch: OutWatch


func before_each() -> void:
	_bodies.clear()
	_ctx = _build_context(ModeConfig.Kind.ELIMINATION)
	_spawn(ME, RED, Vector3.ZERO)
	_spawn(MATE_A, RED, Vector3(3.0, 0.0, 0.0))
	_spawn(MATE_B, RED, Vector3(6.0, 0.0, 0.0))
	_spawn(SHOOTER, BLUE, Vector3(0.0, 0.0, -20.0))
	for id: int in _bodies:
		_bodies[id].put_in_play(_bodies[id].global_position, 0.0)
	_watch = OutWatch.new()
	_watch.setup(_ctx, _bodies[ME])


func after_each() -> void:
	_ctx.combatants.clear()
	_ctx = null


func test_the_view_holds_on_the_shooter_first() -> void:
	_tag_me()
	assert_true(_watch.is_facing_shooter())
	# The shooter stands straight ahead (-Z), which is a yaw of zero.
	assert_almost_eq(_watch.shooter_yaw(), 0.0, 0.01)
	assert_eq(_watch.anchor(), _bodies[ME], "still on your own body while it holds")
	assert_eq(_ctx.spectating_id, -1)


func test_then_it_follows_a_teammate_when_nobody_comes_back() -> void:
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	assert_false(_watch.is_facing_shooter())
	assert_eq(_watch.anchor(), _bodies[MATE_A])
	assert_eq(_ctx.spectating_id, MATE_A)


func test_stepping_moves_through_teammates_and_wraps() -> void:
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	_watch.cycle(1)
	assert_eq(_ctx.spectating_id, MATE_B)
	_watch.cycle(1)
	assert_eq(_ctx.spectating_id, MATE_A, "wraps back to the first")
	_watch.cycle(-1)
	assert_eq(_ctx.spectating_id, MATE_B)


func test_it_moves_on_when_the_watched_teammate_is_tagged() -> void:
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	_bodies[MATE_A].tag_out(SHOOTER, Vector3.ZERO)
	_watch.advance(0.1)
	assert_eq(_ctx.spectating_id, MATE_B)


func test_with_no_teammates_left_it_stays_on_you() -> void:
	_bodies[MATE_A].tag_out(SHOOTER, Vector3.ZERO)
	_bodies[MATE_B].tag_out(SHOOTER, Vector3.ZERO)
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	assert_eq(_watch.anchor(), _bodies[ME])
	assert_eq(_ctx.spectating_id, -1)


func test_in_a_mode_that_brings_you_back_it_never_leaves_your_own_spot() -> void:
	_ctx.rules = TdmRules.new()
	_ctx.config.kind = ModeConfig.Kind.TEAM_DEATHMATCH
	_ctx.config.respawn_policy = ModeConfig.RespawnPolicy.TIMED
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	assert_eq(_watch.anchor(), _bodies[ME])
	assert_eq(_ctx.spectating_id, -1)


func test_stop_lets_go_of_the_teammate() -> void:
	_tag_me()
	_watch.advance(OutWatch.FACE_SHOOTER_SECONDS + 0.1)
	_watch.advance(0.1)
	_watch.stop()
	assert_eq(_ctx.spectating_id, -1)
	assert_eq(_watch.anchor(), _bodies[ME])


func _tag_me() -> void:
	_bodies[ME].tag_out(SHOOTER, Vector3.ZERO)
	_watch.on_tagged(SHOOTER)


func _build_context(kind: ModeConfig.Kind) -> MatchContext:
	var ctx := MatchContext.new()
	ctx.options = MatchOptions.new()
	ctx.config = ModeConfig.new()
	ctx.config.kind = kind
	ctx.events = MatchEvents.new()
	add_child_autofree(ctx.events)
	ctx.roster = TeamRoster.new()
	ctx.roster.add_team(RED, "Red", Color.RED)
	ctx.roster.add_team(BLUE, "Blue", Color.BLUE)
	ctx.scores = ScoreKeeper.new()
	ctx.stats = MatchStats.new()
	ctx.clock = MatchClock.new()
	ctx.rules = EliminationRules.new()
	ctx.tags = TagAuthority.new(ctx)
	ctx.phase = MatchStage.Phase.PLAYING
	return ctx


func _spawn(id: int, team_id: int, at: Vector3) -> void:
	_ctx.roster.add_member(id, team_id, false, "Body %d" % id)
	_ctx.stats.register(id, "Body %d" % id, team_id)
	_ctx.rules.setup(_ctx.config, _ctx.roster, _ctx.scores)
	var body: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	body.setup(_ctx, id, "Body %d" % id, team_id, true)
	add_child_autofree(body)
	body.global_position = at
	_ctx.combatants.add(body)
	_bodies[id] = body
