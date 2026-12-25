extends Node
## Plays one machine's part in the online test with nobody at the controls: goes through
## the lobby the way a player would, watches the match and prints what this machine saw.
## Arguments (after --), all key=value:
##   role=host|guest   relay=ws://127.0.0.1:PORT   code_file=/abs/path   name=Text   team=0|1
##   players=N (host: start once this many have picked a side)   brain=stand|fight|spray
##   matches=N (play N matches in the same room, going back to the lobby in between)
##   stay=1 (don't go back to the lobby between matches: wait on the result screen)
##   again=1 (after the last match press "Play again" and expect to land in the lobby)
##   mode= map= size= score= time= bots= seed= tagged=base  (host: the match; time in seconds)
##   limit=S (give up after S seconds)   play_limit=S (stop after S seconds of play)
##   mark_after=S (print "[net] MARK" after S seconds of play, for the kill and freeze tests)
##   leave_after=S (after S seconds of play walk out of the match, as "Leave" in the pause
##       menu does, then wait in the room until the match the others are playing is over)
## The last line is "[net] SUMMARY ...". Exit code 0 means the match ended and was reported.

const LOBBY_SCENE := "res://scenes/lobby.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"
const BRAIN: GDScript = preload("res://tests/net/scripted_brain.gd")
const CoverWatch: GDScript = preload("res://tests/net/cover_watch.gd")
const WalkOut: GDScript = preload("res://tests/net/walk_out.gd")
const ReturnWatch: GDScript = preload("res://tests/net/return_watch.gd")
## After the match ends, wait for the host's last snapshot before reading the score.
const SETTLE_SECONDS := 3.0
const HOST_LINGER_SECONDS := 2.0
const REPORT_SECONDS := 5.0

var _args: Dictionary[String, String] = {
	"role": "guest",
	"relay": "ws://127.0.0.1:9090",
	"code_file": "",
	"name": "Tester",
	"team": "0",
	"players": "1",
	"brain": "stand",
	"mode": "tdm",
	"map": "arena",
	"size": "3",
	"score": "4",
	"time": "-1",
	"bots": "normal",
	"seed": "20261223",
	"limit": "150",
	"play_limit": "0",
	"mark_after": "0",
	"leave_after": "0",
	"matches": "1",
	"stay": "0",
	"again": "0",
}
var _elapsed: float = 0.0
var _play_seconds: float = 0.0
var _over_seconds: float = 0.0
var _next_report: float = REPORT_SECONDS
var _asked_for_room: bool = false
var _wrote_code: bool = false
var _picked: bool = false
var _started: bool = false
var _marked: bool = false
var _finished: bool = false
var _watched: Match
var _was_host: bool = false
var _tags: int = 0
var _promotions: int = 0
var _demotions: int = 0
var _shots: int = 0
var _matches_done: int = 0
var _again_seconds: float = -1.0
var _reported: bool = false
var _in_match: bool = false
## Bots covering for players who left or went quiet, as seen from this machine.
var _cover: CoverWatch = CoverWatch.new()
## Where tagged bodies came back, as this machine saw it: at their base or somewhere else.
var _homes: ReturnWatch = ReturnWatch.new()
## What this machine does once it has walked out of a live match (leave_after).
var _walk: WalkOut = WalkOut.new()


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() == 2:
			_args[parts[0]] = parts[1]
	NetworkManager.error_received.connect(
		func(message: String) -> void: print("[net] %s relay error: %s" % [_args["role"], message])
	)
	print("[net] %s starting, relay %s" % [_args["role"], _args["relay"]])
	# The marker the scripted brain fires, picked the way a player's last pick is remembered.
	GameSettings.marker_key = &"smg"


func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if _elapsed > float(_args["limit"]):
		_finish("timeout", 1)
		return
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var in_lobby: bool = scene.scene_file_path == LOBBY_SCENE
	if _walk.walked_out:
		if in_lobby and _walk.wait_in_the_room(scene, delta):
			_finish("", 0)
	elif _again_seconds >= 0.0:
		_check_play_again(in_lobby, delta)
	elif in_lobby and not _started:
		_drive_lobby(scene)
	elif in_lobby and _in_match and _matches_done < int(_args["matches"]):
		# Back in the room after a match. The picks are remembered, so wait for the next start.
		_in_match = false
		_started = false
		_over_seconds = 0.0
		print("[net] %s back in the lobby after match %d" % [_args["role"], _matches_done])
	elif scene is Match:
		_watch_match(scene as Match, delta)


