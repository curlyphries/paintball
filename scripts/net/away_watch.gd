class_name AwayWatch
extends RefCounted
## Notices a player who is in the match but has stopped sending (a browser tab left in the
## background, or a machine that never loaded in), so the host can put a bot in their body,
## and tells when that player is back and may have it again.

## Seconds of play without a state message before a bot takes the body.
const AWAY_SECONDS := 5.0
## A returning player gets the body back once what they say matches where the host has
## it: this close, and the same about being out.
const AGREE_METRES := 3.0

var _ctx: MatchContext
var _quiet: Dictionary[int, float] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx


## A state message arrived from this player.
func heard(player_id: int) -> void:
	_quiet[player_id] = 0.0


## Call every physics frame. Returns the players who have just been silent for too long
## while the round is live. It counts frames, not the clock on the wall, so a machine that
## was itself frozen doesn't wake up believing everybody else left.
func tick(delta: float) -> Array[int]:
	var gone: Array[int] = []
	if not _ctx.is_playing():
		return gone
	for id: int in _ctx.roster.all_members():
		if id == _ctx.local_id or _ctx.roster.is_bot(id):
			continue
		_quiet[id] = _quiet.get(id, 0.0) + delta
		if _quiet[id] >= AWAY_SECONDS:
			gone.append(id)
	return gone


## True if this state, from a player whose body a bot is running here, matches the body.
func agrees(entry: Dictionary) -> bool:
	var body: Combatant = _ctx.combatants.find(entry["id"])
	if body == null:
		return false
	var position: Vector3 = entry["position"]
	var out_here: bool = body.status == Combatant.Status.OUT
	return out_here == entry["out"] and body.global_position.distance_to(position) <= AGREE_METRES
