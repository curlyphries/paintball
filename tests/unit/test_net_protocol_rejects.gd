extends GutTest
## NetProtocol: a malformed message, or one from the wrong sender, is dropped with one
## warning and never crashes.

const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100
const SPOT := Vector3(1.0, 1.0, 1.0)
const AIM: Array = [0.0, 0.0, -1.0]

var _protocol: NetProtocol


func before_each() -> void:
	_protocol = NetProtocol.new()
	var roster := TeamRoster.new()
	roster.add_team(0, "Red", Color.RED)
	roster.add_team(1, "Blue", Color.BLUE)
	roster.add_member(HOST, 0, false, "Host")
	roster.add_member(GUEST, 1, false, "Guest")
	roster.add_member(OTHER, 1, false, "Other")
	roster.add_member(BOT, 1, true, "Splat")
	_protocol.roster = roster


func test_things_that_are_not_messages_are_dropped() -> void:
	var no_name: Dictionary = {NetKeys.KIND: 5}
	var unknown: Dictionary = {NetKeys.KIND: "no_such_message"}
	for junk: Variant in [null, 7, String(NetProtocol.STATE), [1, 2, 3], {}, no_name, unknown]:
		assert_true(_protocol.unpack(GUEST, HOST, junk).is_empty(), "%s" % [junk])
	assert_eq(_protocol.rejected, 7)


func test_a_missing_key_is_dropped() -> void:
	var fields: Array[String] = [
		NetKeys.ID, NetKeys.POSITION, NetKeys.YAW, NetKeys.PITCH, NetKeys.FLAGS, NetKeys.WEAPON
	]
	for key: String in fields:
		var message: Dictionary = _state()
		message.erase(key)
		assert_true(_protocol.unpack(GUEST, HOST, message).is_empty(), "state without %s" % key)
	var shot: Dictionary = _shoot()
	shot.erase(NetKeys.DIRECTIONS)
	assert_true(_protocol.unpack(GUEST, HOST, shot).is_empty(), "shoot without directions")


func test_a_value_of_the_wrong_type_is_dropped() -> void:
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, "here"), "position as text")
	_expect_rejected(
		GUEST, _with(_state(), NetKeys.POSITION, [1.0, 2.0]), "position with two numbers"
	)
	_expect_rejected(
		GUEST, _with(_state(), NetKeys.POSITION, [1.0, "2", 3.0]), "position holding text"
	)
	_expect_rejected(GUEST, _with(_state(), NetKeys.YAW, "0.5"), "yaw as text")
	_expect_rejected(GUEST, _with(_state(), NetKeys.FLAGS, true), "flags as a boolean")
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.WEAPON, 4), "marker key as a number")
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, "up"), "directions as text")
	_expect_rejected(GUEST, _with(NetProtocol.hello("x"), NetKeys.NAME, 12), "name as a number")
	_expect_rejected(GUEST, NetProtocol.hello("x".repeat(200)), "a 200 character name")


func test_ids_must_be_whole_numbers() -> void:
	_expect_rejected(GUEST, _with(_state(), NetKeys.ID, 2.5), "id 2.5")
	_expect_rejected(GUEST, _with(_state(), NetKeys.ID, "2"), "id as text")
	_expect_rejected(GUEST, _with(_state(), NetKeys.ID, -2), "negative id")
	_expect_rejected(GUEST, _with(_state(), NetKeys.ID, 1.0e12), "huge id")
	var tag: Dictionary = NetProtocol.tagged(GUEST, OTHER, SPOT)
	_expect_rejected(GUEST, _with(tag, NetKeys.BY, 1.5), "shooter 1.5")


func test_numbers_must_be_finite() -> void:
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, [NAN, 0.0, 0.0]), "NaN position")
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, [0.0, INF, 0.0]), "infinite position")
	_expect_rejected(GUEST, _with(_state(), NetKeys.YAW, NAN), "NaN yaw")
	_expect_rejected(GUEST, _with(_state(), NetKeys.PITCH, -INF), "infinite pitch")
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, [0.0, NAN, -1.0]), "NaN direction")


