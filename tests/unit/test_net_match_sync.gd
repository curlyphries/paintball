extends GutTest
## MatchSync end to end on one machine: the ready barrier, a bot covering for a player
## who has gone quiet and giving the body back, a machine that missed the start, and a
## host who walks out.

const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100
const FRAME := 1.0 / 60.0

var _fixture: RefCounted
var _ctx: MatchContext
var _sync: MatchSync
var _toasts: Array[String] = []


func after_each() -> void:
	_fixture.close()


func test_the_host_holds_the_countdown_until_everyone_has_loaded() -> void:
	_open(HOST)
	_sync.ready_timeout_msec = 60000
	_sync.wait_until_ready()
	await wait_physics_frames(2)
	assert_false(_sync._loaded, "nobody has said ready yet")
	_fixture.receive(GUEST, NetProtocol.ready())
	await wait_physics_frames(2)
	assert_false(_sync._loaded, "one of two")
	_fixture.receive(OTHER, NetProtocol.ready())
	await wait_physics_frames(2)
	assert_true(_sync._loaded, "both: the match can start")


func test_the_host_stops_waiting_when_the_time_is_up() -> void:
	_open(HOST)
	_sync.ready_timeout_msec = 150
	_sync.wait_until_ready()
	_fixture.receive(GUEST, NetProtocol.ready())
	await wait_physics_frames(2)
	assert_false(_sync._loaded)
	OS.delay_msec(200)
	await wait_physics_frames(2)
	assert_true(_sync._loaded, "a machine that never loads can't hold the match up for ever")


func test_the_host_does_not_wait_for_a_player_who_has_left_the_room() -> void:
	_open(HOST)
	NetworkManager.players.remove_at(2)
	_sync.ready_timeout_msec = 60000
	_sync.wait_until_ready()
	_fixture.receive(GUEST, NetProtocol.ready())
	await wait_physics_frames(2)
	assert_true(_sync._loaded)


func test_a_guest_says_ready_again_and_again_until_the_round_arrives() -> void:
	_open(GUEST)
	_sync.wait_until_ready()
	assert_eq(_fixture.sent_of(NetProtocol.READY).size(), 1)
	_run(1.2)
	assert_eq(_fixture.sent_of(NetProtocol.READY).size(), 3, "the host may still be loading")
	_fixture.go_live()
	_run(1.2)
	assert_eq(_fixture.sent_of(NetProtocol.READY).size(), 3, "it stops once the round is on")


func test_a_bot_takes_the_body_of_a_player_who_goes_quiet_and_gives_it_back() -> void:
	_open(HOST)
	_fixture.go_live()
	# GUEST keeps sending. OTHER's tab is in the background: in the room, saying nothing.
	_run(5.5, GUEST)
	assert_true(_ctx.roster.is_bot(OTHER), "after five seconds of play a bot has the body")
	assert_true(_fixture.body(OTHER).is_locally_owned, "the host decides its tags now")
	assert_true(_fixture.body(OTHER).brain is BotBrain)
	assert_false(_ctx.roster.is_bot(GUEST), "the player who kept sending is left alone")
	assert_string_contains(_toasts[-1], "P3 has gone quiet")
	var snapshot: Dictionary = _last_snapshot()
	assert_eq(snapshot["bot_run"], [OTHER], "the others are told in the score snapshot")
	var rows: Array = _fixture.read(_fixture.sent_of(NetProtocol.BOTS)[-1], HOST, HOST)["bots"]
	assert_eq(rows.map(func(row: Dictionary) -> int: return row["id"]), [OTHER, BOT])
	# They come back, still where they were when the tab was hidden: not where the bot is.
	_fixture.body(OTHER).global_position = Vector3(40.0, 0.0, 0.0)
	_fixture.receive(OTHER, _state(OTHER, Vector3.ZERO))
	assert_true(_ctx.roster.is_bot(OTHER), "what they say doesn't match the body yet")
	# Their machine takes the host's word for where the body is, and then says the same.
	_fixture.receive(OTHER, _state(OTHER, Vector3(40.5, 0.0, 0.0)))
	assert_false(_ctx.roster.is_bot(OTHER), "now it is theirs again")
	assert_false(_fixture.body(OTHER).is_locally_owned)
	assert_true(_fixture.body(OTHER).brain is NetBrain)
	assert_string_contains(_toasts[-1], "P3 is back")
	assert_eq(_last_snapshot()["bot_run"], [], "and the others are told straight away")


