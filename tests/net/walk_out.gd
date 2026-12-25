extends RefCounted
## What the online test does on a machine that has walked out of a match the others are
## still playing: back in the room it tries to start a new match once (that must be
## refused), then waits for theirs to end.

var walked_out: bool = false

var _tried_start: bool = false
var _seconds: float = 0.0


## Call every frame while the lobby is showing. Returns true once the others' match is over.
func wait_in_the_room(lobby: Node, delta: float) -> bool:
	var session: LobbySession = lobby.get("session")
	if session == null or not session.in_room():
		return false
	_seconds += delta
	if _seconds < 1.0:
		# Long enough for the relay's word about the new host to have arrived.
		return false
	if not _tried_start:
		_tried_start = true
		print(
			(
				"[net] WALKED_OUT is_host=%s running=%s start=%s"
				% [session.is_host(), session.match_running(), session.start()]
			)
		)
		return false
	if session.match_running():
		return false
	print("[net] WALKED_OUT the match is over, is_host=%s" % session.is_host())
	return true