func test_positions_must_be_inside_the_bound() -> void:
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, [501.0, 0.0, 0.0]), "x too far")
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, [0.0, 0.0, -501.0]), "z too far")
	_expect_rejected(GUEST, _with(_state(), NetKeys.POSITION, [0.0, 201.0, 0.0]), "y too high")
	_expect_rejected(
		GUEST, _with(_shoot(), NetKeys.ORIGIN, [0.0, -900.0, 0.0]), "shot from under the map"
	)
	var edge: Dictionary = _protocol.unpack(
		GUEST, HOST, _with(_state(), NetKeys.POSITION, [499.0, 199.0, -499.0])
	)
	assert_false(edge.is_empty(), "just inside the bound is fine")


func test_directions_must_be_length_one() -> void:
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, [0.0, 0.0, -3.0]), "too long")
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, [0.0, 0.0, 0.0]), "zero")
	_expect_rejected(
		GUEST,
		_with(_shoot(), NetKeys.DIRECTIONS, [0.0, 0.0, -1.0, 0.5, 0.5, 0.0]),
		"second one short"
	)
	_expect_rejected(
		GUEST, _with(_shoot(), NetKeys.DIRECTIONS, [0.0, 0.0]), "not a multiple of three"
	)
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, []), "no directions at all")


func test_lists_are_capped() -> void:
	var pellets: Array = []
	for index: int in NetProtocol.MAX_PELLETS + 1:
		pellets.append_array(AIM)
	_expect_rejected(GUEST, _with(_shoot(), NetKeys.DIRECTIONS, pellets), "17 pellets")
	pellets.resize(NetProtocol.MAX_PELLETS * 3)
	assert_false(
		_protocol.unpack(GUEST, HOST, _with(_shoot(), NetKeys.DIRECTIONS, pellets)).is_empty(), "16"
	)
	var rows: Array = []
	for index: int in NetProtocol.MAX_BOTS + 1:
		rows.append(NetRows.bot_row(BOT, SPOT, 0.0, 0.0, 0))
	_expect_rejected(HOST, NetProtocol.bots(rows, [], [], []), "33 bots")
	rows.resize(NetProtocol.MAX_BOTS)
	assert_false(_protocol.unpack(HOST, HOST, NetProtocol.bots(rows, [], [], [])).is_empty(), "32")
	var shots: Array = []
	for index: int in NetProtocol.MAX_BOT_EVENTS + 1:
		shots.append(NetRows.shot_row(BOT, &"smg", SPOT, PackedVector3Array([Vector3.FORWARD])))
	_expect_rejected(HOST, NetProtocol.bots([], shots, [], []), "65 bot shots")


func test_a_bot_row_of_the_wrong_length_is_dropped() -> void:
	var empty: Dictionary = NetProtocol.bots([], [], [], [])
	_expect_rejected(HOST, _with(empty, NetKeys.BOT_ROWS, [[BOT, 0.0, 0.0, 0.0]]), "short row")
	_expect_rejected(HOST, _with(empty, NetKeys.BOT_ROWS, ["bot"]), "row that is text")
	var far_tag: Array = [[BOT, GUEST, 0.0, 9000.0, 0.0, "smg"]]
	_expect_rejected(HOST, _with(empty, NetKeys.BOT_TAGS, far_tag), "far tag")
	var no_rows: Dictionary = empty.duplicate()
	no_rows.erase(NetKeys.BOT_ROWS)
	_expect_rejected(HOST, no_rows, "no rows key")


func test_a_player_may_only_speak_for_its_own_body() -> void:
	_expect_rejected(OTHER, _state(), "state for somebody else")
	_expect_rejected(OTHER, _shoot(), "shot for somebody else")
	_expect_rejected(OTHER, NetProtocol.tagged(GUEST, OTHER, SPOT), "tagging somebody else out")
	_expect_rejected(OTHER, NetProtocol.back_in(GUEST, SPOT, 0.0), "bringing somebody else back")
	_expect_rejected(
		GUEST, NetProtocol.state(BOT, SPOT, 0.0, 0.0, 0, &"smg"), "a guest moving a bot"
	)
	_expect_rejected(HOST, NetProtocol.tagged(BOT, GUEST, SPOT), "a bot tag outside a bots message")


