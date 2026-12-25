class_name NetUnpackSetup
extends RefCounted
## Checks the two messages that set a match up: the lobby's state and the start of a match.

const MAX_KEY := 32
const MAX_NAME := 24
const MAX_TEAM_SIZE := 16
const MAX_SCORE := 1000
const MAX_SECONDS := 86400


## From a host on another version only the version is read. Its other fields may have
## changed shape, and the point is to say "different version", not "broken message".
static func lobby_state(reader: NetReader) -> Dictionary:
	var proto: int = reader.whole(NetKeys.PROTO, 0, NetUnpack.MAX_VERSION)
	if proto != NetProtocol.PROTOCOL_VERSION:
		return {"proto": proto, "options": {}, "teams": {}, "versions": {}}
	return {
		"proto": proto,
		"options": options(reader, reader.table(NetKeys.OPTIONS, 16)),
		"teams":
		_id_table(reader, NetKeys.TEAMS, "team", TeamRoster.NO_TEAM, NetProtocol.MAX_TEAMS),
		"versions": _id_table(reader, NetKeys.VERSIONS, "version", 0, NetUnpack.MAX_VERSION),
	}


static func match_start(reader: NetReader) -> Dictionary:
	var proto: int = reader.whole(NetKeys.PROTO, 0, NetUnpack.MAX_VERSION)
	if proto != NetProtocol.PROTOCOL_VERSION:
		return {"proto": proto, "options": {}, "roster": {}, "seed": 0}
	return {
		"proto": proto,
		"options": options(reader, reader.table(NetKeys.OPTIONS, 16)),
		"roster": _roster(reader, reader.table(NetKeys.ROSTER, 2)),
		"seed": reader.whole(NetKeys.SEED, 1, 2147483647),
	}


## The host's picks, under the same names they travel by. Unknown keys are left behind.
static func options(reader: NetReader, packed: Dictionary) -> Dictionary:
	var inner := NetReader.new(packed)
	var result: Dictionary = {
		NetKeys.OPT_MODE: StringName(inner.text(NetKeys.OPT_MODE, MAX_KEY)),
		NetKeys.OPT_MAP: StringName(inner.text(NetKeys.OPT_MAP, MAX_KEY)),
		NetKeys.OPT_BOTS: StringName(inner.text(NetKeys.OPT_BOTS, MAX_KEY)),
		NetKeys.OPT_SIZE: inner.whole(NetKeys.OPT_SIZE, 0, MAX_TEAM_SIZE),
		NetKeys.OPT_SCORE: inner.whole(NetKeys.OPT_SCORE, 0, MAX_SCORE),
		NetKeys.OPT_TIME: inner.whole(NetKeys.OPT_TIME, -1, MAX_SECONDS),
		# Left out means "somewhere new", the way every match is played unless a host says
		# otherwise. 1 is "at your base", and there is no third way.
		NetKeys.OPT_TAGGED:
		inner.whole_from(packed.get(NetKeys.OPT_TAGGED, 0), NetKeys.OPT_TAGGED, 0, 1),
	}
	if not inner.ok:
		reader.fail("options: " + inner.problem)
	return result


## A table of player id to a whole number: the team picks, or the versions.
static func _id_table(
	reader: NetReader, key: String, what: String, low: int, high: int
) -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	var packed: Dictionary = reader.table(key, NetProtocol.MAX_BODIES)
	for entry: Variant in packed:
		var id: int = NetUnpack.key_id(reader, entry)
		result[id] = reader.whole_from(packed[entry], what, low, high)
	return result


## Rebuilds a TeamRoster.to_dict() from only the parts that check out.
static func _roster(reader: NetReader, packed: Dictionary) -> Dictionary:
	var inner := NetReader.new(packed)
	var teams: Dictionary = {}
	var team_table: Dictionary = inner.table(NetKeys.TEAMS, NetProtocol.MAX_TEAMS)
	for key: Variant in team_table:
		var team_id: int = NetUnpack.key_id(reader, key)
		if not team_table[key] is Dictionary:
			reader.fail("a team is not a table")
			continue
		var team := NetReader.new(team_table[key])
		var color: String = team.text(NetKeys.COLOR, 9)
		if not Color.html_is_valid(color):
			team.fail("a team colour is not a colour")
		teams[str(team_id)] = {
			NetKeys.NAME: team.text(NetKeys.NAME, MAX_NAME), NetKeys.COLOR: color
		}
		if not team.ok:
			reader.fail("team: " + team.problem)
	var members: Dictionary = _members(reader, inner, teams)
	if not inner.ok:
		reader.fail("roster: " + inner.problem)
	if reader.ok and (teams.is_empty() or members.is_empty()):
		reader.fail("roster has no teams or no members")
	return {NetKeys.TEAMS: teams, NetKeys.MEMBERS: members}


static func _members(reader: NetReader, inner: NetReader, teams: Dictionary) -> Dictionary:
	var members: Dictionary = {}
	var member_table: Dictionary = inner.table(NetKeys.MEMBERS, NetProtocol.MAX_BODIES)
	for key: Variant in member_table:
		var id: int = NetUnpack.key_id(reader, key)
		if not member_table[key] is Dictionary:
			reader.fail("a roster member is not a table")
			continue
		var member := NetReader.new(member_table[key])
		var team_id: int = member.whole(NetKeys.TEAM, 0, NetReader.MAX_ID)
		if not teams.has(str(team_id)):
			member.fail("a roster member is on a team that does not exist")
		var is_bot: bool = member.flag(NetKeys.BOT)
		if not is_bot and id >= TeamRoster.FIRST_BOT_ID:
			member.fail("a player has an id from the range kept for bots")
		members[str(id)] = {
			NetKeys.TEAM: team_id,
			NetKeys.BOT: is_bot,
			NetKeys.NAME: member.text(NetKeys.NAME, MAX_NAME),
		}
		if not member.ok:
			reader.fail("roster: " + member.problem)
	return members
