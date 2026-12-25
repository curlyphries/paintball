class_name ReturnService
extends Node
## Brings tagged combatants back into play: a short wait, a hold while this machine's
## player picks a marker, then in at the place the match's "when you're tagged" choice
## names (somewhere new, or their own base).

## A wait that ends in a hold never listens for the button sooner than this, so a press
## made as the tag landed cannot skip the wait.
const LOCK_SECONDS := 1.0

var _ctx: MatchContext
## Waiting to come back: seconds left.
var _timed: Dictionary[int, float] = {}
## Free to come back in and held ready to pick a marker: seconds until they go in anyway.
var _held: Dictionary[int, float] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	if _ctx.returns == null:
		_ctx.returns = ReturnSpots.new()
		_ctx.returns.setup(_ctx)
	_ctx.events.combatant_tagged.connect(_on_tagged)
	_ctx.events.return_requested.connect(_on_return_requested)


func reset() -> void:
	_timed.clear()
	_held.clear()


## Forgets one combatant: its wait is somebody else's business now.
func release(id: int) -> void:
	_timed.erase(id)
	_held.erase(id)


## Forgets everybody except one combatant, whose wait carries on as it was.
func keep_only(id: int) -> void:
	for other: int in _timed.keys():
		if other != id:
			_timed.erase(other)
	for other: int in _held.keys():
		if other != id:
			_held.erase(other)


## Seconds until the combatant may come back, or -1 if it isn't waiting.
func seconds_left(id: int) -> float:
	return _timed.get(id, -1.0)


## Seconds a held combatant has left before it goes in by itself, or -1 if it isn't held.
func hold_left(id: int) -> float:
	return _held.get(id, -1.0)


## True while this combatant is waiting or held, so it is on its way back in.
func is_bringing_back(id: int) -> bool:
	return _timed.has(id) or _held.has(id)


## How long this combatant is held once it could come back in. Only this machine's own
## player is held: bots and everybody else's bodies go straight in, so this is 0 for them.
func hold_seconds(id: int) -> float:
	if id != _ctx.local_id or _ctx.roster.is_bot(id):
		return 0.0
	return maxf(_ctx.config.return_hold_seconds, 0.0)


## Takes over an already-tagged combatant, such as a bot inherited from a host who left.
func adopt(combatant: Combatant) -> void:
	if combatant.status != Combatant.Status.OUT or is_bringing_back(combatant.id):
		return
	_start_return(combatant)


func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	var combatant: Combatant = _ctx.combatants.find(victim_id)
	if combatant == null or not combatant.is_locally_owned:
		return
	_start_return(combatant)


## Starts the wait, in a mode where a tagged body comes back at all.
func _start_return(combatant: Combatant) -> void:
	_held.erase(combatant.id)
	if _ctx.rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE:
		return
	var seconds: float = _ctx.config.respawn_seconds
	if hold_seconds(combatant.id) > 0.0:
		seconds = maxf(seconds, LOCK_SECONDS)
	_timed[combatant.id] = seconds


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.phase != MatchStage.Phase.PLAYING:
		return
	_ctx.returns.advance(delta)
	for id: int in _timed.keys():
		_timed[id] -= delta
		if _timed[id] <= 0.0:
			_timed.erase(id)
			var combatant: Combatant = _ctx.combatants.find(id)
			if combatant != null and combatant.status == Combatant.Status.OUT:
				_arrive(combatant)
	_run_holds(delta)


## Counts every hold down. One that runs out puts its player in. One whose player is
## already back in (a new round, or the host put them there) is dropped.
func _run_holds(delta: float) -> void:
	for id: int in _held.keys():
		var combatant: Combatant = _ctx.combatants.find(id)
		if combatant == null or combatant.status != Combatant.Status.OUT:
			_held.erase(id)
			continue
		_held[id] -= delta
		if _held[id] <= 0.0:
			_let_in(id)


## The combatant could come back in now. This machine's player is held ready first.
func _arrive(combatant: Combatant) -> void:
	var hold: float = hold_seconds(combatant.id)
	if hold > 0.0:
		_held[combatant.id] = hold
	else:
		_return(combatant)


## The held player asked to go in. A press at any other time is not a request at all.
func _on_return_requested(id: int) -> void:
	if _ctx.phase == MatchStage.Phase.PLAYING and _held.has(id):
		_let_in(id)


func _let_in(id: int) -> void:
	_held.erase(id)
	var combatant: Combatant = _ctx.combatants.find(id)
	if combatant != null and combatant.status == Combatant.Status.OUT:
		_return(combatant)


func _return(combatant: Combatant) -> void:
	var spot: Transform3D = _spot_for(combatant)
	combatant.put_in_play(spot.origin, spot.basis.get_euler().y)
	_ctx.events.combatant_back_in.emit(combatant.id, spot.origin)


## Where a body comes back in, facing the way out: one of its own base's spawn spots in
## a match set to that, and somewhere new everywhere else.
func _spot_for(combatant: Combatant) -> Transform3D:
	if not _ctx.comes_back_at_base(combatant.team_id):
		return _ctx.returns.pick(combatant)
	var spot: Transform3D = Spawner.pick_spawn(_ctx, combatant)
	var yaw: float = Spawner.facing_from(_ctx, combatant, spot.origin, spot.basis.get_euler().y)
	return Transform3D(Basis(Vector3.UP, yaw), spot.origin)
