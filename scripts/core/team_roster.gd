class_name TeamRoster
extends RefCounted
## Who is on which team. Pure data: no nodes, safe to unit test.

const NO_TEAM := -1
## Bot ids start here so they never collide with relay-assigned player ids.
const FIRST_BOT_ID := 100

var _teams: Dictionary[int, Dictionary] = {}
var _members: Dictionary[int, Dictionary] = {}


func add_team(team_id: int, display_name: String, color: Color) -> void:
	_teams[team_id] = {"name": display_name, "color": color}


func add_member(id: int, team_id: int, is_bot: bool, display_name: String) -> void:
	assert(_teams.has(team_id), "add_team(%d) before adding members to it" % team_id)
	_members[id] = {"team": team_id, "bot": is_bot, "name": display_name}


func has_member(id: int) -> bool:
	return _members.has(id)


func team_of(id: int) -> int:
	if not _members.has(id):
		return NO_TEAM
	return _members[id]["team"]


func name_of(id: int) -> String:
	if not _members.has(id):
		return "Unknown"
	return _members[id]["name"]


func is_bot(id: int) -> bool:
	return _members.has(id) and _members[id]["bot"]


func set_bot(id: int, is_bot_now: bool) -> void:
	if _members.has(id):
		_members[id]["bot"] = is_bot_now


func team_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_teams.keys())
	ids.sort()
	return ids


func team_name(team_id: int) -> String:
	if not _teams.has(team_id):
		return "No team"
	return _teams[team_id]["name"]


func team_color(team_id: int) -> Color:
	if not _teams.has(team_id):
		return Color.WHITE
	return _teams[team_id]["color"]


func members(team_id: int) -> Array[int]:
	var ids: Array[int] = []
	for id: int in _members:
		if _members[id]["team"] == team_id:
			ids.append(id)
	ids.sort()
	return ids


func all_members() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_members.keys())
	ids.sort()
	return ids


func are_enemies(a_id: int, b_id: int) -> bool:
	if a_id == b_id:
		return false
	var a_team: int = team_of(a_id)
	var b_team: int = team_of(b_id)
	if a_team == NO_TEAM or b_team == NO_TEAM:
		return false
	return a_team != b_team


func are_teammates(a_id: int, b_id: int) -> bool:
	return a_id != b_id and team_of(a_id) != NO_TEAM and team_of(a_id) == team_of(b_id)


## Plain dictionary for sending over the network or saving. Colours go out as "#rrggbb" text
## and ids as text keys, so it survives being turned into JSON and back.
func to_dict() -> Dictionary:
	var teams: Dictionary = {}
	for team_id: int in _teams:
		var color: Color = _teams[team_id]["color"]
		teams[str(team_id)] = {"name": _teams[team_id]["name"], "color": "#" + color.to_html(false)}
	var members_out: Dictionary = {}
	for id: int in _members:
		members_out[str(id)] = _members[id].duplicate()
	return {"teams": teams, "members": members_out}


static func from_dict(data: Dictionary) -> TeamRoster:
	var roster := TeamRoster.new()
	var teams: Dictionary = data.get("teams", {})
	for team_key: Variant in teams:
		var team: Dictionary = teams[team_key]
		roster.add_team(
			int(str(team_key)), str(team.get("name", "")), _read_color(team.get("color"))
		)
	var members_data: Dictionary = data.get("members", {})
	for member_key: Variant in members_data:
		var member: Dictionary = members_data[member_key]
		var team_id: int = int(member.get("team", NO_TEAM))
		if roster._teams.has(team_id):
			roster.add_member(
				int(str(member_key)),
				team_id,
				bool(member.get("bot", false)),
				str(member.get("name", ""))
			)
	return roster


static func _read_color(value: Variant) -> Color:
	if value is Color:
		return value
	if value is String and Color.html_is_valid(value):
		return Color.html(value)
	return Color.WHITE