## Create or join, pick a side, and (host) start once everyone has picked.
func _drive_lobby(lobby: Node) -> void:
	var session: LobbySession = lobby.get("session")
	if session == null:
		return
	if not session.in_room():
		_ask_for_room(lobby)
		return
	if _is_host_role() and not _wrote_code:
		_wrote_code = true
		var file: FileAccess = FileAccess.open(_args["code_file"], FileAccess.WRITE)
		file.store_string(NetworkManager.room_code)
		file.close()
		print("[net] host made room, id %d" % NetworkManager.local_player_id)
	if not _picked and session.in_step:
		_picked = true
		lobby.call("pick_team", int(_args["team"]))
		print("[net] %s picked team %s" % [_args["role"], _args["team"]])
	if _is_host_role() and _picked and _everyone_picked(session):
		_start(lobby, session)


func _ask_for_room(lobby: Node) -> void:
	if _asked_for_room:
		return
	lobby.set("relay_url", _args["relay"])
	if _is_host_role():
		_asked_for_room = true
		lobby.call("create_room", _args["name"])
		return
	if not FileAccess.file_exists(_args["code_file"]):
		return
	var code: String = FileAccess.get_file_as_string(_args["code_file"]).strip_edges()
	if code.length() != RoomLinks.CODE_LENGTH:
		return
	_asked_for_room = true
	lobby.call("join_room", code, _args["name"])


func _everyone_picked(session: LobbySession) -> bool:
	var players: Array[Dictionary] = session.players()
	if players.size() < int(_args["players"]):
		return false
	for player: Dictionary in players:
		if player["team"] == TeamRoster.NO_TEAM or not player["compatible"]:
			return false
	return true


func _start(lobby: Node, session: LobbySession) -> void:
	_started = true
	session.seed_override = int(_args["seed"]) + _matches_done
	session.edit(
		func(room: LobbyRoom) -> void:
			room.mode_key = StringName(_args["mode"])
			# After the first match the room has to remember the map by itself.
			if _matches_done == 0:
				room.map_key = StringName(_args["map"])
			room.bot_profile_key = StringName(_args["bots"])
			room.team_size = int(_args["size"])
			room.score_to_win = int(_args["score"])
			room.time_limit_seconds = int(_args["time"])
	)
	if _args.get("tagged", "") == "base" and not ReturnWatch.pick_base_on_room_screen(lobby):
		push_error("the room screen has no 'Come back at your base' to pick")
	print("[net] host starting the match with %d players" % session.players().size())
	lobby.call("start_match")


func _watch_match(found: Match, delta: float) -> void:
	_started = true
	if found.ctx == null or found.sync == null or found.flow == null:
		return
	var ctx: MatchContext = found.ctx
	if _watched != found:
		_begin_watching(found)
	_use_test_brain(ctx)
	_note_host_changes(ctx)
	_cover.note(ctx, _args["role"], int(_elapsed))
	_homes.note()
	if ctx.phase == MatchStage.Phase.PLAYING:
		_play_seconds += delta
	if _elapsed >= _next_report:
		_next_report += REPORT_SECONDS
		print("[net] %s t=%d %s" % [_args["role"], int(_elapsed), _state_line(found)])
	var mark_after: float = float(_args["mark_after"])
	if mark_after > 0.0 and not _marked and _play_seconds >= mark_after:
		_marked = true
		print("[net] MARK %s" % _state_line(found))
	var play_limit: float = float(_args["play_limit"])
	if play_limit > 0.0 and _play_seconds >= play_limit:
		_finish("play_limit", 0)
		return
	var leave_after: float = float(_args["leave_after"])
	if leave_after > 0.0 and _play_seconds >= leave_after and ctx.is_playing():
		print("[net] %s walks out, host=%s %s" % [_args["role"], ctx.is_host, _state_line(found)])
		_walk.walked_out = true
		found.leave()
		return
	if ctx.phase == MatchStage.Phase.MATCH_OVER:
		_over_seconds += delta
		# The host goes last, so the guests report the match and not the host leaving.
		var linger: float = HOST_LINGER_SECONDS if ctx.is_host else 0.0
		if _over_seconds >= SETTLE_SECONDS + linger:
			_match_done(found)


## A match scene this driver has not seen before: start every count again.
func _begin_watching(found: Match) -> void:
	var ctx: MatchContext = found.ctx
	_watched = found
	_in_match = true
	_reported = false
	_over_seconds = 0.0
	_play_seconds = 0.0
	_tags = 0
	_shots = 0
	_cover.reset()
	_homes.watch(ctx)
	_was_host = ctx.is_host
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.shot_fired.connect(_on_shot)
	print("[net] %s in the match as id %d, host=%s" % [_args["role"], ctx.local_id, ctx.is_host])


