class_name LobbySession
extends Node
## The lobby's conversation with the room: says hello, shares team picks and the host's
## choices, and starts the match on every machine from the same message.

## Something on screen needs redrawing.
signal changed
## A one-line message for the player.
signal notice(text: String)

const MEMORY_KEY := "lobby"
## The host sends the room's state at most this often, however many picks and hellos
## arrive, and at least every HEARTBEAT_SECONDS so the guests know it is still there.
const SHARE_INTERVAL := 0.1
const HEARTBEAT_SECONDS := 2.0
const MATCH_RUNNING := "A match is still being played. You can rejoin when it ends."
const HOST_QUIET := "The host has gone quiet."
const HOST_STILL_THERE := "The host is still there."
const NOT_SET_UP := "The match could not be set up. Change a setting and try again."
const TOO_MANY_PLACES := "This room has handed out too many places. Make a new room."
const YOU_HOST := "You are the host now."

var room := LobbyRoom.new()
var catalog: GameCatalog
var protocol := NetProtocol.new()
var watch := LobbyWatch.new()
## Not empty when this machine can't play in this room. The lobby shows it and stops there.
var blocked_reason: String = ""
## True once the host's choices have arrived (always true on the host).
var in_step: bool = false
## True while a match runs that the host started without this machine.
var sat_out: bool = false
## Tests set this so every run plays the same match. 0 picks a new seed each time.
var seed_override: int = 0

var _rng := RandomNumberGenerator.new()
var _starting: bool = false
var _share_due: bool = false
var _since_share: float = SHARE_INTERVAL
var _shown: Array[bool] = [false, false]
## Who hosted the room when this machine came in, or when somebody last left it.
var _last_host: int = 0


func _ready() -> void:
	catalog = GameCatalog.load_default()
	room.make_valid(catalog)
	_rng.randomize()
	NetworkManager.game_data_received.connect(_on_game_data)
	NetworkManager.room_created.connect(_on_entered_room)
	NetworkManager.room_joined.connect(_on_entered_room)
	NetworkManager.player_joined.connect(_on_player_joined)
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.host_changed.connect(_on_host_changed)
	NetworkManager.host_claim_denied.connect(_on_claim_denied)
	NetworkManager.game_started.connect(_on_relay_game_started)
	if in_room():
		_enter()


func _process(delta: float) -> void:
	if not in_room() or _starting:
		return
	var ask_again: bool = watch.tick(delta)
	var now: Array[bool] = [host_quiet(), match_running()]
	if now != _shown:
		var was_running: bool = _shown[1]
		_shown = now
		_on_room_news(was_running, now[1])
	_since_share += delta
	if is_host() and not match_running():
		if (_share_due and _since_share >= SHARE_INTERVAL) or _since_share >= HEARTBEAT_SECONDS:
			_send_state()
	elif ask_again and not is_host():
		# Saying hello to a host that is in a match makes it send the match's start again.
		NetworkManager.send_game_data(NetProtocol.hello(NetworkManager.local_player_name))


func in_room() -> bool:
	return NetworkManager.room_code != ""


func is_host() -> bool:
	return NetworkManager.is_host


func local_id() -> int:
	return NetworkManager.local_player_id


## True while the others are in a match this machine is not in. Nothing can be started
## and the room stays shut until it ends.
func match_running() -> bool:
	return watch.match_is_running()


## True for a guest whose host has said nothing for a while and can be replaced.
func host_quiet() -> bool:
	return not is_host() and watch.host_is_quiet() and not match_running()


## Everyone the relay lists, lowest id first: {id, name, is_host, team, compatible}.
func players() -> Array[Dictionary]:
	return LobbyPlayers.listing(room)


## What the host has chosen, in one line, for the players who can't change it.
func summary() -> String:
	if match_running():
		return MATCH_RUNNING
	if host_quiet():
		return HOST_QUIET
	if not in_step:
		return "Waiting for the host..."
	return (
		"The host picked: %s, %s, %s bots, map %s."
		% [
			catalog.mode(room.mode_key).display_name,
			size_text(room.team_size),
			catalog.bot_profile(room.bot_profile_key).display_name,
			catalog.map(room.map_key).display_name,
		]
	)


## "3v3", or "6 players" when everyone is on their own.
func size_text(size: int) -> String:
	if room.is_team_mode(catalog):
		return "%dv%d" % [size, size]
	return "%d players" % (size * 2)


