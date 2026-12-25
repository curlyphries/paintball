extends GutTest
## TeamRoster: who is on which team, and who counts as an enemy.

const RED := 0
const BLUE := 1

var _roster: TeamRoster


func before_each() -> void:
	_roster = TeamRoster.new()
	_roster.add_team(RED, "Red", Color.RED)
	_roster.add_team(BLUE, "Blue", Color.BLUE)
	_roster.add_member(1, RED, false, "Ana")
	_roster.add_member(2, RED, true, "Splat")
	_roster.add_member(3, BLUE, false, "Ben")


func test_team_ids_are_listed_in_order() -> void:
	var roster := TeamRoster.new()
	roster.add_team(5, "Five", Color.WHITE)
	roster.add_team(2, "Two", Color.WHITE)
	var expected: Array[int] = [2, 5]
	assert_eq(roster.team_ids(), expected)


func test_team_name_and_color_are_kept() -> void:
	assert_eq(_roster.team_name(RED), "Red")
	assert_eq(_roster.team_color(BLUE), Color.BLUE)


func test_members_lists_one_team_in_id_order() -> void:
	_roster.add_member(0, RED, true, "Early")
	var expected: Array[int] = [0, 1, 2]
	assert_eq(_roster.members(RED), expected)


func test_all_members_lists_everyone_in_id_order() -> void:
	var expected: Array[int] = [1, 2, 3]
	assert_eq(_roster.all_members(), expected)


func test_member_details_are_kept() -> void:
	assert_true(_roster.has_member(1))
	assert_eq(_roster.team_of(1), RED)
	assert_eq(_roster.team_of(3), BLUE)
	assert_eq(_roster.name_of(1), "Ana")
	assert_false(_roster.is_bot(1))
	assert_true(_roster.is_bot(2))


func test_set_bot_switches_who_drives_a_member() -> void:
	_roster.set_bot(1, true)
	assert_true(_roster.is_bot(1))
	_roster.set_bot(1, false)
	assert_false(_roster.is_bot(1))


func test_adding_a_member_again_moves_them() -> void:
	_roster.add_member(1, BLUE, false, "Ana")
	assert_eq(_roster.team_of(1), BLUE)
	assert_eq(_roster.all_members().size(), 3)


func test_opposite_teams_are_enemies() -> void:
	assert_true(_roster.are_enemies(1, 3))
	assert_true(_roster.are_enemies(3, 1))
	assert_false(_roster.are_teammates(1, 3))


func test_same_team_are_teammates_not_enemies() -> void:
	assert_true(_roster.are_teammates(1, 2))
	assert_true(_roster.are_teammates(2, 1))
	assert_false(_roster.are_enemies(1, 2))


func test_nobody_is_their_own_enemy_or_teammate() -> void:
	assert_false(_roster.are_enemies(1, 1))
	assert_false(_roster.are_teammates(1, 1))


func test_unknown_member_has_no_team_and_safe_defaults() -> void:
	assert_false(_roster.has_member(99))
	assert_eq(_roster.team_of(99), TeamRoster.NO_TEAM)
	assert_eq(_roster.name_of(99), "Unknown")
	assert_false(_roster.is_bot(99))


func test_unknown_member_is_neither_enemy_nor_teammate() -> void:
	assert_false(_roster.are_enemies(1, 99))
	assert_false(_roster.are_enemies(99, 1))
	assert_false(_roster.are_teammates(1, 99))
	assert_false(_roster.are_enemies(98, 99), "two strangers are not enemies")
	assert_false(_roster.are_teammates(98, 99), "two strangers are not teammates")


func test_unknown_team_has_safe_defaults() -> void:
	assert_eq(_roster.team_name(7), "No team")
	assert_eq(_roster.team_color(7), Color.WHITE)
	assert_eq(_roster.members(7).size(), 0)


func test_set_bot_on_unknown_member_does_nothing() -> void:
	_roster.set_bot(99, true)
	assert_false(_roster.has_member(99))


func test_bot_ids_start_at_one_hundred() -> void:
	assert_eq(TeamRoster.FIRST_BOT_ID, 100)


func test_to_dict_from_dict_round_trip() -> void:
	var copy: TeamRoster = TeamRoster.from_dict(_roster.to_dict())
	assert_eq(copy.team_ids(), _roster.team_ids())
	assert_eq(copy.all_members(), _roster.all_members())
	for team_id: int in _roster.team_ids():
		assert_eq(copy.team_name(team_id), _roster.team_name(team_id))
		assert_eq(copy.team_color(team_id), _roster.team_color(team_id))
		assert_eq(copy.members(team_id), _roster.members(team_id))
	for id: int in _roster.all_members():
		assert_eq(copy.team_of(id), _roster.team_of(id))
		assert_eq(copy.name_of(id), _roster.name_of(id))
		assert_eq(copy.is_bot(id), _roster.is_bot(id))


func test_to_dict_is_a_copy() -> void:
	var data: Dictionary = _roster.to_dict()
	var members: Dictionary = data["members"]
	members.clear()
	assert_eq(_roster.all_members().size(), 3, "clearing the dictionary must not empty the roster")


func test_from_dict_accepts_text_keys() -> void:
	var data: Dictionary = {
		"teams": {"0": {"name": "Red", "color": Color.RED}},
		"members": {"12": {"team": 0, "bot": true, "name": "Pod"}},
	}
	var roster: TeamRoster = TeamRoster.from_dict(data)
	assert_eq(roster.team_of(12), 0)
	assert_true(roster.is_bot(12))
	assert_eq(roster.name_of(12), "Pod")


func test_from_dict_drops_a_member_whose_team_is_missing() -> void:
	var data: Dictionary = {
		"teams": {0: {"name": "Red", "color": Color.RED}},
		"members":
		{
			1: {"team": 0, "bot": false, "name": "Ana"},
			2: {"team": 5, "bot": false, "name": "Lost"},
		},
	}
	var roster: TeamRoster = TeamRoster.from_dict(data)
	assert_true(roster.has_member(1))
	assert_false(roster.has_member(2))


func test_from_dict_of_nothing_is_an_empty_roster() -> void:
	var roster: TeamRoster = TeamRoster.from_dict({})
	assert_eq(roster.team_ids().size(), 0)
	assert_eq(roster.all_members().size(), 0)
