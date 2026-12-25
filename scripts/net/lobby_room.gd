class_name LobbyRoom
extends RefCounted
## What a room has settled before a match starts: who is on which team and the host's choices.

const TEAM_COUNT := 2
const MIN_TEAM_SIZE := 1
const MAX_TEAM_SIZE := 5

var mode_key: StringName = &"tdm"
var map_key: StringName = &""
var bot_profile_key: StringName = &"normal"
var team_size: int = 3
## 0 keeps the mode's own target score.
var score_to_win: int = 0
## Negative keeps the mode's own clock.
var time_limit_seconds: int = -1
## Where a tagged body comes back, for every machine in the match.
var when_tagged: MatchOptions.WhenTagged = MatchOptions.WhenTagged.SOMEWHERE_NEW
## Player id to the team they picked. Somebody who hasn't picked isn't in here.
var picks: Dictionary[int, int] = {}
## Player id to the protocol version they said hello with.
var versions: Dictionary[int, int] = {}


## The host's choices as the table that goes into lobby_state and match_start.
func options() -> Dictionary:
	return {
		NetKeys.OPT_MODE: String(mode_key),
		NetKeys.OPT_MAP: String(map_key),
		NetKeys.OPT_BOTS: String(bot_profile_key),
		NetKeys.OPT_SIZE: team_size,
		NetKeys.OPT_SCORE: score_to_win,
		NetKeys.OPT_TIME: time_limit_seconds,
		NetKeys.OPT_TAGGED: tagged_number(when_tagged),
	}


## Takes options and picks as they come out of NetProtocol.unpack.
func apply(new_options: Dictionary, new_picks: Dictionary[int, int]) -> void:
	mode_key = new_options[NetKeys.OPT_MODE]
	map_key = new_options[NetKeys.OPT_MAP]
	bot_profile_key = new_options[NetKeys.OPT_BOTS]
	team_size = new_options[NetKeys.OPT_SIZE]
	score_to_win = new_options[NetKeys.OPT_SCORE]
	time_limit_seconds = new_options[NetKeys.OPT_TIME]
	when_tagged = tagged_from(new_options.get(NetKeys.OPT_TAGGED, 0))
	picks = new_picks.duplicate()


## A guest takes the host's list of who said hello with which version. A guest only ever
## hears the hellos sent after it joined, so without this everyone who was there first
## would look as if they had never spoken. Its own entry is its own to keep.
func take_versions(from_host: Dictionary[int, int], local_id: int) -> void:
	var own: int = versions.get(local_id, NetProtocol.PROTOCOL_VERSION)
	versions = from_host.duplicate()
	versions[local_id] = own


## Swaps anything the catalog doesn't have for something it does.
func make_valid(catalog: GameCatalog) -> void:
	mode_key = catalog.mode(mode_key).key
	bot_profile_key = catalog.bot_profile(bot_profile_key).key
	var choices: Array[MapInfo] = maps(catalog)
	var found: bool = false
	for info: MapInfo in choices:
		found = found or info.key == map_key
	if not found and not choices.is_empty():
		map_key = choices[0].key
	team_size = clampi(team_size, MIN_TEAM_SIZE, max_team_size(catalog))


## Maps marked for the chosen mode, or every map if none is marked.
func maps(catalog: GameCatalog) -> Array[MapInfo]:
	var marked: Array[MapInfo] = catalog.maps_for_mode(mode_key)
	return marked if not marked.is_empty() else catalog.maps


func max_team_size(catalog: GameCatalog) -> int:
	var info: MapInfo = catalog.map(map_key)
	if info == null:
		return MAX_TEAM_SIZE
	return clampi(info.max_team_size, MIN_TEAM_SIZE, MAX_TEAM_SIZE)


func is_team_mode(catalog: GameCatalog) -> bool:
	return catalog.mode(mode_key).is_team_mode()


## team_id of TeamRoster.NO_TEAM takes the pick back.
func pick(player_id: int, team_id: int) -> void:
	if team_id < 0 or team_id >= TEAM_COUNT:
		picks.erase(player_id)
	else:
		picks[player_id] = team_id


func team_of(player_id: int) -> int:
	return picks.get(player_id, TeamRoster.NO_TEAM)


