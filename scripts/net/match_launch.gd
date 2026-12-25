class_name MatchLaunch
extends RefCounted
## Turns the host's match_start message into the options for an online match and loads it.

const MATCH_SCENE := "res://scenes/match.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const WRONG_VERSION := (
	"This room is running a different version of the game. "
	+ "Refresh the page, or download the newest one."
)
const NOT_IN_MATCH := "The host started without you. You will be in the next match."
const CARRIED_ON := "The match carried on without you. You can rejoin when it ends."
## Kept in NetworkManager.room_memory: the seed of the last match this machine finished
## or left, so the same match is never loaded twice.
const FINISHED_KEY := "finished_seed"
## Kept in NetworkManager.room_memory: true when this machine walked out of a match that
## the others were still playing, so its lobby knows the room is busy.
const LEFT_LIVE_KEY := "left_live_match"
## Kept in NetworkManager.room_memory: one line for the lobby to show when it opens.
const NOTICE_KEY := "lobby_notice"


## Why this machine can't play the match in `message`, or "" if it can.
static func problem_with(message: Dictionary, local_id: int) -> String:
	var proto: int = message["proto"]
	if proto != NetProtocol.PROTOCOL_VERSION:
		return WRONG_VERSION
	var roster: Dictionary = message["roster"]
	var members: Dictionary = roster.get(NetKeys.MEMBERS, {})
	if not members.has(str(local_id)):
		return NOT_IN_MATCH
	return ""


## True if this build has the mode, the map and the bot difficulty the host picked. Two
## builds can share a protocol version and still not share a map, and the catalog hands
## back its first map for a key it doesn't know: two machines, one match, two maps.
static func knows(catalog: GameCatalog, picked: Dictionary) -> bool:
	return (
		catalog.has_mode(picked.get(NetKeys.OPT_MODE, &""))
		and catalog.has_map(picked.get(NetKeys.OPT_MAP, &""))
		and catalog.has_bot_profile(picked.get(NetKeys.OPT_BOTS, &""))
	)


## The same options on every machine, apart from who "you" are.
static func options_from(message: Dictionary, local_id: int, is_host: bool) -> MatchOptions:
	var picked: Dictionary = message["options"]
	var options := MatchOptions.new()
	options.mode_key = picked[NetKeys.OPT_MODE]
	options.map_key = picked[NetKeys.OPT_MAP]
	options.bot_profile_key = picked[NetKeys.OPT_BOTS]
	options.team_size = picked[NetKeys.OPT_SIZE]
	options.score_to_win = picked[NetKeys.OPT_SCORE]
	options.time_limit_seconds = picked[NetKeys.OPT_TIME]
	options.seed_value = message["seed"]
	options.fill_bots = true
	# The host's choice, the same on every machine.
	options.when_tagged = LobbyRoom.tagged_from(picked.get(NetKeys.OPT_TAGGED, 0))
	options.networked = true
	options.marker_key = GameSettings.marker_key
	options.remember_marker = true
	options.roster_data = message["roster"]
	options.local_id = local_id
	options.is_host = is_host
	# A rematch goes back to the room, not the main menu.
	options.return_scene = LOBBY_SCENE
	return options


## The match_start these options came from, for a machine that missed it the first time.
static func message_for(options: MatchOptions) -> Dictionary:
	var picked: Dictionary = {
		NetKeys.OPT_MODE: String(options.mode_key),
		NetKeys.OPT_MAP: String(options.map_key),
		NetKeys.OPT_BOTS: String(options.bot_profile_key),
		NetKeys.OPT_SIZE: options.team_size,
		NetKeys.OPT_SCORE: options.score_to_win,
		NetKeys.OPT_TIME: options.time_limit_seconds,
		NetKeys.OPT_TAGGED: LobbyRoom.tagged_number(options.when_tagged),
	}
	return NetProtocol.match_start(picked, options.roster_data, options.seed_value)


## Loads the match on this machine. Returns the reason it didn't, or "" when it did.
static func launch(tree: SceneTree, message: Dictionary) -> String:
	var local_id: int = NetworkManager.local_player_id
	var problem: String = problem_with(message, local_id)
	if problem == "" and not knows(GameCatalog.load_default(), message["options"]):
		problem = WRONG_VERSION
	if problem != "":
		return problem
	GameSettings.next_match = options_from(message, local_id, NetworkManager.is_host)
	tree.paused = false
	tree.change_scene_to_file(MATCH_SCENE)
	return ""


## True if this machine already played (or walked out of) the match these options describe.
static func already_played(options: MatchOptions) -> bool:
	return finished_seed() == options.seed_value


## The seed of the last match this machine finished or left, or 0.
static func finished_seed() -> int:
	return int(NetworkManager.room_memory.get(FINISHED_KEY, 0))


static func mark_played(options: MatchOptions) -> void:
	NetworkManager.room_memory[FINISHED_KEY] = options.seed_value