func test_nobody_is_counted_as_gone_during_a_countdown() -> void:
	_open(HOST)
	var spots: Dictionary[int, Transform3D] = {}
	_fixture.match_node.flow.apply_round_start(1, spots, 3.0)
	_run(8.0)
	assert_false(_ctx.roster.is_bot(OTHER), "only silence during live play counts")


func test_a_new_host_already_knows_who_has_gone_quiet() -> void:
	_open(GUEST)
	_fixture.go_live()
	_run(5.5)
	assert_false(_ctx.roster.is_bot(OTHER), "a follower only keeps count")
	_fixture.change_host(GUEST)
	_run(0.1)
	assert_true(_ctx.is_host)
	assert_true(_ctx.roster.is_bot(OTHER), "and acts on it the moment it is the host")
	assert_true(_ctx.roster.is_bot(HOST), "the old host's own body included")


func test_a_follower_learns_from_the_snapshot_whose_body_a_bot_has() -> void:
	_open(GUEST)
	_fixture.go_live()
	var far := Vector3(30.0, 0.0, 0.0)
	_fixture.receive(HOST, _bots([OTHER, BOT], far))
	assert_eq(_sync.protocol.rejected, 0, "the message is not thrown away")
	assert_eq(_sync.protocol.rows_skipped, 1, "only the row this machine can't place")
	assert_almost_eq(_fixture.body(BOT).global_position.x, far.x, 0.01, "the bot still moved")
	assert_ne(_fixture.body(OTHER).global_position.x, far.x)
	_fixture.receive(HOST, _score([OTHER, GUEST]))
	assert_true(_ctx.roster.is_bot(OTHER), "the snapshot names the covered player")
	assert_false(_ctx.roster.is_bot(GUEST), "this machine never marks its own player")
	_fixture.receive(HOST, _bots([OTHER, BOT], far))
	assert_almost_eq(_fixture.body(OTHER).global_position.x, far.x, 0.01, "now the row lands")
	_fixture.receive(OTHER, _state(OTHER, Vector3.ZERO))
	assert_almost_eq(_fixture.body(OTHER).global_position.x, far.x, 0.01, "their own word waits")
	_fixture.receive(HOST, _score([], 2))
	assert_false(_ctx.roster.is_bot(OTHER), "the host gave the body back")
	_fixture.receive(OTHER, _state(OTHER, Vector3.ZERO))
	assert_almost_eq(_fixture.body(OTHER).global_position.x, 0.0, 0.01)


func test_a_player_who_leaves_stays_covered_whatever_an_earlier_snapshot_says() -> void:
	_open(GUEST)
	_fixture.go_live()
	NetworkManager.players.remove_at(2)
	NetworkManager.player_left.emit(OTHER, "P3")
	assert_true(_ctx.roster.is_bot(OTHER))
	# A snapshot the host sent just before it heard: nobody is covered, it says.
	_fixture.receive(HOST, _score([]))
	assert_true(_ctx.roster.is_bot(OTHER), "somebody who is not in the room is not playing")


func test_the_host_tells_everyone_at_once_when_a_player_leaves_the_match() -> void:
	_open(HOST)
	_fixture.go_live()
	_fixture.receive(OTHER, NetProtocol.leave_match())
	assert_true(_ctx.roster.is_bot(OTHER))
	assert_eq(_last_snapshot()["bot_run"], [OTHER])
	assert_eq(_toasts, [], 'no "gone quiet" line for somebody who chose to go')


func test_the_host_sends_the_start_again_to_somebody_who_says_hello_mid_match() -> void:
	_open(HOST)
	_fixture.go_live()
	_fixture.receive(OTHER, NetProtocol.hello("P3"))
	_fixture.receive(OTHER, NetProtocol.hello("P3"))
	var starts: Array[Dictionary] = _fixture.sent_of(NetProtocol.MATCH_START)
	assert_eq(starts.size(), 1, "once, however often they ask in a second")
	var start: Dictionary = _fixture.read(starts[0], HOST, HOST)
	assert_eq(start["seed"], Fixture.SEED)
	assert_eq(start["options"][NetKeys.OPT_MAP], &"arena")
	assert_eq(MatchLaunch.problem_with(start, OTHER), "", "it is the match they belong in")
	assert_true(TeamRoster.from_dict(start["roster"]).is_bot(BOT))


func test_a_machine_already_in_the_match_ignores_the_start_sent_again() -> void:
	_open(GUEST)
	_fixture.go_live()
	_fixture.receive(HOST, MatchLaunch.message_for(_ctx.options))
	assert_false(_sync._stale, "the same match is not loaded twice")
	assert_eq(_ctx.phase, MatchStage.Phase.PLAYING)