## The players on one team, lowest id first. Pass TeamRoster.NO_TEAM for the undecided.
func members(team_id: int, player_ids: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for id: int in player_ids:
		if team_of(id) == team_id:
			result.append(id)
	result.sort()
	return result


## Forgets everyone who is no longer in the room.
func keep_only(player_ids: Array[int]) -> void:
	for id: int in picks.keys():
		if not player_ids.has(id):
			picks.erase(id)
	for id: int in versions.keys():
		if not player_ids.has(id):
			versions.erase(id)


## True if this player said hello with the same protocol version as this machine. An id
## in the range kept for bots can never play: the roster would take it for a bot.
func is_compatible(player_id: int) -> bool:
	if player_id >= TeamRoster.FIRST_BOT_ID:
		return false
	return versions.get(player_id, -1) == NetProtocol.PROTOCOL_VERSION


## Deals everyone out again at random, alternating sides.
func shuffle(player_ids: Array[int], rng: RandomNumberGenerator) -> void:
	var order: Array[int] = player_ids.duplicate()
	order.sort()
	for index: int in range(order.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var held: int = order[index]
		order[index] = order[other]
		order[other] = held
	var first: int = rng.randi_range(0, TEAM_COUNT - 1)
	picks.clear()
	for index: int in order.size():
		picks[order[index]] = (first + index) % TEAM_COUNT


## Places the undecided on the smaller side, then moves the newest players across
## until the sides are within one of each other.
func auto_balance(player_ids: Array[int]) -> void:
	for id: int in members(TeamRoster.NO_TEAM, player_ids):
		picks[id] = _smaller_team(player_ids)
	while true:
		var red: Array[int] = members(0, player_ids)
		var blue: Array[int] = members(1, player_ids)
		if absi(red.size() - blue.size()) <= 1:
			return
		var from_team: int = 0 if red.size() > blue.size() else 1
		var crowded: Array[int] = red if from_team == 0 else blue
		picks[crowded[crowded.size() - 1]] = 1 - from_team


## Makes the picks startable: the team size grows to hold everyone, the undecided are
## placed, and a side with more people than the team size sends its newest across.
func fit(player_ids: Array[int]) -> void:
	@warning_ignore("integer_division")
	var needed: int = (player_ids.size() + 1) / 2
	team_size = clampi(maxi(team_size, needed), MIN_TEAM_SIZE, MAX_TEAM_SIZE)
	for id: int in members(TeamRoster.NO_TEAM, player_ids):
		picks[id] = _smaller_team(player_ids)
	for team_id: int in TEAM_COUNT:
		var side: Array[int] = members(team_id, player_ids)
		while side.size() > team_size:
			picks[side.pop_back()] = 1 - team_id


## What RosterBuilder wants: id to {name, team}. names maps a player id to their name.
func humans(names: Dictionary[int, String], team_mode: bool) -> Dictionary[int, Dictionary]:
	var result: Dictionary[int, Dictionary] = {}
	for id: int in names:
		var team_id: int = team_of(id) if team_mode else TeamRoster.NO_TEAM
		result[id] = {"name": names[id], "team": team_id}
	return result


## Everything, for keeping across the match while the lobby scene is gone.
func to_memory() -> Dictionary:
	return {"options": options(), "picks": picks.duplicate(), "versions": versions.duplicate()}


func from_memory(memory: Dictionary) -> void:
	if memory.is_empty():
		return
	var kept: Dictionary = memory.get("options", {})
	mode_key = StringName(str(kept.get(NetKeys.OPT_MODE, mode_key)))
	map_key = StringName(str(kept.get(NetKeys.OPT_MAP, map_key)))
	bot_profile_key = StringName(str(kept.get(NetKeys.OPT_BOTS, bot_profile_key)))
	team_size = int(kept.get(NetKeys.OPT_SIZE, team_size))
	score_to_win = int(kept.get(NetKeys.OPT_SCORE, score_to_win))
	time_limit_seconds = int(kept.get(NetKeys.OPT_TIME, time_limit_seconds))
	when_tagged = tagged_from(int(kept.get(NetKeys.OPT_TAGGED, tagged_number(when_tagged))))
	picks.assign(memory.get("picks", {}))
	versions.assign(memory.get("versions", {}))


## The choice a number off the wire stands for: 1 is coming back at your base, anything
## else is coming back somewhere new.
static func tagged_from(number: int) -> MatchOptions.WhenTagged:
	if number == 1:
		return MatchOptions.WhenTagged.AT_BASE
	return MatchOptions.WhenTagged.SOMEWHERE_NEW


## The number a choice goes on the wire as.
static func tagged_number(choice: MatchOptions.WhenTagged) -> int:
	return 1 if choice == MatchOptions.WhenTagged.AT_BASE else 0


func _smaller_team(player_ids: Array[int]) -> int:
	return 0 if members(0, player_ids).size() <= members(1, player_ids).size() else 1
