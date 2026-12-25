extends GutTest
## RosterBuilder: places humans, then fills the gaps with bots.

const RED := 0
const BLUE := 1
const UNDECIDED := TeamRoster.NO_TEAM

var _config: ModeConfig
var _team_defs: Array[TeamDef]


func before_each() -> void:
	_config = ModeConfig.new()
	_config.kind = ModeConfig.Kind.TEAM_DEATHMATCH
	_config.team_count = 2
	_config.team_size = 5
	_team_defs = [_team_def("Red", Color.RED), _team_def("Blue", Color.BLUE)]


func test_team_mode_fills_both_sides_with_bots() -> void:
	var roster: TeamRoster = _build({}, true)
	assert_eq(roster.members(RED).size(), 5)
	assert_eq(roster.members(BLUE).size(), 5)
	for id: int in roster.all_members():
		assert_true(roster.is_bot(id), "id %d should be a bot" % id)


func test_bot_ids_count_up_from_one_hundred() -> void:
	var roster: TeamRoster = _build({}, true)
	var expected: Array[int] = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109]
	assert_eq(roster.all_members(), expected)


func test_teams_take_their_name_and_color_from_the_team_defs() -> void:
	var roster: TeamRoster = _build({}, true)
	assert_eq(roster.team_name(RED), "Red")
	assert_eq(roster.team_name(BLUE), "Blue")
	assert_eq(roster.team_color(BLUE), Color.BLUE)


func test_team_size_is_honoured() -> void:
	_config.team_size = 3
	var roster: TeamRoster = _build({}, true)
	assert_eq(roster.members(RED).size(), 3)
	assert_eq(roster.members(BLUE).size(), 3)


func test_a_human_gets_the_team_they_chose() -> void:
	var roster: TeamRoster = _build({1: _human("Ana", BLUE)}, true)
	assert_eq(roster.team_of(1), BLUE)
	assert_false(roster.is_bot(1))
	assert_eq(roster.name_of(1), "Ana")


func test_bots_fill_around_a_human() -> void:
	var roster: TeamRoster = _build({1: _human("Ana", BLUE)}, true)
	assert_eq(roster.members(RED).size(), 5)
	assert_eq(roster.members(BLUE).size(), 5)
	assert_eq(_bot_count(roster), 9)


func test_undecided_humans_are_split_evenly() -> void:
	var humans: Dictionary[int, Dictionary] = {
		1: _human("A", UNDECIDED),
		2: _human("B", UNDECIDED),
		3: _human("C", UNDECIDED),
		4: _human("D", UNDECIDED),
	}
	var roster: TeamRoster = _build(humans, false)
	assert_eq(roster.members(RED).size(), 2)
	assert_eq(roster.members(BLUE).size(), 2)


func test_undecided_humans_balance_around_the_decided_ones() -> void:
	var humans: Dictionary[int, Dictionary] = {
		1: _human("A", BLUE),
		2: _human("B", BLUE),
		3: _human("C", UNDECIDED),
		4: _human("D", UNDECIDED),
	}
	var roster: TeamRoster = _build(humans, false)
	assert_eq(roster.team_of(1), BLUE)
	assert_eq(roster.team_of(2), BLUE)
	assert_eq(roster.team_of(3), RED)
	assert_eq(roster.team_of(4), RED)


func test_an_odd_human_out_leaves_sides_within_one() -> void:
	var humans: Dictionary[int, Dictionary] = {
		1: _human("A", UNDECIDED),
		2: _human("B", UNDECIDED),
		3: _human("C", UNDECIDED),
	}
	var roster: TeamRoster = _build(humans, false)
	var gap: int = absi(roster.members(RED).size() - roster.members(BLUE).size())
	assert_eq(gap, 1)
	assert_eq(roster.all_members().size(), 3)


func test_a_team_that_does_not_exist_counts_as_undecided() -> void:
	var roster: TeamRoster = _build({1: _human("Ana", 7)}, false)
	assert_true(roster.has_member(1))
	assert_between(roster.team_of(1), RED, BLUE)


