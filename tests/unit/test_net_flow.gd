extends GutTest
## ClientFlow and HostFlow: the host's flow messages and score snapshots, repeated, late,
## out of order or crossing a tag this machine has already applied.

const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100
const RED := 0
const BLUE := 1
const PLAYING := MatchStage.Phase.PLAYING

var _fixture: RefCounted
var _ctx: MatchContext
var _counters: FlowCounters
var _client: ClientFlow
var _host: HostFlow
var _outbox: Outbox


func after_each() -> void:
	_fixture.close()


func test_a_snapshot_sent_before_this_machines_own_tag_does_not_roll_the_score_back() -> void:
	_follow()
	assert_true(_client.on_score(_snapshot(1, 4, {RED: 4}, PLAYING)))
	assert_eq(_ctx.scores.team_points(RED), 4)
	# This machine's own player is tagged: it decides that itself and scores it at once.
	_ctx.tags.apply_tag(GUEST, HOST, Vector3.ZERO)
	assert_eq(_ctx.scores.team_points(RED), 5)
	# The host's next snapshot left before the host heard. It still says four.
	_client.on_score(_snapshot(2, 4, {RED: 4}, PLAYING))
	assert_eq(_ctx.scores.team_points(RED), 5, "the HUD does not go 5, 4, 5")
	_client.on_score(_snapshot(3, 5, {RED: 5}, PLAYING))
	assert_eq(_ctx.scores.team_points(RED), 5)


func test_a_machine_that_really_drifted_is_still_put_right() -> void:
	_follow()
	_client.on_score(_snapshot(1, 4, {RED: 4}, PLAYING))
	# A tag only this machine believes in. The host will never count it.
	_ctx.tags.apply_tag(GUEST, HOST, Vector3.ZERO)
	_client.on_score(_snapshot(2, 4, {RED: 4}, PLAYING))
	assert_eq(_ctx.scores.team_points(RED), 5, "held back once")
	_client.on_score(_snapshot(3, 4, {RED: 4}, PLAYING))
	assert_eq(_ctx.scores.team_points(RED), 4, "the second time the host's word is taken")
	assert_eq(_counters.tag_count, 4, "and the count starts level again")


func test_the_score_of_a_finished_match_is_never_held_back() -> void:
	_follow()
	_client.on_score(_snapshot(1, 4, {RED: 4}, PLAYING))
	_ctx.tags.apply_tag(GUEST, HOST, Vector3.ZERO)
	assert_eq(_ctx.scores.team_points(RED), 5)
	_client.on_score(_snapshot(2, 4, {RED: 4, BLUE: 7}, MatchStage.Phase.MATCH_OVER))
	assert_eq(_ctx.scores.team_points(RED), 4, "the host's final score is the score")
	assert_eq(_ctx.scores.team_points(BLUE), 7)


func test_an_older_or_repeated_snapshot_changes_nothing() -> void:
	_follow()
	assert_true(_client.on_score(_snapshot(5, 2, {RED: 2}, PLAYING)))
	assert_false(_client.on_score(_snapshot(4, 1, {RED: 1}, MatchStage.Phase.MATCH_OVER)))
	assert_eq(_ctx.scores.team_points(RED), 2)
	assert_eq(_ctx.phase, PLAYING, "an old snapshot does not end the match either")
	assert_false(_client.on_score(_snapshot(5, 2, {RED: 9}, PLAYING)), "the same one twice")
	assert_eq(_ctx.scores.team_points(RED), 2)


func test_a_snapshot_carries_a_machine_that_missed_the_start_into_the_round() -> void:
	_fixture = Fixture.new(self, GUEST)
	_wire()
	assert_eq(_ctx.phase, MatchStage.Phase.WAITING)
	_client.on_score(_snapshot(1, 0, {}, PLAYING, 2))
	assert_eq(_ctx.phase, PLAYING)
	assert_eq(_fixture.match_node.flow.round_number, 2)
	assert_true(_fixture.body(GUEST).is_in_play())


