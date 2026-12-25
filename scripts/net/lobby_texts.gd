class_name LobbyTexts
extends RefCounted
## The lines the room screen shows about the people in the room and about the room itself.

const HOST_WELCOME := "Your room is open. Send your friends the code, then start when they're in."
const GUEST_WELCOME := "You're in. The host starts the match."
const ROOM_CLOSED := "The room was closed because nobody had used it for a long time."
const LOST := "The connection to the game server was lost."
const NO_ANSWER := "The server didn't answer. Try again."
const NOT_REACHED := "Could not reach the game server. Check your connection and try again."
## A downloaded game looks on its own computer until somebody tells it where their server is.
const NO_SERVER := (
	"There is no game server on this computer. "
	+ '"Play with friends" on the game\'s GitHub page says how to get one.'
)
const FULL := "The game server can't take any more players right now. Try again in a few minutes."
## What a server closes the door with on a player it can't take: 1013 when it is full, 1008
## when too many come from the same address. The desktop game can't read 1013, it gets 1002.
const TURNED_AWAY: Array[int] = [1002, 1008, 1013]
const COPIED := "Copied. Send it to your friends."
const COPY_BY_HAND := "Copy this %s and send it to your friends."
const NOT_READY := "Not ready: still loading, or a different version. They sit out if you start."


## What somebody reads who has just come into the room.
static func welcome(session: LobbySession) -> String:
	return HOST_WELCOME if session.is_host() else GUEST_WELCOME


## Why there is no room to be had: the server at this address is full, or nobody answered.
static func not_reached(address: String, close_code: int) -> String:
	if TURNED_AWAY.has(close_code):
		return FULL
	return NO_SERVER if address == RoomLinks.DEFAULT_RELAY else NOT_REACHED


## What is worth knowing about one player, to go after their name in a team's list.
static func marks(session: LobbySession, player: Dictionary) -> String:
	var text: String = ""
	if player["id"] == session.local_id():
		text += " (you)"
	if player["is_host"]:
		text += " (host)"
	if not player["compatible"]:
		text += " (not ready)"
	return text


## Who has not picked a team yet, or "" when everybody has or there are none to pick.
static func undecided(session: LobbySession) -> String:
	var waiting: PackedStringArray = []
	for player: Dictionary in session.players():
		if player["team"] == TeamRoster.NO_TEAM:
			waiting.append(player["name"])
	if waiting.is_empty() or not session.room.is_team_mode(session.catalog):
		return ""
	return "Still choosing a side: " + ", ".join(waiting)


## The line next to the Start button.
static func footer_note(session: LobbySession) -> String:
	if session.match_running():
		return LobbySession.MATCH_RUNNING
	if session.host_quiet():
		return LobbySession.HOST_QUIET
	if session.is_host():
		for player: Dictionary in session.players():
			if not player["compatible"]:
				return NOT_READY
		return "Empty places are filled with bots."
	return "The host starts the match."