func test_only_the_host_may_send_host_messages() -> void:
	var spots: Dictionary[int, Transform3D] = {GUEST: Transform3D.IDENTITY}
	var teams: Dictionary[int, int] = {GUEST: 0}
	var host_only: Array[Dictionary] = [
		NetProtocol.bots([NetRows.bot_row(BOT, SPOT, 0.0, 0.0, 0)], [], [], []),
		_score({0: 99}),
		NetProtocol.result(-1, 0),
		NetProtocol.round_start(1, spots, 3.0),
		NetProtocol.go_live(1),
		NetProtocol.match_start(_options(), _protocol.roster.to_dict(), 5),
		NetProtocol.lobby_state(_options(), teams),
	]
	for message: Dictionary in host_only:
		var name: String = message[NetKeys.KIND]
		assert_true(_protocol.unpack(GUEST, HOST, message).is_empty(), "%s from a guest" % name)
		assert_false(_protocol.unpack(HOST, HOST, message).is_empty(), "%s from the host" % name)
	# After a handover the old host is just another player.
	assert_true(_protocol.unpack(HOST, GUEST, NetProtocol.go_live(1)).is_empty(), "old host")
	assert_false(_protocol.unpack(GUEST, GUEST, NetProtocol.go_live(1)).is_empty(), "new host")


func test_a_stray_row_is_skipped_and_the_rest_of_the_bots_message_stands() -> void:
	# One id this machine doesn't think is a bot used to cost it the whole message, and
	# with it every bot's position for as long as the two machines disagreed.
	var rows: Array = [
		NetRows.bot_row(GUEST, SPOT, 0.0, 0.0, 0), NetRows.bot_row(BOT, SPOT, 0.0, 0.0, 0)
	]
	var tags: Array = [NetRows.tag_row(GUEST, BOT, SPOT), NetRows.tag_row(BOT, GUEST, SPOT)]
	var shots: Array = [NetRows.shot_row(OTHER, &"smg", SPOT, PackedVector3Array([Vector3.UP]))]
	var message: Dictionary = _protocol.unpack(HOST, HOST, NetProtocol.bots(rows, shots, tags, []))
	assert_false(message.is_empty(), "the message is kept")
	assert_eq(_protocol.rejected, 0)
	assert_eq(message["bots"].size(), 1, "the player's row is skipped, the bot's stays")
	assert_eq(message["bots"][0]["id"], BOT)
	assert_eq(message["tags"].size(), 1)
	assert_eq(message["tags"][0]["id"], BOT)
	assert_eq(message["shots"].size(), 0)
	assert_eq(_protocol.rows_skipped, 3)


func test_a_bot_tag_by_somebody_who_is_not_in_the_match_is_skipped() -> void:
	var tags: Array = [NetRows.tag_row(BOT, 99999, SPOT), NetRows.tag_row(BOT, -1, SPOT)]
	var message: Dictionary = _protocol.unpack(HOST, HOST, NetProtocol.bots([], [], tags, []))
	assert_eq(message["tags"].size(), 1, "nobody (-1) is allowed, a made-up id is not")
	assert_eq(message["tags"][0]["by"], -1)


func test_a_tag_has_to_name_a_shooter_who_is_in_the_match() -> void:
	_expect_rejected(GUEST, NetProtocol.tagged(GUEST, 99999, SPOT), "tagged by id 99999")
	_expect_rejected(GUEST, NetProtocol.tagged(GUEST, 9, SPOT), "tagged by an id not in the roster")
	assert_false(_protocol.unpack(GUEST, HOST, NetProtocol.tagged(GUEST, -1, SPOT)).is_empty())
	assert_false(_protocol.unpack(GUEST, HOST, NetProtocol.tagged(GUEST, BOT, SPOT)).is_empty())


