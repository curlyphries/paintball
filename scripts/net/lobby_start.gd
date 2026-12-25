class_name LobbyStart
extends RefCounted
## Builds the match_start message from what the room has settled, and checks it the way
## every machine will before anybody is told.


## The match_start for the room as it stands. players is LobbySession.players(): everyone
## on this version is placed on a side, the gaps are filled with bots. Players on another
## version sit out. seed_value of 0 picks a seed with rng.
static func build(
	room: LobbyRoom,
	catalog: GameCatalog,
	players: Array[Dictionary],
	seed_value: int,
	rng: RandomNumberGenerator
) -> Dictionary:
	var names: Dictionary[int, String] = {}
	for player: Dictionary in players:
		if player["compatible"]:
			names[player["id"]] = player["name"]
	var team_mode: bool = room.is_team_mode(catalog)
	if team_mode:
		var playing: Array[int] = []
		playing.assign(names.keys())
		room.fit(playing)
	var config: ModeConfig = catalog.mode(room.mode_key).duplicate() as ModeConfig
	config.team_size = room.team_size
	var roster: TeamRoster = RosterBuilder.build(
		config, catalog.teams, room.humans(names, team_mode), true
	)
	var chosen: int = seed_value if seed_value != 0 else rng.randi_range(1, 2147483646)
	return NetProtocol.match_start(room.options(), roster.to_dict(), chosen)


## The message as the host itself will read it, or {} if it would not load here: a start
## that fails on the host must never reach the guests.
static func checked(
	protocol: NetProtocol, message: Dictionary, local_id: int, catalog: GameCatalog
) -> Dictionary:
	var read: Dictionary = protocol.unpack(local_id, local_id, message)
	if read.is_empty() or MatchLaunch.problem_with(read, local_id) != "":
		return {}
	if not MatchLaunch.knows(catalog, read["options"]):
		return {}
	return read