func test_a_repeated_round_start_does_not_put_everyone_back() -> void:
	_fixture = Fixture.new(self, GUEST)
	_wire()
	var spots: Dictionary[int, Transform3D] = {OTHER: Transform3D(Basis(), Vector3(9, 0, 9))}
	var start: Dictionary = {"number": 1, "spots": spots, "countdown": 3.0}
	_client.on_round_start(start)
	assert_eq(_ctx.phase, MatchStage.Phase.COUNTDOWN)
	assert_eq(_fixture.body(OTHER).global_position, Vector3(9, 0, 9))
	_fixture.body(OTHER).global_position = Vector3(1, 0, 1)
	_client.on_round_start(start)
	assert_eq(_fixture.body(OTHER).global_position, Vector3(1, 0, 1), "the repeat is ignored")
	_client.on_go_live({"number": 2})
	assert_eq(_ctx.phase, MatchStage.Phase.COUNTDOWN, "go-live for another round is ignored")
	_client.on_go_live({"number": 1})
	assert_eq(_ctx.phase, PLAYING)
	_client.on_go_live({"number": 1})
	_client.on_round_start(start)
	assert_eq(_ctx.phase, PLAYING, "nor does a late repeat restart a live round")
	_client.on_round_start({"number": 0, "spots": spots, "countdown": 3.0})
	assert_eq(_fixture.match_node.flow.round_number, 1, "an older round is ignored")


func test_a_result_that_arrives_before_go_live_still_ends_the_round() -> void:
	_fixture = Fixture.new(self, GUEST)
	_wire()
	var spots: Dictionary[int, Transform3D] = {}
	_client.on_round_start({"number": 1, "spots": spots, "countdown": 3.0})
	_client.on_result({"round_result": ModeRules.UNDECIDED, "match_result": RED})
	assert_eq(_ctx.phase, MatchStage.Phase.MATCH_OVER)
	assert_eq(_fixture.match_node.flow.result, RED)
	_client.on_result({"round_result": ModeRules.UNDECIDED, "match_result": BLUE})
	assert_eq(_fixture.match_node.flow.result, RED, "a second result changes nothing")


func test_a_machine_on_the_result_screen_notices_the_match_went_on_without_it() -> void:
	_follow()
	_fixture.match_node.flow.apply_result(ModeRules.UNDECIDED, RED)
	assert_eq(_ctx.phase, MatchStage.Phase.MATCH_OVER)
	_client.on_score(_snapshot(1, 0, {}, MatchStage.Phase.MATCH_OVER))
	assert_false(_client.left_behind, "the host agrees the match is over")
	_client.on_score(_snapshot(2, 0, {}, PLAYING))
	assert_false(_client.left_behind, "one stray snapshot is not enough")
	_client.on_score(_snapshot(3, 0, {}, MatchStage.Phase.MATCH_OVER))
	_client.on_score(_snapshot(4, 0, {}, PLAYING))
	assert_false(_client.left_behind, "it has to be twice running")
	_client.on_score(_snapshot(5, 0, {}, MatchStage.Phase.ROUND_OVER))
	assert_true(_client.left_behind)
	assert_eq(_ctx.phase, MatchStage.Phase.MATCH_OVER, "the finished match is not restarted here")


func test_the_host_sends_round_start_go_live_and_then_the_result_after_the_last_tag() -> void:
	_lead()
	_fixture.match_node.flow.start()
	assert_eq(_kinds(), [NetProtocol.ROUND_START], "the countdown")
	var start: Dictionary = _fixture.read(_outbox.log[0], HOST, HOST)
	assert_eq(start["spots"].size(), 4, "where every body stands")
	_fixture.match_node.flow.apply_go_live()
	assert_eq(_kinds(), [NetProtocol.ROUND_START, NetProtocol.GO_LIVE])
	_outbox.log.clear()
	_ctx.config.score_to_win = 1
	_ctx.tags.apply_tag(GUEST, HOST, Vector3.ZERO)
	assert_eq(_ctx.phase, MatchStage.Phase.MATCH_OVER)
	assert_eq(_kinds(), [], "nothing from inside the tag that decided it")
	_host.tick(0.016)
	assert_eq(_kinds(), [&"flush", NetProtocol.SCORE, NetProtocol.RESULT], "bots, score, result")
	var final: Dictionary = _fixture.read(_outbox.log[1], HOST, HOST)
	assert_eq(final["phase"], MatchStage.Phase.MATCH_OVER)
	assert_eq(final["match_result"], RED)
	assert_eq(final["tag_count"], 1, "the snapshot says how many tags it has counted")


func test_every_snapshot_is_numbered_and_names_the_players_bots_cover_for() -> void:
	_lead()
	_fixture.go_live()
	_outbox.log.clear()
	_host.send_snapshot()
	_ctx.roster.set_bot(OTHER, true)
	_host.send_snapshot()
	var first: Dictionary = _fixture.read(_outbox.log[1], HOST, HOST)
	var second: Dictionary = _fixture.read(_outbox.log[3], HOST, HOST)
	assert_eq(second["sequence"], int(first["sequence"]) + 1)
	assert_eq(first["bot_run"], [])
	assert_eq(second["bot_run"], [OTHER], "the real bot (id 100) is not listed, the player is")
	_counters.take_over()
	assert_gt(_counters.next_sequence(), int(second["sequence"]) + 500, "a new host jumps ahead")


