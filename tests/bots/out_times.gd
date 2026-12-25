class_name OutTimes
extends RefCounted
## Times how long each tagged body stays out, for the bots-only runs. In a mode that
## brings tagged bodies back, a bot is out for the mode's wait and no longer. One that is
## out for longer was left stuck out, and the soak fails on it.

## A body out this much longer than the mode's wait was left out. Bots are never held
## ready the way a person is, so a frame or two over is all it should ever be.
const SLACK_SECONDS := 1.0

## How many times somebody was tagged, and how many times somebody came back in.
var tagged: int = 0
var came_back: int = 0
## The longest anybody was out, in seconds.
var longest: float = 0.0
## How many times a body was out for longer than the wait and the slack. Should stay at
## zero.
var left_out: int = 0
## One line for each of those: who, where and when.
var lines: PackedStringArray = []

var _ctx: MatchContext
## Bodies that are out right now: seconds each has been out.
var _out_for: Dictionary[int, float] = {}
## Bodies already counted as left out this time round, so each is counted once.
var _counted: Dictionary[int, bool] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.combatant_back_in.connect(_on_back_in)


## Call every physics frame while the match is being played.
func advance(delta: float, elapsed: float) -> void:
	var limit: float = _ctx.config.respawn_seconds + SLACK_SECONDS
	for id: int in _out_for.keys():
		var body: Combatant = _ctx.combatants.find(id)
		if body == null or body.status != Combatant.Status.OUT:
			# A new round put everybody back on their feet without a word about it.
			_forget(id)
			continue
		_out_for[id] += delta
		longest = maxf(longest, _out_for[id])
		if _comes_back() and _out_for[id] > limit and not _counted.has(id):
			_counted[id] = true
			left_out += 1
			lines.append(
				(
					"%s (id %d) left out for more than %.1f s at t=%ds, tagged at %s"
					% [
						body.display_name,
						id,
						limit,
						int(elapsed),
						body.global_position.snapped(Vector3.ONE * 0.1)
					]
				)
			)


## How many bodies are out at this moment.
func out_now() -> int:
	return _out_for.size()


## "tagged=41 came_back=39 out_now=2 longest_out=3.0 s left_out=0"
func line() -> String:
	return (
		"tagged=%d came_back=%d out_now=%d longest_out=%.1f s left_out=%d"
		% [tagged, came_back, out_now(), longest, left_out]
	)


## False in a mode where a tagged body stays out until the next round.
func _comes_back() -> bool:
	return _ctx.rules.respawn_policy() != ModeConfig.RespawnPolicy.NONE


func _forget(id: int) -> void:
	_out_for.erase(id)
	_counted.erase(id)


func _on_tagged(victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	tagged += 1
	_out_for[victim_id] = 0.0
	_counted.erase(victim_id)


func _on_back_in(id: int, _position: Vector3) -> void:
	if _out_for.has(id):
		came_back += 1
	_forget(id)
