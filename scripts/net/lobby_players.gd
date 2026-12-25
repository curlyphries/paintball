class_name LobbyPlayers
extends RefCounted
## Reads the relay's list of who is in the room into the shape the lobby works with.


## The id of everyone the relay lists.
static func ids() -> Array[int]:
	var result: Array[int] = []
	for entry: Variant in NetworkManager.players:
		if entry is Dictionary:
			result.append(int((entry as Dictionary).get(NetworkManager.PLAYER_ID, 0)))
	return result


## Everyone the relay lists, lowest id first: {id, name, is_host, team, compatible}.
## compatible means "can be put in a match": on this version, and with an id below the
## range kept for bots.
static func listing(room: LobbyRoom) -> Array[Dictionary]:
	var local_id: int = NetworkManager.local_player_id
	var result: Array[Dictionary] = []
	for entry: Variant in NetworkManager.players:
		if not entry is Dictionary:
			continue
		var listed: Dictionary = entry
		var id: int = int(listed.get(NetworkManager.PLAYER_ID, 0))
		var fits: bool = id < TeamRoster.FIRST_BOT_ID
		var player: Dictionary = {
			"id": id,
			"name": str(listed.get(NetworkManager.FIELD_NAME, "Player")),
			"is_host": id == NetworkManager.host_id,
			"team": room.team_of(id),
			"compatible": fits and (id == local_id or room.is_compatible(id)),
		}
		result.append(player)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	return result


## The name somebody typed, or fallback for a box with nothing in it.
static func typed_name(typed: String, fallback: String) -> String:
	var trimmed: String = typed.strip_edges()
	return trimmed if trimmed != "" else fallback


static func name_of(player_id: int) -> String:
	for entry: Variant in NetworkManager.players:
		if entry is Dictionary:
			var listed: Dictionary = entry
			if int(listed.get(NetworkManager.PLAYER_ID, 0)) == player_id:
				return str(listed.get(NetworkManager.FIELD_NAME, "Somebody"))
	return "Somebody"