func test_a_player_a_bot_covers_for_may_still_speak_and_the_host_speaks_for_them_too() -> void:
	_protocol.roster.set_bot(OTHER, true)
	var said: Dictionary = _protocol.unpack(
		OTHER, HOST, NetProtocol.state(OTHER, SPOT, 0.0, 0.0, 0, &"")
	)
	assert_false(said.is_empty(), "they have to be heard, or they could never come back")
	var rows: Array = [NetRows.bot_row(OTHER, SPOT, 0.0, 0.0, 0)]
	var message: Dictionary = _protocol.unpack(HOST, HOST, NetProtocol.bots(rows, [], [], []))
	assert_eq(message["bots"].size(), 1, "the host moves the covered body")


func test_the_host_may_speak_for_this_machines_own_body_while_it_covers_for_it() -> void:
	var rows: Array = [NetRows.bot_row(GUEST, SPOT, 0.0, 0.0, 0)]
	var bots: Dictionary = NetProtocol.bots(rows, [], [], [])
	assert_eq(_protocol.unpack(HOST, HOST, bots)["bots"].size(), 0, "not for anybody's body")
	_protocol.local_id = GUEST
	assert_eq(_protocol.unpack(HOST, HOST, bots)["bots"].size(), 1, "but for this machine's own")


func test_somebody_who_is_not_in_the_match_cannot_speak() -> void:
	_expect_rejected(
		9, NetProtocol.state(9, SPOT, 0.0, 0.0, 0, &"smg"), "an id the roster has never seen"
	)


func test_a_broken_match_start_is_dropped() -> void:
	var good: Dictionary = NetProtocol.match_start(_options(), _protocol.roster.to_dict(), 5)
	_expect_rejected(HOST, _with(good, NetKeys.SEED, 0), "seed 0")
	var nobody: Dictionary = {NetKeys.TEAMS: {}, NetKeys.MEMBERS: {}}
	_expect_rejected(HOST, _with(good, NetKeys.ROSTER, nobody), "empty roster")
	_expect_rejected(HOST, _with(good, NetKeys.ROSTER, "everyone"), "roster as text")
	var half: Dictionary = {NetKeys.OPT_MODE: "tdm"}
	_expect_rejected(HOST, _with(good, NetKeys.OPTIONS, half), "options with keys missing")
	var orphan: Dictionary = _protocol.roster.to_dict()
	orphan[NetKeys.MEMBERS]["2"][NetKeys.TEAM] = 7
	_expect_rejected(
		HOST, _with(good, NetKeys.ROSTER, orphan), "a member on a team that isn't there"
	)
	var named: Dictionary = _protocol.roster.to_dict()
	named[NetKeys.MEMBERS]["abc"] = named[NetKeys.MEMBERS]["2"].duplicate()
	_expect_rejected(HOST, _with(good, NetKeys.ROSTER, named), "a member whose id is not a number")
	# Bots are numbered from 100. A person with an id up there would be taken for one.
	var high: Dictionary = _protocol.roster.to_dict()
	high[NetKeys.MEMBERS]["100"][NetKeys.BOT] = false
	_expect_rejected(HOST, _with(good, NetKeys.ROSTER, high), "a person with a bot's id")


func test_a_setup_message_from_another_version_is_read_only_for_its_version() -> void:
	# Its other fields may have changed shape. The point is to say "different version".
	var theirs: int = NetProtocol.PROTOCOL_VERSION + 1
	var start: Dictionary = {
		NetKeys.KIND: String(NetProtocol.MATCH_START), NetKeys.PROTO: theirs, "new_field": [1]
	}
	var lobby: Dictionary = {NetKeys.KIND: String(NetProtocol.LOBBY_STATE), NetKeys.PROTO: theirs}
	assert_eq(_protocol.unpack(HOST, HOST, start).get("proto"), theirs)
	assert_eq(_protocol.unpack(HOST, HOST, lobby).get("proto"), theirs)
	assert_eq(_protocol.rejected, 0)
	assert_eq(
		MatchLaunch.problem_with(_protocol.unpack(HOST, HOST, start), GUEST),
		MatchLaunch.WRONG_VERSION
	)


