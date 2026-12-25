class_name MatchSync
extends Node
## The network link for one online match. Sends what this machine owns (its player, and
## on the host the bots and the match flow) and applies what the others own.

const SEND_INTERVAL := 0.1
const READY_REPEAT_SECONDS := 0.5
const ROOM_CHECK_SECONDS := 5.0
## A machine that missed the start may ask for it again, this often at most.
const RESEND_START_MSEC := 1000

## Counters for the tests and the debug overlay.
var stats := NetStats.new()
var watch := HostWatch.new()
var protocol := NetProtocol.new()
## How long the host holds the first countdown for machines that are still loading.
var ready_timeout_msec: int = 8000

var _ctx: MatchContext
var _match: Match
var _outbox: NetOutbox
var _host_bots := HostBots.new()
var _own := OwnSender.new()
var _bodies := RemoteBodies.new()
var _host_flow := HostFlow.new()
var _client_flow := ClientFlow.new()
var _counters := FlowCounters.new()
var _away := AwayWatch.new()
var _roles: HostRoles
var _send_timer: float = 0.0
var _ready_timer: float = 0.0
var _room_check_timer: float = 0.0
var _start_resent_msec: int = -RESEND_START_MSEC
var _ready_ids: Dictionary[int, bool] = {}
## True when this scene was loaded for a match that is already over (see setup).
var _stale: bool = false
## True once wait_until_ready is done and Match has started (or will start) the flow itself.
var _loaded: bool = false


func setup(ctx: MatchContext, p_match: Match) -> void:
	_ctx = ctx
	_match = p_match
	if MatchLaunch.already_played(ctx.options):
		# "Play again" reloads the scene with the same options. Online that match is
		# over for everyone, so go back to the room instead of playing it alone.
		_stale = true
		_match.flow.authoritative = false
		_match.leave.call_deferred()
		return
	protocol.roster = ctx.roster
	protocol.local_id = ctx.local_id
	_outbox = NetOutbox.new(stats)
	_host_bots.setup(ctx)
	_own.setup(ctx, _outbox, _host_bots)
	_bodies.setup(ctx, stats)
	_away.setup(ctx)
	_host_flow.setup(ctx, p_match, _outbox, _counters, _own.flush_bots)
	_client_flow.setup(ctx, p_match, _counters)
	_roles = HostRoles.new(ctx, p_match, _host_bots)
	ctx.events.match_over.connect(_on_match_over)
	NetworkManager.game_data_received.connect(_on_game_data)
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.host_changed.connect(_on_host_changed)
	NetworkManager.disconnected_from_server.connect(_on_disconnected)
	NetworkManager.room_closed.connect(_on_room_closed)
	_catch_up_with_room()


## Clients say they have loaded. The host holds the countdown until every player in
## the roster has, or the wait runs out.
func wait_until_ready() -> void:
	if _stale:
		return
	if not _ctx.is_host:
		_send_ready()
		_loaded = true
		return
	var deadline: int = Time.get_ticks_msec() + ready_timeout_msec
	while _ctx.is_host and not _everyone_ready() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_loaded = true


func _physics_process(delta: float) -> void:
	if _ctx == null or _stale or NetworkManager.room_code == "":
		return
	_send_timer += delta
	if _send_timer >= SEND_INTERVAL:
		_send_timer = fmod(_send_timer, SEND_INTERVAL)
		_own.send_state()
		if _ctx.is_host:
			_own.flush_bots()
	_room_check_timer += delta
	if _room_check_timer >= ROOM_CHECK_SECONDS:
		# Heals a host change this machine never heard about (a tab left in the background).
		_room_check_timer = 0.0
		stats.note_sent(Time.get_ticks_msec())
		NetworkManager.ask_room_info()
	# Every machine keeps count of who has gone quiet, so a new host knows at once.
	var quiet: Array[int] = _away.tick(delta)
	if _ctx.is_host:
		_host_flow.tick(delta)
		_cover_for(quiet, HostRoles.WENT_QUIET)
		return
	watch.tick(delta, _ctx.phase)
	if _ctx.phase == MatchStage.Phase.WAITING:
		_ready_timer += delta
		if _ready_timer >= READY_REPEAT_SECONDS:
			_send_ready()


func _exit_tree() -> void:
	if _ctx == null or _stale:
		return
	MatchLaunch.mark_played(_ctx.options)
	if NetworkManager.room_code != "" and _ctx.phase != MatchStage.Phase.MATCH_OVER:
		# Walking out mid-match: tell the others so a bot takes over this body, and if
		# this machine was the host, hand that on at once so their bots don't freeze.
		_outbox.send(NetProtocol.leave_match())
		NetworkManager.resign_host()
		NetworkManager.room_memory[MatchLaunch.LEFT_LIVE_KEY] = true


func _send_ready() -> void:
	# Repeated until the first round arrives, because the host may still be loading
	# and a message sent before its match scene exists is lost.
	_ready_timer = 0.0
	_outbox.send(NetProtocol.ready())


func _everyone_ready() -> bool:
	for id: int in _ctx.roster.all_members():
		if id == _ctx.local_id or _ctx.roster.is_bot(id):
			continue
		if _roles.is_in_room(id) and not _ready_ids.has(id):
			return false
	return true