func test_the_score_goes_out_every_two_seconds() -> void:
	_lead()
	_fixture.go_live()
	_outbox.log.clear()
	for frame: int in 300:
		_host.tick(1.0 / 60.0)
	assert_eq(_kinds().count(NetProtocol.SCORE), 2, "five seconds, two snapshots")


func test_a_follower_does_not_award_the_round_when_its_own_clock_runs_out() -> void:
	# Its clock can be up to a second ahead of the host's. The round is the host's to call.
	_fixture = Fixture.new(self, GUEST, &"elimination")
	_wire()
	_ctx.config.round_seconds = 60
	_ctx.tags.apply_tag(OTHER, HOST, Vector3.ZERO)
	_fixture.go_live()
	_ctx.tags.apply_tag(OTHER, HOST, Vector3.ZERO)
	_run_the_clock_out()
	assert_eq(_ctx.rules.round_result(), ModeRules.UNDECIDED)
	assert_eq(_ctx.scores.team_points(RED), 0, "no point is awarded here")
	assert_eq(_ctx.phase, PLAYING)


func test_the_host_does_award_the_round_when_the_clock_runs_out() -> void:
	_fixture = Fixture.new(self, HOST, &"elimination")
	_wire()
	_ctx.config.round_seconds = 60
	_fixture.go_live()
	_ctx.tags.apply_tag(OTHER, HOST, Vector3.ZERO)
	_run_the_clock_out()
	assert_eq(_ctx.rules.round_result(), RED, "two against one when the clock ran out")
	assert_eq(_ctx.scores.team_points(RED), 1)


func test_a_follower_made_host_after_its_clock_ran_out_calls_the_round_then() -> void:
	_fixture = Fixture.new(self, GUEST, &"elimination")
	_wire()
	_ctx.config.round_seconds = 60
	_fixture.go_live()
	_ctx.tags.apply_tag(OTHER, HOST, Vector3.ZERO)
	_run_the_clock_out()
	var roles := HostRoles.new(_ctx, _fixture.match_node, HostBots.new())
	roles.promote(true)
	assert_true(_ctx.is_host)
	assert_eq(_ctx.scores.team_points(RED), 1, "the round it inherited is decided at once")


func _follow() -> void:
	_fixture = Fixture.new(self, GUEST)
	_wire()
	_fixture.go_live()


func _lead() -> void:
	_fixture = Fixture.new(self, HOST)
	_wire()


func _wire() -> void:
	_ctx = _fixture.ctx
	_counters = FlowCounters.new()
	_outbox = Outbox.new(NetStats.new())
	_client = ClientFlow.new()
	_client.setup(_ctx, _fixture.match_node, _counters)
	_host = HostFlow.new()
	_host.setup(_ctx, _fixture.match_node, _outbox, _counters, _outbox.note_flush)


func _run_the_clock_out() -> void:
	_ctx.clock.seconds_left = 0.05
	_ctx.clock.advance(0.1)
	assert_true(_ctx.clock.has_expired())


## A snapshot as ClientFlow gets it from NetProtocol.unpack.
func _snapshot(
	sequence: int, tag_count: int, teams: Dictionary, phase: int, number: int = 1
) -> Dictionary:
	var points: Dictionary[int, int] = {}
	points.assign(teams)
	var nobody: Dictionary[int, int] = {}
	var covered: Array[int] = []
	return {
		"scores": {"teams": points, "personal": nobody},
		"clock": 100.0,
		"phase": phase,
		"number": number,
		"round_result": ModeRules.UNDECIDED,
		"match_result": RED if phase == MatchStage.Phase.MATCH_OVER else ModeRules.UNDECIDED,
		"sequence": sequence,
		"tag_count": tag_count,
		"bot_run": covered,
	}


## What the host sent, by message name, in order. &"flush" marks the bots being flushed.
func _kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for message: Dictionary in _outbox.log:
		kinds.append(StringName(str(message.get(NetKeys.KIND, "flush"))))
	return kinds


## Stands in for the door to the relay and remembers what went through it.
class Outbox:
	extends NetOutbox
	var log: Array[Dictionary] = []

	func send(message: Dictionary, _vital: bool = true) -> bool:
		log.append(message)
		return true

	func note_flush() -> void:
		log.append({})