## This machine's player picks a side. Pass TeamRoster.NO_TEAM to step back out.
func pick_team(team_id: int) -> void:
	if not in_room() or blocked_reason != "":
		return
	room.pick(local_id(), team_id)
	NetworkManager.send_game_data(NetProtocol.pick_team(team_id))
	_share()


## Host only: change the room's choices through `change`, which gets the LobbyRoom.
func edit(change: Callable) -> void:
	if not is_host():
		return
	change.call(room)
	room.make_valid(catalog)
	_share()


func shuffle_teams() -> void:
	edit(func(target: LobbyRoom) -> void: target.shuffle(LobbyPlayers.ids(), _rng))


func auto_balance() -> void:
	edit(func(target: LobbyRoom) -> void: target.auto_balance(LobbyPlayers.ids()))


## A guest asks the relay for the room because the host has gone quiet. The relay decides.
func take_over() -> void:
	if host_quiet():
		NetworkManager.claim_host()


## Host only: builds the teams, tells everyone, and loads the match here too.
## Returns why it couldn't, or "" when the match is on its way.
func start() -> String:
	if not is_host() or _starting:
		return "Only the host can start the match."
	if blocked_reason != "":
		return blocked_reason
	if match_running():
		return MATCH_RUNNING
	# The host loads from the very message the others get, checked the same way, and it is
	# checked before anybody is told. A start that fails here must never reach the guests.
	var message: Dictionary = build_start_message()
	var checked: Dictionary = LobbyStart.checked(protocol, message, local_id(), catalog)
	if checked.is_empty():
		return NOT_SET_UP
	_send_state()
	# Locks the room on the relay, so nobody walks into a match that has no body for them.
	NetworkManager.start_game()
	NetworkManager.send_game_data(message)
	return _launch(checked)


## The match_start for the room as it stands (see LobbyStart.build).
func build_start_message() -> Dictionary:
	room.keep_only(LobbyPlayers.ids())
	return LobbyStart.build(room, catalog, players(), seed_override, _rng)


func _enter() -> void:
	# This screen may have been in another room before. What was so there is not so here.
	watch = LobbyWatch.new()
	blocked_reason = ""
	room.picks.clear()
	_last_host = NetworkManager.host_id
	room.from_memory(NetworkManager.room_memory.get(MEMORY_KEY, {}))
	room.make_valid(catalog)
	room.versions[local_id()] = NetProtocol.PROTOCOL_VERSION
	in_step = is_host()
	if NetworkManager.room_memory.get(MatchLaunch.LEFT_LIVE_KEY, false):
		# This machine walked out of a match the others were still playing.
		NetworkManager.room_memory.erase(MatchLaunch.LEFT_LIVE_KEY)
		watch.match_started()
	_shown = [host_quiet(), match_running()]
	NetworkManager.send_game_data(NetProtocol.hello(NetworkManager.local_player_name))
	if is_host() and not match_running():
		NetworkManager.reopen_room()
		_share()
	changed.emit()


## Host: the picks and choices are due to go out. Everybody: remembers them and redraws.
func _share() -> void:
	room.keep_only(LobbyPlayers.ids())
	NetworkManager.room_memory[MEMORY_KEY] = room.to_memory()
	_share_due = is_host()
	changed.emit()


## The room's state, to everyone. It carries who has said hello with which version, and
## it doubles as the host's "still here".
func _send_state() -> void:
	_share_due = false
	_since_share = 0.0
	NetworkManager.send_game_data(
		NetProtocol.lobby_state(room.options(), room.picks, room.versions)
	)


## The host's match_start arrived (or, on the host, was just sent).
func _launch(message: Dictionary) -> String:
	NetworkManager.room_memory[MEMORY_KEY] = room.to_memory()
	var problem: String = MatchLaunch.launch(get_tree(), message)
	watch.stop_asking()
	if problem == "":
		_starting = true
	elif problem == MatchLaunch.WRONG_VERSION:
		_block(problem)
	elif problem == MatchLaunch.NOT_IN_MATCH:
		if not sat_out:
			sat_out = true
			notice.emit(problem)
	else:
		notice.emit(problem)
	return problem


func _block(reason: String) -> void:
	blocked_reason = reason
	changed.emit()