## Bots take the bodies of players who have gone quiet or left. On the host, everyone is
## told at once who is covered now. why is the line the host's own player is shown.
func _cover_for(gone: Array[int], why: String) -> void:
	for id: int in gone:
		_roles.hand_to_bot(id, why)
	if _ctx.is_host and not gone.is_empty():
		_host_flow.send_snapshot()


func _on_game_data(from_id: int, data: Dictionary) -> void:
	var message: Dictionary = protocol.unpack(from_id, NetworkManager.host_id, data)
	if message.is_empty():
		return
	stats.received_total += 1
	var kind: StringName = message["kind"]
	if NetProtocol.OWN_BODY.has(kind) or kind == NetProtocol.BOTS:
		_on_body_message(kind, message)
	elif NetProtocol.HOST_ONLY.has(kind):
		_on_flow_message(kind, message)
	else:
		_on_player_message(kind, from_id)


## What a machine says about the bodies it owns.
func _on_body_message(kind: StringName, message: Dictionary) -> void:
	match kind:
		NetProtocol.STATE:
			_on_state(message)
		NetProtocol.BOTS:
			watch.heard()
			_bodies.apply_bots(message)
		NetProtocol.SHOOT:
			_bodies.apply_shot(message, false)
		NetProtocol.TAGGED:
			_bodies.apply_tag(message, false)
		NetProtocol.BACK_IN:
			_bodies.apply_back_in(message, false)


## What the host says about the match.
func _on_flow_message(kind: StringName, message: Dictionary) -> void:
	match kind:
		NetProtocol.SCORE:
			watch.heard()
			if _client_flow.on_score(message):
				_roles.follow_bot_run(message["bot_run"])
			if _client_flow.left_behind:
				_leave_for_the_room()
		NetProtocol.ROUND_START:
			_client_flow.on_round_start(message)
		NetProtocol.GO_LIVE:
			_client_flow.on_go_live(message)
		NetProtocol.RESULT:
			_client_flow.on_result(message)
		NetProtocol.MATCH_START:
			_on_next_match(message)


## What a player says about itself that isn't about its body.
func _on_player_message(kind: StringName, from_id: int) -> void:
	match kind:
		NetProtocol.READY:
			_ready_ids[from_id] = true
			# Somebody who loaded after the round began needs to be told where the match is.
			if _ctx.is_host and _ctx.phase != MatchStage.Phase.WAITING:
				_host_flow.resend_soon()
		NetProtocol.LEAVE_MATCH:
			_cover_for([from_id], "")
		NetProtocol.HELLO:
			_resend_start()


func _on_state(message: Dictionary) -> void:
	var id: int = message["id"]
	_away.heard(id)
	if _ctx.is_host and _ctx.roster.is_bot(id) and _away.agrees(message):
		# The player a bot was covering for is back, and says what the host says.
		_roles.hand_back(id)
		_host_flow.send_snapshot()
		return
	_bodies.apply_state(message, false)


## Somebody is in the lobby saying hello while the match runs: they missed the start.
## Send it again. Everyone already playing ignores a start they have.
func _resend_start() -> void:
	var now: int = Time.get_ticks_msec()
	if not _ctx.is_host or now - _start_resent_msec < RESEND_START_MSEC:
		return
	if _ctx.phase == MatchStage.Phase.MATCH_OVER:
		return
	_start_resent_msec = now
	_outbox.send(MatchLaunch.message_for(_ctx.options))


## The host started the next match while this machine was still looking at the last one.
func _on_next_match(message: Dictionary) -> void:
	if int(message["seed"]) == _ctx.options.seed_value:
		return
	MatchLaunch.mark_played(_ctx.options)
	_stale = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var problem: String = MatchLaunch.launch(get_tree(), message)
	if problem != "":
		_match.leave()


## This machine shows a result but the host is still playing the same match: it was cut
## off and ended the match alone. Go back to the room and say why.
func _leave_for_the_room() -> void:
	_stale = true
	NetworkManager.room_memory[MatchLaunch.NOTICE_KEY] = MatchLaunch.CARRIED_ON
	NetworkManager.room_memory[MatchLaunch.LEFT_LIVE_KEY] = true
	_match.leave()


func _on_match_over(_result: int) -> void:
	MatchLaunch.mark_played(_ctx.options)


func _on_player_left(player_id: int, _player_name: String) -> void:
	_cover_for([player_id], "")


func _on_host_changed(_new_host_id: int) -> void:
	_follow_host()


## The relay is gone, so nobody else can be heard. Finish the match here against bots.
func _on_disconnected() -> void:
	if _stale or _ctx.phase == MatchStage.Phase.MATCH_OVER:
		return
	_roles.play_on_alone(_loaded)


## The relay closed the room under the match. Nobody else can be heard any more either.
func _on_room_closed(_reason: String) -> void:
	_on_disconnected()


## Things that may have happened in the room while this scene was loading.
func _catch_up_with_room() -> void:
	if NetworkManager.room_code == "":
		return
	for id: int in _ctx.roster.all_members():
		if not _ctx.roster.is_bot(id) and not _roles.is_in_room(id):
			_roles.hand_to_bot(id)
	_follow_host()


## Makes this machine the host, or stops it being the host, to match what the relay says.
func _follow_host() -> void:
	if NetworkManager.room_code == "":
		return
	if NetworkManager.is_host and not _ctx.is_host:
		_roles.promote(_loaded)
		_counters.take_over()
		watch.heard()
		_host_flow.send_snapshot()
	elif not NetworkManager.is_host and _ctx.is_host:
		_roles.demote()
		watch.heard()
