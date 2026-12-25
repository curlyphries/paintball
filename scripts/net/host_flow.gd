class_name HostFlow
extends RefCounted
## The host's side of the match flow: tells everyone when a round starts, goes live and
## ends, and sends the score every two seconds so nobody drifts.

const SCORE_INTERVAL := 2.0
## A late machine asking for the state can't make the host answer more often than this.
const MIN_RESEND_MSEC := 400

var _ctx: MatchContext
var _match: Match
var _outbox: NetOutbox
var _counters: FlowCounters
## Called before a snapshot goes out, so the bots' last tags get there ahead of it.
var _flush_bots: Callable
var _since_score: float = 0.0
var _last_snapshot_msec: int = 0
var _round_result: int = ModeRules.UNDECIDED
var _countdown_ends_msec: int = 0
var _result_waiting: bool = false
var _waiting_match_result: int = ModeRules.UNDECIDED


func setup(
	ctx: MatchContext,
	p_match: Match,
	outbox: NetOutbox,
	counters: FlowCounters,
	flush_bots: Callable
) -> void:
	_ctx = ctx
	_match = p_match
	_outbox = outbox
	_counters = counters
	_flush_bots = flush_bots
	# These fire on every machine. The handlers remember what a new host would need
	# and only the host sends anything.
	_ctx.events.round_started.connect(_on_round_started)
	_ctx.events.countdown_started.connect(_on_countdown_started)
	_ctx.events.phase_changed.connect(_on_phase_changed)
	_ctx.events.round_ended.connect(_on_round_ended)
	_ctx.events.match_over.connect(_on_match_over)
	_ctx.events.combatant_tagged.connect(_on_tagged)


## Call every physics frame on the host.
func tick(delta: float) -> void:
	if _result_waiting:
		_result_waiting = false
		_send_result(_waiting_match_result)
	_since_score += delta
	if _since_score >= SCORE_INTERVAL:
		send_snapshot()


## Somebody loaded in late or lost their place: send the state now instead of at the next tick.
func resend_soon() -> void:
	if Time.get_ticks_msec() - _last_snapshot_msec >= MIN_RESEND_MSEC:
		send_snapshot()


## The score, the clock, the phase and the round. During a countdown the round's
## starting spots go out again too, for anyone who missed them.
func send_snapshot() -> void:
	_since_score = 0.0
	_last_snapshot_msec = Time.get_ticks_msec()
	# Bots first: every tag the snapshot has counted must reach the others before it does.
	_flush_bots.call()
	if _ctx.phase == MatchStage.Phase.COUNTDOWN:
		var left: float = maxf(float(_countdown_ends_msec - _last_snapshot_msec) / 1000.0, 0.0)
		_send_round_start(left)
	_outbox.send(NetProtocol.score(_ctx.scores.snapshot(), _ctx.clock.seconds_left, stamp()))


## What a snapshot says besides the score and the clock.
func stamp() -> Dictionary:
	return {
		"phase": _ctx.phase,
		"number": _match.flow.round_number,
		"round_result": _round_result,
		"match_result": _match.flow.result,
		"sequence": _counters.next_sequence(),
		"tag_count": _counters.tag_count,
		"bot_run": bot_run_ids(),
	}


## The players whose bodies bots are running: they left, or they have gone quiet.
func bot_run_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _ctx.roster.all_members():
		if _ctx.roster.is_bot(id) and NetOwnership.is_person(_ctx.roster, id):
			ids.append(id)
	return ids


func _send_round_start(countdown: float) -> void:
	var spots: Dictionary[int, Transform3D] = {}
	for combatant: Combatant in _ctx.combatants.all():
		spots[combatant.id] = Transform3D(
			Basis(Vector3.UP, combatant.rotation.y), combatant.global_position
		)
	_outbox.send(NetProtocol.round_start(_match.flow.round_number, spots, countdown))


func _send_result(match_result: int) -> void:
	send_snapshot()
	_outbox.send(NetProtocol.result(_round_result, match_result))


func _on_round_started(_number: int) -> void:
	_round_result = ModeRules.UNDECIDED


func _on_countdown_started(seconds: float) -> void:
	_countdown_ends_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	if _ctx.is_host:
		_send_round_start(seconds)


func _on_phase_changed(phase: MatchStage.Phase) -> void:
	if not _ctx.is_host:
		return
	if phase == MatchStage.Phase.PLAYING:
		_outbox.send(NetProtocol.go_live(_match.flow.round_number))
	elif phase == MatchStage.Phase.ROUND_OVER:
		_queue_result(ModeRules.UNDECIDED)


func _on_round_ended(result: int) -> void:
	_round_result = result


func _on_match_over(result: int) -> void:
	if _ctx.is_host:
		_queue_result(result)


func _on_tagged(_victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	_counters.tag_count += 1


## The result goes out on the next frame, not from inside the tag that decided it.
## Otherwise it would overtake that very tag and the others would never see it land.
func _queue_result(match_result: int) -> void:
	_result_waiting = true
	_waiting_match_result = match_result
