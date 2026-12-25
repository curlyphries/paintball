extends GutTest
## NetProtocol: every message survives pack, a trip through JSON and unpack with the same
## values, and comes back typed.

const HOST := 1
const GUEST := 2
const BOT := 100
const SPOT := Vector3(12.345, 1.0, -40.5)
## Seconds between two shots of the Hornet, which the budget scenario of tools/net_test.sh fires
## non-stop. Every shot is a message, so try a faster marker there before you lower this.
const FASTEST_TRIGGER := 0.1

var _protocol: NetProtocol


func before_each() -> void:
	_protocol = NetProtocol.new()
	_protocol.roster = _roster()


func test_hello_carries_the_protocol_version() -> void:
	var message: Dictionary = _trip(GUEST, NetProtocol.hello("Sam"))
	assert_eq(message["kind"], NetProtocol.HELLO)
	assert_eq(message["from"], GUEST)
	assert_eq(message["proto"], NetProtocol.PROTOCOL_VERSION)
	assert_eq(message["name"], "Sam")
	assert_typeof(message["proto"], TYPE_INT)


func test_pick_team_round_trip() -> void:
	assert_eq(_trip(GUEST, NetProtocol.pick_team(1))["team"], 1)
	assert_eq(_trip(GUEST, NetProtocol.pick_team(TeamRoster.NO_TEAM))["team"], TeamRoster.NO_TEAM)


func test_lobby_state_round_trip() -> void:
	var teams: Dictionary[int, int] = {HOST: 0, GUEST: 1}
	var versions: Dictionary[int, int] = {HOST: NetProtocol.PROTOCOL_VERSION, GUEST: 7}
	var message: Dictionary = _trip(HOST, NetProtocol.lobby_state(_options(), teams, versions))
	assert_eq(message["kind"], NetProtocol.LOBBY_STATE)
	assert_eq(message["teams"], teams)
	assert_eq(message["versions"], versions, "who said hello with which version rides along")
	assert_eq(message["options"]["mode"], &"tdm")
	assert_eq(message["options"]["size"], 3)
	assert_eq(message["options"]["time"], -1)


func test_match_start_round_trip_rebuilds_the_same_roster() -> void:
	var sent: Dictionary = NetProtocol.match_start(_options(), _roster().to_dict(), 20261223)
	var message: Dictionary = _trip(HOST, sent)
	assert_eq(message["proto"], NetProtocol.PROTOCOL_VERSION)
	assert_eq(message["seed"], 20261223)
	assert_eq(message["options"]["map"], &"arena")
	var rebuilt: TeamRoster = TeamRoster.from_dict(message["roster"])
	assert_eq(rebuilt.all_members(), [HOST, GUEST, BOT])
	assert_eq(rebuilt.team_of(GUEST), 1)
	assert_true(rebuilt.is_bot(BOT))
	assert_false(rebuilt.is_bot(HOST))
	assert_eq(rebuilt.name_of(GUEST), "Guest")
	assert_eq(rebuilt.team_color(0), _roster().team_color(0))


func test_ready_and_leave_match_carry_nothing() -> void:
	assert_eq(_trip(GUEST, NetProtocol.ready())["kind"], NetProtocol.READY)
	assert_eq(_trip(GUEST, NetProtocol.leave_match())["kind"], NetProtocol.LEAVE_MATCH)


func test_round_start_round_trip() -> void:
	var spots: Dictionary[int, Transform3D] = {
		HOST: Transform3D(Basis(Vector3.UP, 1.25), SPOT),
		BOT: Transform3D(Basis(Vector3.UP, -2.0), Vector3(1.0, 0.5, 2.0)),
	}
	var message: Dictionary = _trip(HOST, NetProtocol.round_start(3, spots, 3.0))
	assert_eq(message["number"], 3)
	assert_almost_eq(float(message["countdown"]), 3.0, 0.001)
	var back: Dictionary[int, Transform3D] = message["spots"]
	assert_eq(back.size(), 2)
	assert_almost_eq(back[HOST].origin, SPOT, Vector3.ONE * 0.002)
	assert_almost_eq(back[HOST].basis.get_euler().y, 1.25, 0.002)
	assert_almost_eq(back[BOT].basis.get_euler().y, -2.0, 0.002)


func test_go_live_round_trip() -> void:
	assert_eq(_trip(HOST, NetProtocol.go_live(2))["number"], 2)


