extends GutTest
## LobbyRoom: team picks, shuffle, auto-balance and making the picks fit the team size.

const RED := 0
const BLUE := 1

var _room: LobbyRoom
var _catalog: GameCatalog


func before_each() -> void:
	_room = LobbyRoom.new()
	_catalog = GameCatalog.load_default()
	_room.make_valid(_catalog)


func test_a_pick_puts_a_player_on_a_side_and_can_be_taken_back() -> void:
	_room.pick(1, BLUE)
	assert_eq(_room.team_of(1), BLUE)
	_room.pick(1, TeamRoster.NO_TEAM)
	assert_eq(_room.team_of(1), TeamRoster.NO_TEAM)
	_room.pick(1, 7)
	assert_eq(_room.team_of(1), TeamRoster.NO_TEAM, "there is no team 7")


func test_members_lists_each_side_and_the_undecided() -> void:
	_room.pick(3, RED)
	_room.pick(1, RED)
	_room.pick(2, BLUE)
	assert_eq(_room.members(RED, _ids(4)), [1, 3])
	assert_eq(_room.members(BLUE, _ids(4)), [2])
	assert_eq(_room.members(TeamRoster.NO_TEAM, _ids(4)), [4])


func test_keep_only_forgets_players_who_left() -> void:
	_room.pick(1, RED)
	_room.pick(2, BLUE)
	_room.versions[2] = NetProtocol.PROTOCOL_VERSION
	_room.keep_only([1])
	assert_eq(_room.team_of(2), TeamRoster.NO_TEAM)
	assert_false(_room.is_compatible(2))


func test_only_the_same_protocol_version_is_compatible() -> void:
	_room.versions[1] = NetProtocol.PROTOCOL_VERSION
	_room.versions[2] = NetProtocol.PROTOCOL_VERSION + 1
	assert_true(_room.is_compatible(1))
	assert_false(_room.is_compatible(2), "a newer build")
	assert_false(_room.is_compatible(3), "somebody who never said hello")


func test_shuffle_deals_everyone_into_two_even_sides() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value: int in 20:
		rng.seed = seed_value
		_room.shuffle(_ids(7), rng)
		var red: int = _room.members(RED, _ids(7)).size()
		var blue: int = _room.members(BLUE, _ids(7)).size()
		assert_eq(red + blue, 7, "everyone has a side")
		assert_eq(absi(red - blue), 1, "seven people split four and three")


func test_shuffle_does_not_always_give_the_same_teams() -> void:
	var rng := RandomNumberGenerator.new()
	var seen: Dictionary[String, bool] = {}
	for seed_value: int in 20:
		rng.seed = seed_value
		_room.shuffle(_ids(6), rng)
		seen[str(_room.members(RED, _ids(6)))] = true
	assert_gt(seen.size(), 3)


func test_auto_balance_places_the_undecided_and_evens_the_sides() -> void:
	for id: int in [1, 2, 3, 4, 5]:
		_room.pick(id, RED)
	_room.auto_balance(_ids(6))
	assert_eq(_room.members(RED, _ids(6)).size(), 3)
	assert_eq(_room.members(BLUE, _ids(6)).size(), 3)
	assert_eq(_room.team_of(1), RED, "the first to pick keep their side")
	assert_eq(_room.team_of(6), BLUE, "the undecided player went to the smaller side")


func test_auto_balance_leaves_even_sides_alone() -> void:
	_room.pick(1, RED)
	_room.pick(2, BLUE)
	_room.pick(3, BLUE)
	_room.auto_balance(_ids(3))
	assert_eq(_room.team_of(1), RED)
	assert_eq(_room.team_of(2), BLUE)
	assert_eq(_room.team_of(3), BLUE)


func test_fit_grows_the_team_size_to_hold_everyone() -> void:
	_room.team_size = 1
	_room.fit(_ids(5))
	assert_eq(_room.team_size, 3, "five people need 3v3")
	for id: int in _ids(5):
		assert_ne(_room.team_of(id), TeamRoster.NO_TEAM, "player %d has a side" % id)