func test_a_human_with_no_details_is_called_player() -> void:
	var roster: TeamRoster = _build({1: {}}, false)
	assert_true(roster.has_member(1))
	assert_eq(roster.name_of(1), "Player")


func test_no_bot_fill_leaves_gaps_in_team_mode() -> void:
	var roster: TeamRoster = _build({1: _human("Ana", RED)}, false)
	var expected: Array[int] = [1]
	assert_eq(roster.all_members(), expected)
	assert_eq(roster.team_ids().size(), 2, "both teams still exist")
	assert_eq(roster.members(BLUE).size(), 0)


func test_free_for_all_makes_every_combatant_its_own_team() -> void:
	_config.kind = ModeConfig.Kind.FREE_FOR_ALL
	_config.team_size = 3
	var humans: Dictionary[int, Dictionary] = {1: _human("A", RED), 2: _human("B", RED)}
	var roster: TeamRoster = _build(humans, true)
	var everyone: Array[int] = roster.all_members()
	assert_eq(everyone.size(), 6, "free-for-all fills to twice the team size")
	assert_eq(roster.team_ids().size(), everyone.size())
	for id: int in everyone:
		assert_eq(roster.team_of(id), id, "the team id is the combatant's own id")
		var only_me: Array[int] = [id]
		assert_eq(roster.members(id), only_me)


func test_free_for_all_everyone_is_an_enemy() -> void:
	_config.kind = ModeConfig.Kind.FREE_FOR_ALL
	_config.team_size = 2
	var roster: TeamRoster = _build({1: _human("A", RED)}, true)
	var everyone: Array[int] = roster.all_members()
	for a: int in everyone:
		for b: int in everyone:
			assert_eq(roster.are_enemies(a, b), a != b, "%d against %d" % [a, b])


func test_free_for_all_bots_start_at_one_hundred() -> void:
	_config.kind = ModeConfig.Kind.FREE_FOR_ALL
	_config.team_size = 2
	var roster: TeamRoster = _build({1: _human("A", RED)}, true)
	var expected: Array[int] = [1, 100, 101, 102]
	assert_eq(roster.all_members(), expected)
	assert_false(roster.is_bot(1))
	assert_true(roster.is_bot(100))


func test_free_for_all_without_bot_fill_is_humans_only() -> void:
	_config.kind = ModeConfig.Kind.FREE_FOR_ALL
	var humans: Dictionary[int, Dictionary] = {4: _human("A", RED), 9: _human("B", RED)}
	var roster: TeamRoster = _build(humans, false)
	var expected: Array[int] = [4, 9]
	assert_eq(roster.all_members(), expected)
	assert_true(roster.are_enemies(4, 9))


func test_bot_names_loop_round_the_list() -> void:
	var first: String = RosterBuilder.bot_name(TeamRoster.FIRST_BOT_ID)
	var count: int = RosterBuilder.BOT_NAMES.size()
	assert_eq(first, RosterBuilder.BOT_NAMES[0])
	assert_eq(RosterBuilder.bot_name(TeamRoster.FIRST_BOT_ID + count), first)
	assert_ne(RosterBuilder.bot_name(TeamRoster.FIRST_BOT_ID + 1), first)


func _build(humans: Dictionary[int, Dictionary], fill_bots: bool) -> TeamRoster:
	return RosterBuilder.build(_config, _team_defs, humans, fill_bots)


func _human(display_name: String, team_id: int) -> Dictionary:
	return {"name": display_name, "team": team_id}


func _team_def(display_name: String, color: Color) -> TeamDef:
	var def := TeamDef.new()
	def.display_name = display_name
	def.color = color
	return def


func _bot_count(roster: TeamRoster) -> int:
	var count: int = 0
	for id: int in roster.all_members():
		if roster.is_bot(id):
			count += 1
	return count