func test_a_host_who_walks_out_mid_match_hands_the_room_on() -> void:
	_open(HOST)
	_fixture.go_live()
	_sync.get_parent().remove_child(_sync)
	assert_eq(_fixture.sent_of(NetProtocol.LEAVE_MATCH).size(), 1, "a bot takes the body")
	assert_eq(_fixture.relay_sent, ["resign_host"], "and somebody still playing takes the room")
	assert_true(NetworkManager.room_memory.get(MatchLaunch.LEFT_LIVE_KEY, false))


func test_a_host_who_leaves_after_the_match_keeps_the_room() -> void:
	_open(HOST)
	_fixture.go_live()
	_fixture.match_node.flow.apply_result(ModeRules.UNDECIDED, 0)
	_sync.get_parent().remove_child(_sync)
	assert_eq(_fixture.relay_sent, [], "nothing to hand on: the match is over for everyone")
	assert_false(NetworkManager.room_memory.has(MatchLaunch.LEFT_LIVE_KEY))


func test_when_the_relay_closes_the_room_the_match_plays_on_with_bots() -> void:
	_open(GUEST)
	_fixture.go_live()
	NetworkManager._handle_message(JSON.stringify({"type": "room_closed", "reason": "idle"}))
	assert_eq(NetworkManager.room_code, "")
	assert_true(_ctx.is_host, "this machine runs the rest of the match by itself")
	assert_true(_ctx.roster.is_bot(HOST))
	assert_true(_ctx.roster.is_bot(OTHER))
	assert_string_contains(_toasts[-1], "Playing on with bots")
	assert_eq(_ctx.phase, MatchStage.Phase.PLAYING)


func test_a_machine_left_on_the_result_screen_goes_back_to_the_room_and_is_told_why() -> void:
	_open(GUEST)
	_fixture.go_live()
	_fixture.match_node.flow.apply_result(ModeRules.UNDECIDED, 0)
	_fixture.receive(HOST, _score([], 1))
	_fixture.receive(HOST, _score([], 2))
	assert_true(_fixture.match_node.left, "two snapshots of live play: the match went on")
	assert_eq(NetworkManager.room_memory[MatchLaunch.NOTICE_KEY], MatchLaunch.CARRIED_ON)


func test_a_guest_sends_the_marker_it_is_holding() -> void:
	_open(GUEST)
	_fixture.go_live()
	_fixture.body(GUEST).weapon_mount.equip(&"sniper")
	_run(0.2)
	var state: Dictionary = _fixture.read(_fixture.sent_of(NetProtocol.STATE)[-1], GUEST, HOST)
	assert_eq(state["weapon"], &"sniper")


func _open(local_id: int) -> void:
	_fixture = Fixture.new(self, local_id)
	_ctx = _fixture.ctx
	_toasts.clear()
	_ctx.events.toast.connect(func(text: String) -> void: _toasts.append(text))
	_sync = MatchSync.new()
	add_child_autofree(_sync)
	# The test steps it by hand, so every run counts the same frames.
	_sync.set_physics_process(false)
	_sync.setup(_ctx, _fixture.match_node)


## Steps the link through this many seconds. speaker, if given, sends its state ten
## times a second the way a machine that is awake does.
func _run(seconds: float, speaker: int = -1) -> void:
	for frame: int in int(seconds / FRAME):
		if speaker != -1 and frame % 6 == 0:
			var spot: Vector3 = _fixture.body(speaker).global_position
			_fixture.receive(speaker, _state(speaker, spot))
		_sync._physics_process(FRAME)


func _state(id: int, position: Vector3) -> Dictionary:
	return NetProtocol.state(id, position, 0.0, 0.0, 0, &"smg")


func _bots(ids: Array[int], position: Vector3) -> Dictionary:
	var rows: Array = []
	for id: int in ids:
		rows.append(NetRows.bot_row(id, position, 0.0, 0.0, 0))
	return NetProtocol.bots(rows, [], [], [])


func _score(covered: Array[int], sequence: int = 1) -> Dictionary:
	var flow: Dictionary = {
		"phase": MatchStage.Phase.PLAYING, "number": 1, "sequence": sequence, "bot_run": covered
	}
	return NetProtocol.score(_ctx.scores.snapshot(), 100.0, flow)


func _last_snapshot() -> Dictionary:
	return _fixture.read(_fixture.sent_of(NetProtocol.SCORE)[-1], HOST, HOST)