func test_state_round_trip_with_every_flag() -> void:
	var bits: int = NetProtocol.flags(true, false, true)
	var message: Dictionary = _trip(
		GUEST, NetProtocol.state(GUEST, SPOT, 0.5, -0.25, bits, &"sniper")
	)
	assert_eq(message["id"], GUEST)
	assert_eq(message["weapon"], &"sniper", "the marker in the body's hands rides along")
	assert_almost_eq(message["position"], SPOT, Vector3.ONE * 0.002)
	assert_almost_eq(float(message["yaw"]), 0.5, 0.002)
	assert_almost_eq(float(message["pitch"]), -0.25, 0.002)
	assert_true(message["crouch"])
	assert_false(message["sprint"])
	assert_true(message["out"])
	assert_eq(bits, 5, "crouch and out: three flags, and nothing rides in a fourth")


func test_bots_round_trip_carries_states_and_events_together() -> void:
	var pellets := PackedVector3Array([Vector3.FORWARD, Vector3(0.6, 0.0, -0.8)])
	var sent: Dictionary = NetProtocol.bots(
		[NetRows.bot_row(BOT, SPOT, 3.0, 0.1, NetProtocol.flags(false, true, false))],
		[NetRows.shot_row(BOT, &"shotgun", SPOT, pellets)],
		[NetRows.tag_row(BOT, GUEST, SPOT)],
		[NetRows.back_in_row(BOT, SPOT, 1.5)]
	)
	var message: Dictionary = _trip(HOST, sent)
	assert_eq(message["bots"].size(), 1)
	assert_eq(message["bots"][0]["id"], BOT)
	assert_true(message["bots"][0]["sprint"])
	assert_almost_eq(message["bots"][0]["position"], SPOT, Vector3.ONE * 0.002)
	assert_eq(message["shots"][0]["weapon"], &"shotgun")
	var directions: PackedVector3Array = message["shots"][0]["directions"]
	assert_eq(directions.size(), 2)
	assert_almost_eq(directions[1], Vector3(0.6, 0.0, -0.8), Vector3.ONE * 0.001)
	assert_eq(message["tags"][0]["by"], GUEST)
	assert_almost_eq(float(message["back_ins"][0]["yaw"]), 1.5, 0.002)


func test_bots_with_no_events_is_just_states() -> void:
	var sent: Dictionary = NetProtocol.bots([NetRows.bot_row(BOT, SPOT, 0.0, 0.0, 0)], [], [], [])
	assert_false(sent.has("s"), "empty event lists are left off the wire")
	var message: Dictionary = _trip(HOST, sent)
	assert_eq(message["shots"], [])
	assert_eq(message["tags"], [])
	assert_eq(message["back_ins"], [])


func test_shoot_round_trip_keeps_every_pellet() -> void:
	var pellets := PackedVector3Array()
	for index: int in 6:
		pellets.append(Vector3(0.01 * index, 0.02, -1.0).normalized())
	var message: Dictionary = _trip(GUEST, NetProtocol.shoot(GUEST, &"shotgun", SPOT, pellets))
	assert_eq(message["id"], GUEST)
	assert_eq(message["weapon"], &"shotgun")
	assert_almost_eq(message["origin"], SPOT, Vector3.ONE * 0.002)
	var back: PackedVector3Array = message["directions"]
	assert_eq(back.size(), 6)
	for index: int in 6:
		assert_almost_eq(back[index], pellets[index], Vector3.ONE * 0.001)
		assert_almost_eq(back[index].length(), 1.0, 0.0001)


func test_no_marker_out_shoots_the_message_budget() -> void:
	for def: WeaponDef in GameCatalog.load_default().weapons:
		assert_gte(def.fire_interval, FASTEST_TRIGGER, "%s fires no faster" % def.key)
		assert_lte(def.pellets, NetProtocol.MAX_PELLETS, "%s fits in one message" % def.key)


func test_tagged_and_back_in_round_trip() -> void:
	var tag: Dictionary = _trip(GUEST, NetProtocol.tagged(GUEST, BOT, SPOT))
	assert_eq(tag["id"], GUEST)
	assert_eq(tag["by"], BOT)
	assert_almost_eq(tag["position"], SPOT, Vector3.ONE * 0.002)
	var back: Dictionary = _trip(GUEST, NetProtocol.back_in(GUEST, SPOT, -1.0))
	assert_eq(back["id"], GUEST)
	assert_almost_eq(float(back["yaw"]), -1.0, 0.002)


