extends GutTest
## The host's rows for match length, score to win and "When tagged": each mode's
## own steps, that a pick reaches the match on every machine, and that a mode played in
## rounds reads the two numbers as rounds to win and seconds a round.

const HOST := 1
const GUEST := 2
const MODES: Array[StringName] = [&"tdm", &"elimination", &"ffa"]

var _session: LobbySession
var _choices: LobbyChoices


func after_each() -> void:
	_choices = null
	NetworkManager._reset_state()


func test_the_data_file_has_steps_for_every_mode_on_offer() -> void:
	var rules: RoomChoiceRules = RoomChoiceRules.load_default()
	var catalog: GameCatalog = GameCatalog.load_default()
	var keys: Array[StringName] = []
	for config: ModeConfig in catalog.modes:
		keys.append(config.key)
		assert_gt(rules.lengths_for(config.key).size(), 1, "%s has lengths to pick" % config.key)
		for minutes: int in rules.lengths_for(config.key):
			assert_between(minutes, 1, 60, "%s: a length a match can sensibly run" % config.key)
		for score: int in rules.scores_for(config.key):
			assert_between(score, 1, NetUnpackSetup.MAX_SCORE, "%s: others accept it" % config.key)
		assert_true(rules.score_words.has(config.key), "%s names its points" % config.key)
	assert_eq(keys, MODES, "this test knows every mode the room screen offers")
	for mode_key: StringName in rules.length_minutes.keys() + rules.score_steps.keys():
		assert_true(catalog.has_mode(mode_key), "%s is a mode this game has" % mode_key)


func test_every_mode_shows_its_own_steps_with_the_usual_among_them() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	assert_eq(_choices.title(LobbyChoices.LENGTH), "Match length")
	assert_eq(_choices.title(LobbyChoices.SCORE), "Score to win")
	assert_eq(
		Array(_choices.labels(LobbyChoices.LENGTH)),
		["3 minutes", "5 minutes", "8 minutes", "10 minutes", "15 minutes", "20 minutes"]
	)
	assert_eq(_shown(LobbyChoices.LENGTH), "5 minutes", "the mode's own is what a new room has")
	assert_eq(_choices.hint(LobbyChoices.LENGTH), "Usual: 5 minutes")
	assert_eq(_shown(LobbyChoices.SCORE), "20 tags")
	assert_eq(_choices.hint(LobbyChoices.SCORE), "Usual: 20 tags")
	_pick_mode(&"ffa")
	assert_eq(_shown(LobbyChoices.SCORE), "No limit", "free-for-all is on the clock alone")
	assert_eq(_choices.labels(LobbyChoices.SCORE)[1], "10 tags")
	assert_eq(_choices.hint(LobbyChoices.SCORE), "Usual: no limit")


func test_a_mode_played_in_rounds_counts_rounds_and_round_length() -> void:
	_enter_room(HOST)
	_pick_mode(&"elimination")
	assert_eq(_choices.title(LobbyChoices.LENGTH), "Round length")
	assert_eq(_choices.title(LobbyChoices.SCORE), "Rounds to win")
	assert_eq(
		Array(_choices.labels(LobbyChoices.LENGTH)),
		["1 minute", "2 minutes", "3 minutes"],
		"one of a thing is not plural"
	)
	assert_eq(Array(_choices.labels(LobbyChoices.SCORE)), ["2 rounds", "3 rounds", "5 rounds"])
	assert_eq(_shown(LobbyChoices.LENGTH), "2 minutes")
	assert_eq(_shown(LobbyChoices.SCORE), "3 rounds")
	assert_eq(_choices.hint(LobbyChoices.SCORE), "Usual: 3 rounds")


func test_every_mode_has_a_clock_and_a_score_to_set() -> void:
	_enter_room(HOST)
	for mode_key: StringName in MODES:
		_pick_mode(mode_key)
		assert_true(_choices.offered(LobbyChoices.LENGTH), "%s has a clock to set" % mode_key)
		assert_true(_choices.offered(LobbyChoices.SCORE), "%s has a score to set" % mode_key)
	for key: StringName in [LobbyChoices.MODE, LobbyChoices.MAP, LobbyChoices.SIZE]:
		assert_true(_choices.offered(key))