func _on_game_data(from_id: int, data: Dictionary) -> void:
	if _starting:
		return
	if from_id == NetworkManager.host_id:
		watch.heard_host()
	var message: Dictionary = protocol.unpack(from_id, NetworkManager.host_id, data)
	if message.is_empty():
		return
	match message["kind"]:
		NetProtocol.HELLO:
			_on_hello(from_id, message["proto"])
		NetProtocol.PICK_TEAM:
			if is_host():
				room.pick(from_id, message["team"])
				_share()
		NetProtocol.LOBBY_STATE:
			_on_lobby_state(message)
		NetProtocol.MATCH_START:
			_on_match_start(message)
		NetProtocol.SCORE:
			# The host is in a match. Its snapshot says whether that match is still going.
			watch.heard_match(int(message["phase"]) != MatchStage.Phase.MATCH_OVER)
		NetProtocol.RESULT:
			if int(message["match_result"]) != ModeRules.UNDECIDED:
				watch.match_over()


func _on_hello(from_id: int, version: int) -> void:
	room.versions[from_id] = version
	if version != NetProtocol.PROTOCOL_VERSION:
		if from_id == NetworkManager.host_id:
			_block(MatchLaunch.WRONG_VERSION)
		else:
			notice.emit(
				(
					"%s is on a different version of the game and will sit out."
					% LobbyPlayers.name_of(from_id)
				)
			)
	if is_host():
		# Answer with the room's state, which carries this machine's version too.
		_share()
	else:
		changed.emit()


func _on_lobby_state(message: Dictionary) -> void:
	room.versions[NetworkManager.host_id] = message["proto"]
	if int(message["proto"]) != NetProtocol.PROTOCOL_VERSION:
		_block(MatchLaunch.WRONG_VERSION)
		return
	if not MatchLaunch.knows(catalog, message["options"]):
		# The same version number, but a mode or a map this build doesn't have.
		_block(MatchLaunch.WRONG_VERSION)
		return
	if blocked_reason == MatchLaunch.WRONG_VERSION:
		blocked_reason = ""
	# The host is in the lobby, so whatever match there was is over.
	watch.match_over()
	sat_out = false
	watch.stop_asking()
	var picks: Dictionary[int, int] = message["teams"]
	var versions: Dictionary[int, int] = message["versions"]
	room.apply(message["options"], picks)
	room.take_versions(versions, local_id())
	in_step = true
	NetworkManager.room_memory[MEMORY_KEY] = room.to_memory()
	changed.emit()


func _on_match_start(message: Dictionary) -> void:
	var seed_value: int = message["seed"]
	if seed_value != 0 and seed_value == MatchLaunch.finished_seed():
		# The match this machine already finished or walked out of: the host sent its
		# start again for somebody else. There is no going back into it.
		watch.stop_asking()
		return
	_launch(message)


## The relay says the host started. The host's match_start follows straight away. If it
## doesn't arrive (this tab was in the background, say), ask for it until it does.
func _on_relay_game_started(_players: Array) -> void:
	if is_host():
		return
	watch.match_started()
	watch.start_asking(false)


## The host went quiet or came back, or a match this machine is not in began or ended.
func _on_room_news(was_running: bool, running: bool) -> void:
	if was_running and not running:
		sat_out = false
		watch.stop_asking()
		if is_host():
			NetworkManager.reopen_room()
			_share()
	elif running and not was_running and not sat_out:
		# A match is being played that this machine never heard start. Ask to be let in.
		watch.start_asking(true)
	changed.emit()


func _on_entered_room(_code: String, _player_id: int) -> void:
	if local_id() >= TeamRoster.FIRST_BOT_ID:
		# Bots are numbered from there, so the match would take this player for one.
		NetworkManager.leave_room()
		notice.emit(TOO_MANY_PLACES)
		changed.emit()
		return
	_enter()


func _on_player_joined(_player_id: int, player_name: String) -> void:
	notice.emit("%s joined." % player_name)
	_share()


## The relay names the new host before it says that the old one left, so this line would
## take the other one off the screen.
func _on_player_left(player_id: int, player_name: String) -> void:
	var took_over: bool = player_id == _last_host and is_host()
	_last_host = NetworkManager.host_id
	notice.emit("%s left.%s" % [player_name, " " + YOU_HOST if took_over else ""])
	_share()


func _on_host_changed(new_host_id: int) -> void:
	watch.heard_host()
	if new_host_id == local_id():
		in_step = true
		# The room goes by this machine's version from here on.
		blocked_reason = ""
		if not match_running():
			NetworkManager.reopen_room()
		notice.emit(YOU_HOST)
	_share()


func _on_claim_denied(_reason: String) -> void:
	watch.heard_host()
	notice.emit(HOST_STILL_THERE)
