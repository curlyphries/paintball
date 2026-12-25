class_name MatchFlow
extends Node
## Moves a match through its phases: countdown, play, round over, match over.

var round_number: int = 0
var result: int = ModeRules.UNDECIDED

## False on machines that follow a host. They wait to be told instead of deciding.
var authoritative: bool = true

var _ctx: MatchContext
var _comebacks: ReturnService
var _timer: float = 0.0
var _clock_started: bool = false


func setup(ctx: MatchContext, comebacks: ReturnService) -> void:
	_ctx = ctx
	_comebacks = comebacks
	_ctx.events.combatant_tagged.connect(_on_tagged)
	_ctx.clock.expired.connect(_on_clock_expired)


func start() -> void:
	if authoritative:
		_begin_round()


## Follower: the host started a round. spots maps a combatant id to where it stands.
func apply_round_start(number: int, spots: Dictionary[int, Transform3D], countdown: float) -> void:
	round_number = number
	_reset_field()
	for combatant: Combatant in _ctx.combatants.all():
		var spot: Transform3D = spots.get(combatant.id, combatant.global_transform)
		combatant.hold_at(spot.origin, spot.basis.get_euler().y)
	_announce_countdown(countdown)


## Follower: the host says the round is live.
func apply_go_live() -> void:
	_go_live()


## Follower: the host ended the round or the match. Pass ModeRules.UNDECIDED for the one that didn't
## end.
func apply_result(round_result: int, match_result: int) -> void:
	_finish(round_result, match_result)


## This machine just became the host: take over deciding from wherever the match is.
func take_over() -> void:
	authoritative = true
	# The old host may have left between a deciding tag and telling anyone.
	_check_for_result()


func _physics_process(delta: float) -> void:
	if _ctx == null:
		return
	match _ctx.phase:
		MatchStage.Phase.COUNTDOWN:
			_timer -= delta
			if _timer <= 0.0 and authoritative:
				_go_live()
		MatchStage.Phase.PLAYING:
			_ctx.clock.advance(delta)
		MatchStage.Phase.ROUND_OVER:
			_timer -= delta
			if _timer <= 0.0 and authoritative:
				_begin_round()


func _begin_round() -> void:
	round_number += 1
	_reset_field()
	# Park everyone far away first so spawn picking doesn't see them in their old spots.
	for combatant: Combatant in _ctx.combatants.all():
		combatant.hold_at(Vector3(0.0, -1000.0, 0.0), 0.0)
	# The local player is placed first and at the front, then everyone else fills in behind.
	var local: Combatant = _ctx.local_combatant()
	if local != null:
		_hold_at_spawn(local, Spawner.front_spawn(_ctx, local))
	for combatant: Combatant in _ctx.combatants.all():
		if combatant != local:
			_hold_at_spawn(combatant, Spawner.pick_spawn(_ctx, combatant))
	_announce_countdown(_ctx.config.countdown_seconds)


func _hold_at_spawn(combatant: Combatant, spot: Transform3D) -> void:
	var yaw: float = Spawner.facing_from(_ctx, combatant, spot.origin, spot.basis.get_euler().y)
	combatant.hold_at(spot.origin, yaw)


func _reset_field() -> void:
	_comebacks.reset()
	_ctx.projectiles.clear()
	if not _ctx.config.paint_persists:
		_ctx.paint.clear()


func _announce_countdown(seconds: float) -> void:
	_timer = seconds
	_set_phase(MatchStage.Phase.COUNTDOWN)
	_ctx.events.round_started.emit(round_number)
	_ctx.events.countdown_started.emit(seconds)


func _go_live() -> void:
	if _ctx.config.uses_rounds():
		_ctx.clock.start(_ctx.config.round_seconds)
	elif not _clock_started:
		_clock_started = true
		_ctx.clock.start(_ctx.config.time_limit_seconds)
	for combatant: Combatant in _ctx.combatants.all():
		combatant.put_in_play(combatant.global_position, combatant.rotation.y)
	_ctx.rules.on_round_started(_ctx.combatants.in_play_ids())
	_set_phase(MatchStage.Phase.PLAYING)
	# A round with only one side in it is over before it starts.
	_check_for_result()


func _on_tagged(_victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	_check_for_result()


func _on_clock_expired() -> void:
	if authoritative:
		_ctx.rules.on_clock_expired()
	_check_for_result()


func _check_for_result() -> void:
	if not authoritative or _ctx.phase != MatchStage.Phase.PLAYING:
		return
	_finish(_ctx.rules.round_result(), _ctx.rules.match_result())


func _finish(round_result: int, match_result: int) -> void:
	if _ctx.phase != MatchStage.Phase.PLAYING:
		return
	if round_result != ModeRules.UNDECIDED:
		for combatant: Combatant in _ctx.combatants.in_play():
			_ctx.stats.record_round_survived(combatant.id)
		_ctx.events.round_ended.emit(round_result)
	if match_result != ModeRules.UNDECIDED:
		result = match_result
		_set_phase(MatchStage.Phase.MATCH_OVER)
		_ctx.events.match_over.emit(result)
	elif round_result != ModeRules.UNDECIDED:
		_timer = _ctx.config.round_over_seconds
		_set_phase(MatchStage.Phase.ROUND_OVER)


func _set_phase(phase: MatchStage.Phase) -> void:
	_ctx.phase = phase
	_ctx.events.phase_changed.emit(phase)