## A mode the data file gives no steps would show a row with nothing to pick.
func test_a_row_with_nothing_to_pick_is_not_offered() -> void:
	_enter_room(HOST)
	_choices._rules = RoomChoiceRules.new()
	assert_false(_choices.offered(LobbyChoices.LENGTH))
	assert_false(_choices.offered(LobbyChoices.SCORE))


func test_a_usual_that_is_no_step_gets_a_place_among_them() -> void:
	_enter_room(HOST)
	_choices._rules = RoomChoiceRules.new()
	_choices._rules.length_minutes = {&"tdm": PackedInt32Array([3, 8])}
	assert_eq(Array(_choices.labels(LobbyChoices.LENGTH)), ["3 minutes", "5 minutes", "8 minutes"])
	assert_eq(_shown(LobbyChoices.LENGTH), "5 minutes")


func test_when_tagged_is_offered_where_a_tagged_player_has_a_base_to_come_back_at() -> void:
	_enter_room(HOST)
	for mode_key: StringName in MODES:
		_pick_mode(mode_key)
		assert_eq(_choices.offered(LobbyChoices.TAGGED), mode_key == &"tdm", String(mode_key))
	_pick_mode(&"tdm")
	assert_eq(_choices.title(LobbyChoices.TAGGED), "When tagged")
	# The Play screen's own words, and the same two ways back: there is no third.
	var words: PackedStringArray = _choices.labels(LobbyChoices.TAGGED)
	assert_eq(words, PlayWords.WHEN_TAGGED_LABELS)
	assert_eq(words.size(), MatchOptions.WhenTagged.size())
	assert_eq(LobbyChoices.TAGGED_HINTS.size(), MatchOptions.WhenTagged.size())
	assert_eq(_shown(LobbyChoices.TAGGED), "Come back somewhere new", "what a new room plays")
	assert_ne(_choices.hint(LobbyChoices.TAGGED), "")
	var before: String = _choices.hint(LobbyChoices.TAGGED)
	_pick_label(LobbyChoices.TAGGED, "Come back at your base")
	assert_eq(_session.room.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	assert_eq(_shown(LobbyChoices.TAGGED), "Come back at your base")
	assert_ne(_choices.hint(LobbyChoices.TAGGED), before, "the hint follows the pick")
	# Another mode keeps the pick: it is the room's, not the mode's.
	_pick_mode(&"ffa")
	assert_eq(_shown(LobbyChoices.TAGGED), "Come back at your base")
	_pick_label(LobbyChoices.TAGGED, "Come back somewhere new")
	assert_eq(_session.room.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW)


func test_the_base_the_host_picked_reaches_the_match_on_host_and_guest() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	_pick_label(LobbyChoices.TAGGED, "Come back at your base")
	var message: Dictionary = _session.build_start_message()
	var checked: Dictionary = LobbyStart.checked(_session.protocol, message, HOST, _session.catalog)
	var hosts: MatchOptions = MatchLaunch.options_from(checked, HOST, true)
	assert_eq(hosts.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	var read: Dictionary = NetProtocol.new().unpack(HOST, HOST, wire)
	var guests: MatchOptions = MatchLaunch.options_from(read, GUEST, false)
	assert_eq(guests.when_tagged, MatchOptions.WhenTagged.AT_BASE)


func test_a_guest_is_told_about_the_base_and_only_where_it_means_something() -> void:
	_enter_room(GUEST)
	var theirs := LobbyRoom.new()
	theirs.make_valid(_session.catalog)
	theirs.mode_key = &"tdm"
	NetworkManager.game_data_received.emit(HOST, NetProtocol.lobby_state(theirs.options(), {}))
	assert_false(_choices.summary().contains("base"), "the usual way adds nothing to the line")
	theirs.when_tagged = MatchOptions.WhenTagged.AT_BASE
	NetworkManager.game_data_received.emit(HOST, NetProtocol.lobby_state(theirs.options(), {}))
	assert_string_ends_with(_choices.summary(), " Tagged players come back at their base.")
	# Nobody comes back in Last Team Standing, so there is nothing to tell anybody about.
	theirs.mode_key = &"elimination"
	NetworkManager.game_data_received.emit(HOST, NetProtocol.lobby_state(theirs.options(), {}))
	assert_false(_choices.summary().contains("base"))


func test_changing_the_mode_puts_both_rows_back_to_the_modes_own() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	_pick_label(LobbyChoices.LENGTH, "15 minutes")
	_pick_label(LobbyChoices.SCORE, "50 tags")
	assert_eq(_session.room.time_limit_seconds, 900)
	assert_eq(_session.room.score_to_win, 50)
	_pick_mode(&"elimination")
	assert_eq(_session.room.time_limit_seconds, -1, "the mode's own clock")
	assert_eq(_session.room.score_to_win, 0, "the mode's own score")
	assert_eq(_shown(LobbyChoices.LENGTH), "2 minutes")
	assert_eq(_shown(LobbyChoices.SCORE), "3 rounds")


func test_picking_the_usual_keeps_the_modes_own_and_not_a_number() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	_pick_label(LobbyChoices.SCORE, "30 tags")
	_pick_label(LobbyChoices.SCORE, "20 tags")
	assert_eq(_session.room.score_to_win, 0)
	_pick_label(LobbyChoices.LENGTH, "3 minutes")
	_pick_label(LobbyChoices.LENGTH, "5 minutes")
	assert_eq(_session.room.time_limit_seconds, -1)


func test_a_number_that_is_no_step_shows_as_the_usual_on_the_hosts_row() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	_session.edit(
		func(room: LobbyRoom) -> void:
			room.score_to_win = 7
			room.time_limit_seconds = 80
	)
	assert_eq(_shown(LobbyChoices.SCORE), "20 tags")
	assert_eq(_shown(LobbyChoices.LENGTH), "5 minutes")


## A host on a changed game can send numbers that are no step. The match runs to them,
## so the guest is told them, and not the mode's usual.
func test_a_guest_is_told_the_number_the_match_will_use_even_if_it_is_no_step() -> void:
	_enter_room(GUEST)
	var theirs := LobbyRoom.new()
	theirs.make_valid(_session.catalog)
	theirs.mode_key = &"tdm"
	theirs.score_to_win = 7
	theirs.time_limit_seconds = 80
	NetworkManager.game_data_received.emit(HOST, NetProtocol.lobby_state(theirs.options(), {}))
	assert_string_ends_with(_choices.summary(), " Match length: 80 seconds. Score to win: 7 tags.")
	var options := MatchOptions.new()
	options.mode_key = &"tdm"
	options.score_to_win = _session.room.score_to_win
	options.time_limit_seconds = _session.room.time_limit_seconds
	var config: ModeConfig = _config_for(options)
	assert_eq([config.score_to_win, config.time_limit_seconds], [7, 80], "as the match reads them")


func test_the_picked_length_and_score_reach_the_match_on_host_and_guest() -> void:
	_enter_room(HOST)
	_pick_mode(&"tdm")
	_pick_label(LobbyChoices.LENGTH, "10 minutes")
	_pick_label(LobbyChoices.SCORE, "30 tags")
	var message: Dictionary = _session.build_start_message()
	var checked: Dictionary = LobbyStart.checked(_session.protocol, message, HOST, _session.catalog)
	var hosts: MatchOptions = MatchLaunch.options_from(checked, HOST, true)
	assert_eq(hosts.time_limit_seconds, 600)
	assert_eq(hosts.score_to_win, 30)
	# The guest reads the same message after its trip through the relay.
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	var read: Dictionary = NetProtocol.new().unpack(HOST, HOST, wire)
	var guests: MatchOptions = MatchLaunch.options_from(read, GUEST, false)
	assert_eq(guests.time_limit_seconds, 600)
	assert_eq(guests.score_to_win, 30)
	var config: ModeConfig = _config_for(guests)
	assert_eq(config.time_limit_seconds, 600)
	assert_eq(config.score_to_win, 30)


func test_a_guest_sees_the_hosts_length_and_score_in_the_room() -> void:
	_enter_room(HOST)
	_pick_mode(&"ffa")
	_pick_label(LobbyChoices.LENGTH, "15 minutes")
	_pick_label(LobbyChoices.SCORE, "25 tags")
	var state: Dictionary = NetProtocol.lobby_state(_session.room.options(), {})
	_enter_room(GUEST)
	NetworkManager.game_data_received.emit(HOST, JSON.parse_string(JSON.stringify(state)))
	assert_eq(_session.room.time_limit_seconds, 900)
	assert_eq(_session.room.score_to_win, 25)
	assert_eq(_shown(LobbyChoices.LENGTH), "15 minutes")
	assert_eq(_shown(LobbyChoices.SCORE), "25 tags")
	var told: String = _choices.summary()
	assert_string_contains(told, "Free-for-All")
	assert_string_ends_with(told, " Match length: 15 minutes. Score to win: 25 tags.")


func test_a_guest_is_told_rounds_in_a_round_mode() -> void:
	_enter_room(GUEST)
	assert_eq(_choices.summary(), "Waiting for the host...", "nothing to tell yet")
	var theirs := LobbyRoom.new()
	theirs.make_valid(_session.catalog)
	theirs.mode_key = &"elimination"
	theirs.score_to_win = 2
	NetworkManager.game_data_received.emit(HOST, NetProtocol.lobby_state(theirs.options(), {}))
	assert_string_ends_with(
		_choices.summary(), " Round length: 2 minutes. Rounds to win: 2 rounds."
	)


func test_first_to_two_rounds_reaches_the_round_rules_on_every_machine() -> void:
	_enter_room(HOST)
	_pick_mode(&"elimination")
	_pick_label(LobbyChoices.SCORE, "2 rounds")
	_pick_label(LobbyChoices.LENGTH, "1 minute")
	var wire: Variant = JSON.parse_string(JSON.stringify(_session.build_start_message()))
	var read: Dictionary = NetProtocol.new().unpack(HOST, HOST, wire)
	for local_id: int in [HOST, GUEST]:
		var options: MatchOptions = MatchLaunch.options_from(read, local_id, local_id == HOST)
		var config: ModeConfig = _config_for(options)
		assert_eq(config.rounds_to_win, 2, "machine %d plays first to 2 rounds" % local_id)
		assert_eq(config.round_seconds, 60, "machine %d calls a round at a minute" % local_id)
		assert_eq(config.score_to_win, 0, "the score target is not what the number meant")
		assert_eq(config.time_limit_seconds, 0, "nor is the match clock")


func test_a_match_with_nothing_picked_keeps_every_number_the_mode_has() -> void:
	var catalog: GameCatalog = GameCatalog.load_default()
	for mode_key: StringName in MODES:
		var options := MatchOptions.new()
		options.mode_key = mode_key
		var own: ModeConfig = catalog.mode(mode_key)
		var config: ModeConfig = _config_for(options)
		assert_eq(config.score_to_win, own.score_to_win, String(mode_key))
		assert_eq(config.time_limit_seconds, own.time_limit_seconds, String(mode_key))
		assert_eq(config.rounds_to_win, own.rounds_to_win, String(mode_key))
		assert_eq(config.round_seconds, own.round_seconds, String(mode_key))


## The mode's numbers as Match hands them to the rules for these options.
func _config_for(options: MatchOptions) -> ModeConfig:
	var catalog: GameCatalog = GameCatalog.load_default()
	var config: ModeConfig = catalog.mode(options.mode_key).duplicate() as ModeConfig
	Match._take_win_numbers(config, options)
	return config


## Puts this machine in a two-player room and opens a lobby session with its choices.
func _enter_room(local_id: int) -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.local_player_name = "P%d" % local_id
	NetworkManager.host_id = HOST
	NetworkManager.is_host = local_id == HOST
	NetworkManager.players = []
	for id: int in [HOST, GUEST]:
		NetworkManager.players.append({"id": float(id), "name": "P%d" % id, "isHost": id == HOST})
	_session = LobbySession.new()
	add_child_autofree(_session)
	_choices = LobbyChoices.new(_session)


func _pick_mode(mode_key: StringName) -> void:
	var catalog: GameCatalog = _session.catalog
	_choices.pick(LobbyChoices.MODE, catalog.modes.find(catalog.mode(mode_key)))
	assert_eq(_session.room.mode_key, mode_key)


## Picks the choice that reads `label`, the way stepping a row to it would.
func _pick_label(key: StringName, label: String) -> void:
	var index: int = _choices.labels(key).find(label)
	assert_gt(index, -1, "%s offers %s" % [key, label])
	if index >= 0:
		_choices.pick(key, index)


## What the row shows as picked.
func _shown(key: StringName) -> String:
	return _choices.labels(key)[_choices.picked(key)]