## One match is over and settled. Report it, then leave, play the next or stop.
func _match_done(found: Match) -> void:
	if not _reported:
		_reported = true
		_matches_done += 1
		_print_summary("match_over")
	if _matches_done < int(_args["matches"]):
		if _args["stay"] != "1" and get_tree().current_scene == found:
			# What the "Main menu" button on the result screen does online: back to the room.
			found.leave()
		return
	if _args["again"] == "1":
		# What the "Play again" button does. Online that match is over for everyone.
		_again_seconds = 0.0
		GameSettings.next_match = found.ctx.options
		get_tree().reload_current_scene()
		return
	_finish("", 0)


func _check_play_again(in_lobby: bool, delta: float) -> void:
	_again_seconds += delta
	if in_lobby:
		print("[net] PLAY_AGAIN went back to the lobby")
		_finish("", 0)
	elif _again_seconds > 10.0:
		print("[net] PLAY_AGAIN did not reach the lobby")
		_finish("", 1)


## Swaps the keyboard-and-mouse brain for the scripted one, once the body exists.
func _use_test_brain(ctx: MatchContext) -> void:
	if _args["brain"] == "stand":
		return
	var body: Combatant = ctx.local_combatant()
	if body == null or body.brain == null or body.brain.get_script() == BRAIN:
		return
	if ctx.roster.is_bot(body.id):
		return
	var brain: Brain = BRAIN.new()
	brain.set("ctx", ctx)
	brain.set("spray", _args["brain"] == "spray")
	brain.name = "Brain"
	body.set_brain(brain)


func _note_host_changes(ctx: MatchContext) -> void:
	if ctx.is_host == _was_host:
		return
	_was_host = ctx.is_host
	if ctx.is_host:
		_promotions += 1
		print("[net] %s is the host now, t=%d" % [_args["role"], int(_elapsed)])
	else:
		_demotions += 1
		print("[net] %s is no longer the host, t=%d" % [_args["role"], int(_elapsed)])


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	_tags += 1
	_cover.on_tagged(victim_id, shooter_id)


func _on_shot(id: int, _key: StringName, _origin: Vector3, _dirs: PackedVector3Array) -> void:
	_shots += 1
	_cover.on_shot(id)


func _is_host_role() -> bool:
	return _args["role"] == "host"


func _scores(ctx: MatchContext) -> String:
	var parts: PackedStringArray = []
	for team_id: int in ctx.roster.team_ids():
		parts.append("%d:%d" % [team_id, ctx.scores.team_points(team_id)])
	return ",".join(parts)


func _state_line(found: Match) -> String:
	var ctx: MatchContext = found.ctx
	return (
		"phase=%d round=%d scores=%s tags=%d clock=%d host=%s shots=%d"
		% [
			ctx.phase,
			found.flow.round_number,
			_scores(ctx),
			_tags,
			int(ctx.clock.seconds_left),
			ctx.is_host,
			_shots
		]
	)


## why is "" when the last match was already reported.
func _finish(why: String, code: int) -> void:
	_finished = true
	if why != "" and (not is_instance_valid(_watched) or _watched.ctx == null):
		print("[net] SUMMARY role=%s end=%s (not in a match)" % [_args["role"], why])
	elif why != "":
		_print_summary(why)
	NetworkManager.leave_room()
	NetworkManager.disconnect_from_relay()
	get_tree().quit(code)


func _print_summary(why: String) -> void:
	var ctx: MatchContext = _watched.ctx
	var sync: MatchSync = _watched.sync as MatchSync
	var stats: NetStats = sync.stats
	var fields: PackedStringArray = [
		"role=%s" % _args["role"],
		"match=%d" % _matches_done,
		"id=%d" % ctx.local_id,
		"map=%s" % ctx.options.map_key,
		"end=%s" % why,
		"winner=%d" % _watched.flow.result,
		"scores=%s" % _scores(ctx),
		"round=%d" % _watched.flow.round_number,
		"tags=%d" % _tags,
		"bot_err_max=%.2f" % stats.bot_error_max,
		"bot_err_avg=%.2f" % stats.bot_error_average(),
		"bot_samples=%d" % stats.bot_error_samples,
		"sent_peak=%d" % stats.sent_peak_per_second,
		"sent=%d" % stats.sent_total,
		"recv=%d" % stats.received_total,
		"held=%d" % stats.held_back,
		"rejected=%d" % sync.protocol.rejected,
		"rows_skipped=%d" % sync.protocol.rows_skipped,
		"shots_flown=%d" % stats.shots_flown,
		"shots_refused=%d" % stats.shots_refused,
		stats.returns_summary(),
		_cover.summary(),
		_homes.summary(),
		"claims=%d" % sync.watch.claims_sent,
		"promoted=%d" % _promotions,
		"demoted=%d" % _demotions,
		"is_host=%s" % ctx.is_host,
		"play_s=%d" % int(_play_seconds),
	]
	print("[net] SUMMARY " + " ".join(fields))