func test_unknown_keys_are_left_behind() -> void:
	var message: Dictionary = _protocol.unpack(GUEST, HOST, _with(_state(), "teleport", true))
	assert_false(message.is_empty())
	assert_false(message.has("teleport"))
	var options: Dictionary = _options()
	options["cheat"] = "on"
	var start: Dictionary = _protocol.unpack(
		HOST, HOST, NetProtocol.match_start(options, _protocol.roster.to_dict(), 5)
	)
	assert_false(start["options"].has("cheat"))


func test_a_broken_score_is_dropped() -> void:
	var good: Dictionary = _score({0: 1})
	_expect_rejected(HOST, _with(good, NetKeys.PHASE, 9), "a phase that doesn't exist")
	_expect_rejected(HOST, _with(good, NetKeys.CLOCK, -5.0), "a negative clock")
	var red: Dictionary = {NetKeys.TEAMS: {"red": 1}, NetKeys.PERSONAL: {}}
	_expect_rejected(HOST, _with(good, NetKeys.SCORES, red), "team called red")
	var half: Dictionary = {NetKeys.TEAMS: {"0": 1.5}, NetKeys.PERSONAL: {}}
	_expect_rejected(HOST, _with(good, NetKeys.SCORES, half), "half a point")
	_expect_rejected(HOST, _with(good, NetKeys.SCORES, [1, 2]), "scores as a list")
	_expect_rejected(HOST, _with(good, NetKeys.SEQUENCE, -1), "a negative snapshot number")
	_expect_rejected(HOST, _with(good, NetKeys.TAG_COUNT, "many"), "a tag count that is text")
	_expect_rejected(HOST, _with(good, NetKeys.BOT_RUN, [2, "x"]), "a covered player who is text")
	_expect_rejected(HOST, _with(good, NetKeys.BOT_RUN, 2), "covered players not in a list")


func test_one_warning_per_kind_per_sender() -> void:
	for index: int in 5:
		_protocol.unpack(OTHER, HOST, _state())
	assert_eq(_protocol.rejected, 5)
	assert_eq(_protocol.warnings_issued, 1, "five bad states from one sender warn once")
	_protocol.unpack(OTHER, HOST, _shoot())
	assert_eq(_protocol.warnings_issued, 2, "a different kind warns again")
	_protocol.unpack(GUEST, HOST, _with(_state(), NetKeys.POSITION, "x"))
	assert_eq(_protocol.warnings_issued, 3, "a different sender warns again")


func _expect_rejected(from_id: int, message: Dictionary, what: String) -> void:
	var before: int = _protocol.rejected
	assert_true(_protocol.unpack(from_id, HOST, message).is_empty(), what + " should be dropped")
	assert_eq(_protocol.rejected, before + 1, what + " should be counted")


func _state() -> Dictionary:
	return NetProtocol.state(GUEST, SPOT, 0.0, 0.0, 0, &"smg")


func _score(team_points: Dictionary) -> Dictionary:
	var flow: Dictionary = {"phase": 2, "number": 1, "bot_run": []}
	return NetProtocol.score({"teams": team_points, "personal": {}}, 10.0, flow)


func _shoot() -> Dictionary:
	return NetProtocol.shoot(GUEST, &"smg", SPOT, PackedVector3Array([Vector3.FORWARD]))


func _with(message: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy: Dictionary = message.duplicate(true)
	copy[key] = value
	return copy


func _options() -> Dictionary:
	return {
		NetKeys.OPT_MODE: "tdm",
		NetKeys.OPT_MAP: "arena",
		NetKeys.OPT_BOTS: "normal",
		NetKeys.OPT_SIZE: 3,
		NetKeys.OPT_SCORE: 4,
		NetKeys.OPT_TIME: -1,
	}