func test_score_round_trip_feeds_a_score_keeper() -> void:
	var keeper := ScoreKeeper.new()
	keeper.reset([0, 1])
	keeper.add_team_points(1, 3)
	keeper.add_personal(BOT, 2)
	var covered: Array[int] = [GUEST]
	var flow: Dictionary = {
		"phase": MatchStage.Phase.PLAYING,
		"number": 2,
		"round_result": ModeRules.UNDECIDED,
		"match_result": ModeRules.TIE,
		"sequence": 41,
		"tag_count": 9,
		"bot_run": covered,
	}
	var message: Dictionary = _trip(HOST, NetProtocol.score(keeper.snapshot(), 123.45, flow))
	assert_eq(message["sequence"], 41)
	assert_eq(message["tag_count"], 9)
	assert_eq(message["bot_run"], covered)
	assert_almost_eq(float(message["clock"]), 123.45, 0.01)
	assert_eq(message["phase"], MatchStage.Phase.PLAYING)
	assert_eq(message["number"], 2)
	assert_eq(message["round_result"], ModeRules.UNDECIDED)
	assert_eq(message["match_result"], ModeRules.TIE)
	var copy := ScoreKeeper.new()
	copy.apply_snapshot(message["scores"])
	assert_eq(copy.team_points(1), 3)
	assert_eq(copy.team_points(0), 0)
	assert_eq(copy.personal(BOT), 2)


func test_result_round_trip() -> void:
	var message: Dictionary = _trip(HOST, NetProtocol.result(ModeRules.UNDECIDED, 1))
	assert_eq(message["round_result"], ModeRules.UNDECIDED)
	assert_eq(message["match_result"], 1)


func test_nothing_was_rejected_by_the_round_trips_above() -> void:
	_trip(GUEST, NetProtocol.state(GUEST, SPOT, 0.0, 0.0, 0, &"smg"))
	_trip(HOST, NetProtocol.go_live(1))
	assert_eq(_protocol.rejected, 0)
	assert_eq(_protocol.warnings_issued, 0)


func test_every_wire_name_is_spelled_once() -> void:
	# The roster travels as TeamRoster.to_dict() wrote it. NetKeys has to agree with it.
	var packed: Dictionary = _roster().to_dict()
	assert_eq(packed.keys(), [NetKeys.TEAMS, NetKeys.MEMBERS])
	assert_eq(packed[NetKeys.TEAMS]["0"].keys(), [NetKeys.NAME, NetKeys.COLOR])
	assert_eq(packed[NetKeys.MEMBERS][str(BOT)].keys(), [NetKeys.TEAM, NetKeys.BOT, NetKeys.NAME])
	# No two fields of one message may share a name. (Different messages may: a bots
	# message and a score both have an "s".)
	var state: Dictionary = NetProtocol.state(GUEST, SPOT, 0.0, 0.0, 0, &"smg")
	assert_eq(state.size(), 7, "seven fields, seven different names")
	var flow: Dictionary = {"bot_run": []}
	assert_eq(NetProtocol.score({}, 0.0, flow).size(), 10)
	# The net scripts read every name from NetKeys. One of the short wire names in quotes
	# anywhere else is a second spelling.
	var stray := RegEx.create_from_string('"([a-z]|cd|ph|rr|mr|tc|br|opts)"')
	for file: String in DirAccess.get_files_at("res://scripts/net"):
		if not file.ends_with(".gd") or file == "net_keys.gd":
			continue
		var text: String = FileAccess.get_file_as_string("res://scripts/net/" + file)
		var found: RegExMatch = stray.search(text)
		var where: String = "" if found == null else found.get_string()
		assert_null(found, "%s spells the wire name %s itself" % [file, where])


func _trip(from_id: int, message: Dictionary) -> Dictionary:
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	var back: Dictionary = _protocol.unpack(from_id, HOST, wire)
	assert_false(back.is_empty(), "%s should survive the trip" % message)
	return back


func _options() -> Dictionary:
	return {"mode": "tdm", "map": "arena", "bots": "normal", "size": 3, "score": 4, "time": -1}


func _roster() -> TeamRoster:
	var roster := TeamRoster.new()
	roster.add_team(0, "Red", Color("#e63333"))
	roster.add_team(1, "Blue", Color("#3366e6"))
	roster.add_member(HOST, 0, false, "Host")
	roster.add_member(GUEST, 1, false, "Guest")
	roster.add_member(BOT, 1, true, "Splat")
	return roster