func test_fit_moves_the_overflow_across() -> void:
	_room.team_size = 2
	for id: int in [1, 2, 3, 4]:
		_room.pick(id, RED)
	_room.fit(_ids(4))
	assert_eq(_room.members(RED, _ids(4)), [1, 2])
	assert_eq(_room.members(BLUE, _ids(4)), [3, 4])


func test_fit_keeps_an_uneven_split_that_fits() -> void:
	_room.team_size = 3
	for id: int in [1, 2, 3]:
		_room.pick(id, RED)
	_room.fit(_ids(3))
	assert_eq(_room.members(RED, _ids(3)), [1, 2, 3], "three friends against three bots is fine")


func test_fit_then_roster_builder_fills_both_sides_with_bots() -> void:
	_room.team_size = 3
	_room.pick(1, RED)
	_room.pick(2, RED)
	_room.pick(3, BLUE)
	_room.fit(_ids(3))
	var names: Dictionary[int, String] = {1: "A", 2: "B", 3: "C"}
	var config: ModeConfig = _catalog.mode(&"tdm").duplicate() as ModeConfig
	config.team_size = _room.team_size
	var roster: TeamRoster = RosterBuilder.build(
		config, _catalog.teams, _room.humans(names, true), true
	)
	assert_eq(roster.members(RED).size(), 3)
	assert_eq(roster.members(BLUE).size(), 3)
	assert_eq(roster.team_of(3), BLUE)
	var bots: int = 0
	for id: int in roster.all_members():
		bots += 1 if roster.is_bot(id) else 0
	assert_eq(bots, 3)


func test_options_survive_the_protocol() -> void:
	_room.mode_key = &"tdm"
	_room.team_size = 4
	_room.score_to_win = 7
	_room.pick(2, BLUE)
	var protocol := NetProtocol.new()
	var wire: Variant = JSON.parse_string(
		JSON.stringify(NetProtocol.lobby_state(_room.options(), _room.picks))
	)
	var message: Dictionary = protocol.unpack(1, 1, wire)
	var copy := LobbyRoom.new()
	var picks: Dictionary[int, int] = message["teams"]
	copy.apply(message["options"], picks)
	assert_eq(copy.options(), _room.options())
	assert_eq(copy.team_of(2), BLUE)


