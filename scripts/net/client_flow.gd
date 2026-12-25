class_name ClientFlow
extends RefCounted
## A follower's side of the match flow: does what the host says about rounds and results,
## and snaps back to the host's score, clock and phase if this machine drifted.

## The clock is only moved when it is off by more than this, so it doesn't jitter.
const CLOCK_SLACK := 1.0
## A snapshot that has counted fewer tags than this machine was sent before the host
## heard of the latest one. Its scores are held back, this many times in a row at most,
## so a machine that really has drifted is still put right by the next one.
const MAX_HELD := 1
## Snapshots of live play that have to arrive while this machine shows the result
## screen before it accepts that the match went on without it.
const LEFT_BEHIND_AFTER := 2

## True once the host has shown, more than once, that the match this machine thinks is
## over is still being played (this machine was cut off and decided the end alone).
var left_behind: bool = false

var _ctx: MatchContext
var _match: Match
var _counters: FlowCounters
var _held: int = 0
var _live_while_over: int = 0


func setup(ctx: MatchContext, p_match: Match, counters: FlowCounters) -> void:
	_ctx = ctx
	_match = p_match
	_counters = counters


func on_round_start(message: Dictionary) -> void:
	var number: int = message["number"]
	var flow: MatchFlow = _match.flow
	if _ctx.phase == MatchStage.Phase.MATCH_OVER or number < flow.round_number:
		return
	# The host repeats this during the countdown. Once is enough.
	if number == flow.round_number and _ctx.phase != MatchStage.Phase.WAITING:
		return
	var spots: Dictionary[int, Transform3D] = message["spots"]
	flow.apply_round_start(number, spots, message["countdown"])


func on_go_live(message: Dictionary) -> void:
	var number: int = message["number"]
	if _ctx.phase == MatchStage.Phase.COUNTDOWN and number == _match.flow.round_number:
		_match.flow.apply_go_live()


func on_result(message: Dictionary) -> void:
	if _ctx.phase == MatchStage.Phase.COUNTDOWN:
		_match.flow.apply_go_live()
	if _ctx.phase == MatchStage.Phase.PLAYING:
		_match.flow.apply_result(message["round_result"], message["match_result"])


## The host's snapshot. Everything in it wins over what this machine worked out itself.
## Returns false for a snapshot older than one already taken, which changes nothing.
func on_score(message: Dictionary) -> bool:
	var sequence: int = message["sequence"]
	if sequence <= _counters.sequence:
		return false
	_counters.sequence = sequence
	if _is_ahead_of(message):
		_held += 1
	else:
		_held = 0
		_counters.tag_count = message["tag_count"]
		_ctx.scores.apply_snapshot(message["scores"])
	_follow_phase(message)
	var host_clock: float = message["clock"]
	if _ctx.clock.limited and absf(_ctx.clock.seconds_left - host_clock) > CLOCK_SLACK:
		_ctx.clock.seconds_left = host_clock
	return true


## True when this machine has applied a tag the snapshot doesn't know about yet (its
## own player's, usually). Taking the snapshot's scores would roll the HUD back a point
## and forward again two seconds later. A snapshot of a round or match that has ended is
## never held back: that score is final.
func _is_ahead_of(message: Dictionary) -> bool:
	var host_tags: int = message["tag_count"]
	var host_phase: int = message["phase"]
	if host_phase == MatchStage.Phase.ROUND_OVER or host_phase == MatchStage.Phase.MATCH_OVER:
		return false
	return host_tags < _counters.tag_count and _held < MAX_HELD


## Every flow message comes from the host in order, so if the snapshot says the host is
## further on than this machine, the message that would have moved us was lost.
func _follow_phase(message: Dictionary) -> void:
	var host_phase: int = message["phase"]
	var number: int = message["number"]
	_note_live_while_over(host_phase)
	match host_phase:
		MatchStage.Phase.PLAYING:
			_catch_up_to_play(number)
		MatchStage.Phase.ROUND_OVER:
			_catch_up_to_play(number)
			if _ctx.phase == MatchStage.Phase.PLAYING:
				_match.flow.apply_result(message["round_result"], ModeRules.UNDECIDED)
		MatchStage.Phase.MATCH_OVER:
			_catch_up_to_play(number)
			if _ctx.phase == MatchStage.Phase.PLAYING:
				_match.flow.apply_result(message["round_result"], message["match_result"])


## A finished match can't be started again on this machine: the result screen is up and
## the mode's rules have closed. So it is only noticed here, and MatchSync leaves for the room.
func _note_live_while_over(host_phase: int) -> void:
	var host_live: bool = (
		host_phase != MatchStage.Phase.MATCH_OVER and host_phase != MatchStage.Phase.WAITING
	)
	if _ctx.phase != MatchStage.Phase.MATCH_OVER or not host_live:
		_live_while_over = 0
		return
	_live_while_over += 1
	if _live_while_over >= LEFT_BEHIND_AFTER:
		left_behind = true


## Gets this machine into live play in the host's round, whatever it missed.
func _catch_up_to_play(number: int) -> void:
	var flow: MatchFlow = _match.flow
	if _ctx.phase == MatchStage.Phase.MATCH_OVER:
		return
	var in_round: bool = flow.round_number == number
	if in_round and _ctx.phase != MatchStage.Phase.WAITING:
		if _ctx.phase == MatchStage.Phase.COUNTDOWN:
			flow.apply_go_live()
		return
	if number < flow.round_number:
		return
	# The round start itself was missed. Nobody told us where to stand, so pick a spot in
	# our own base. Everyone else is placed by their next state message.
	var spots: Dictionary[int, Transform3D] = {}
	var local: Combatant = _ctx.local_combatant()
	if local != null and local.is_locally_owned:
		spots[local.id] = Spawner.pick_spawn(_ctx, local)
	flow.apply_round_start(number, spots, 0.0)
	flow.apply_go_live()