## The host's "when you're tagged" choice rides with the other options, so every machine
## in the match plays it the same way.
func test_the_when_tagged_choice_travels_with_the_options() -> void:
	assert_eq(_room.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW, "what a new room plays")
	assert_eq(_room.options()[NetKeys.OPT_TAGGED], 0)
	_room.when_tagged = MatchOptions.WhenTagged.AT_BASE
	assert_eq(_room.options()[NetKeys.OPT_TAGGED], 1)
	var protocol := NetProtocol.new()
	var wire: Variant = JSON.parse_string(
		JSON.stringify(NetProtocol.lobby_state(_room.options(), _room.picks))
	)
	var message: Dictionary = protocol.unpack(1, 1, wire)
	var copy := LobbyRoom.new()
	var picks: Dictionary[int, int] = message["teams"]
	copy.apply(message["options"], picks)
	assert_eq(copy.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	var kept := LobbyRoom.new()
	kept.from_memory(_room.to_memory())
	assert_eq(kept.when_tagged, MatchOptions.WhenTagged.AT_BASE, "and survives a match")


## Two numbers mean something on the wire. Any other is the usual way and never an error.
func test_a_number_for_a_way_back_the_game_does_not_have_is_somewhere_new() -> void:
	assert_eq(LobbyRoom.tagged_from(0), MatchOptions.WhenTagged.SOMEWHERE_NEW)
	assert_eq(LobbyRoom.tagged_from(1), MatchOptions.WhenTagged.AT_BASE)
	for odd: int in [2, 3, -1, 77]:
		assert_eq(LobbyRoom.tagged_from(odd), MatchOptions.WhenTagged.SOMEWHERE_NEW, str(odd))
	for choice: int in MatchOptions.WhenTagged.size():
		var number: int = LobbyRoom.tagged_number(choice as MatchOptions.WhenTagged)
		assert_eq(LobbyRoom.tagged_from(number), choice, "there and back")


## What a room kept from before a match is read the same way: a number it cannot place
## leaves the room on the usual way.
func test_a_kept_room_with_a_way_back_the_game_does_not_have_opens_on_somewhere_new() -> void:
	var memory: Dictionary = _room.to_memory()
	(memory["options"] as Dictionary)[NetKeys.OPT_TAGGED] = 2
	var kept := LobbyRoom.new()
	kept.when_tagged = MatchOptions.WhenTagged.AT_BASE
	kept.from_memory(memory)
	assert_eq(kept.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW)
	assert_engine_error_count(0)


## A machine on the same version that sends a third way back has its message refused, the
## same as any other number out of range. A machine on another version is turned away by
## the version before its choices are read at all.
func test_a_third_way_back_on_the_wire_is_refused_not_played() -> void:
	var packed: Dictionary = NetProtocol.lobby_state(_room.options(), _room.picks)
	(packed[NetKeys.OPTIONS] as Dictionary)[NetKeys.OPT_TAGGED] = 2
	var protocol := NetProtocol.new()
	var message: Dictionary = protocol.unpack(1, 1, JSON.parse_string(JSON.stringify(packed)))
	assert_true(message.is_empty(), "nothing of it is used")
	assert_eq(protocol.rejected, 1)
	var older: Dictionary = NetProtocol.lobby_state(_room.options(), _room.picks)
	older[NetKeys.PROTO] = NetProtocol.PROTOCOL_VERSION - 1
	(older[NetKeys.OPTIONS] as Dictionary)[NetKeys.OPT_TAGGED] = "on foot"
	var read: Dictionary = protocol.unpack(1, 1, JSON.parse_string(JSON.stringify(older)))
	assert_eq(read["proto"], NetProtocol.PROTOCOL_VERSION - 1, "only its version is read")
	assert_true((read["options"] as Dictionary).is_empty())
	assert_engine_error_count(0)


func test_options_that_do_not_say_come_back_somewhere_new() -> void:
	var options: Dictionary = _room.options()
	options.erase(NetKeys.OPT_TAGGED)
	var protocol := NetProtocol.new()
	var wire: Variant = JSON.parse_string(
		JSON.stringify(NetProtocol.lobby_state(options, _room.picks))
	)
	var message: Dictionary = protocol.unpack(1, 1, wire)
	assert_ne(message.get("kind", &""), &"", "still a message this build reads")
	assert_eq(message["options"][NetKeys.OPT_TAGGED], 0)
	options[NetKeys.OPT_TAGGED] = 2
	wire = JSON.parse_string(JSON.stringify(NetProtocol.lobby_state(options, _room.picks)))
	assert_true(protocol.unpack(1, 1, wire).is_empty(), "a choice the game does not have")


func test_memory_round_trip() -> void:
	_room.team_size = 2
	_room.pick(5, RED)
	_room.versions[5] = NetProtocol.PROTOCOL_VERSION
	var copy := LobbyRoom.new()
	copy.from_memory(_room.to_memory())
	assert_eq(copy.options(), _room.options())
	assert_eq(copy.team_of(5), RED)
	assert_true(copy.is_compatible(5))


func test_make_valid_swaps_a_map_the_mode_cannot_use() -> void:
	_room.map_key = &"no_such_map"
	_room.team_size = 99
	_room.make_valid(_catalog)
	assert_ne(_room.map_key, &"no_such_map")
	assert_true(_room.team_size <= LobbyRoom.MAX_TEAM_SIZE)


func _ids(count: int) -> Array[int]:
	var ids: Array[int] = []
	for id: int in range(1, count + 1):
		ids.append(id)
	return ids
