class_name ReturnTally
extends RefCounted
## Counts what happens to a body just after it comes back in: how many of those lives end
## within a few seconds, how many were tagged almost at once, and how near the nearest
## enemy stood when they appeared. The pacing run prints it, one line a team.

## A life that ends this soon after coming back in was over before it began.
const SOON_SECONDS := 3.0
## A returner who tags somebody this soon appeared on top of them.
const AMBUSH_SECONDS := 3.0

## Lives that began by coming back in, by team.
var lives: Dictionary[int, int] = {}
## How many of those ended within SOON_SECONDS, by team.
var soon: Dictionary[int, int] = {}
## Tags a body made within AMBUSH_SECONDS of coming back in, by team.
var ambushes: Dictionary[int, int] = {}
## The nearest enemy at each return, in metres, one entry a return.
var nearest_enemy: PackedFloat32Array = []
## How many returns had an enemy with a clear line to the body.
var seen_returns: int = 0

var _ctx: MatchContext
var _elapsed: float = 0.0
var _back_at: Dictionary[int, float] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	ctx.events.combatant_back_in.connect(_on_back_in)
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.round_started.connect(_on_round_started)


## Call every physics frame while the match is being played.
func advance(elapsed: float) -> void:
	_elapsed = elapsed


## "Red 3 of 41 (7%) | Blue 2 of 44 (5%)": lives that ended soon after coming back.
func soon_line() -> String:
	var parts: PackedStringArray = []
	for team_id: int in _ctx.roster.team_ids():
		var count: int = lives.get(team_id, 0)
		var ended: int = soon.get(team_id, 0)
		parts.append(
			(
				"%s %d of %d (%d%%)"
				% [_ctx.roster.team_name(team_id), ended, count, _percent(ended, count)]
			)
		)
	return " | ".join(parts)


## The share of every return that ended soon, both sides together, as a whole percent.
func soon_percent() -> int:
	return _percent(_sum(soon), _sum(lives))


func total_lives() -> int:
	return _sum(lives)


func total_soon() -> int:
	return _sum(soon)


func total_ambushes() -> int:
	return _sum(ambushes)


## The middle one of the nearest-enemy distances, in metres. -1 with no returns.
func middle_nearest() -> float:
	if nearest_enemy.is_empty():
		return -1.0
	var sorted: Array[float] = []
	sorted.assign(nearest_enemy)
	sorted.sort()
	@warning_ignore("integer_division")
	return sorted[sorted.size() / 2]


## The smallest of the nearest-enemy distances, in metres. -1 with no returns.
func closest_nearest() -> float:
	var best: float = -1.0
	for metres: float in nearest_enemy:
		best = metres if best < 0.0 else minf(best, metres)
	return best


func _on_back_in(id: int, position: Vector3) -> void:
	var body: Combatant = _ctx.combatants.find(id)
	if body == null:
		return
	_back_at[id] = _elapsed
	lives[body.team_id] = lives.get(body.team_id, 0) + 1
	var nearest: float = INF
	var seen: bool = false
	for enemy: Combatant in _ctx.combatants.enemies_of_team(body.team_id):
		if not enemy.is_in_play():
			continue
		nearest = minf(nearest, enemy.global_position.distance_to(position))
		seen = seen or _has_clear_line(enemy.eye_position(), position + Vector3.UP * 1.0)
	if nearest < INF:
		nearest_enemy.append(nearest)
	if seen:
		seen_returns += 1


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	var victim: Combatant = _ctx.combatants.find(victim_id)
	if victim != null and _back_at.has(victim_id):
		if _elapsed - _back_at[victim_id] <= SOON_SECONDS:
			soon[victim.team_id] = soon.get(victim.team_id, 0) + 1
		_back_at.erase(victim_id)
	var shooter: Combatant = _ctx.combatants.find(shooter_id)
	if shooter != null and _back_at.has(shooter_id):
		if _elapsed - _back_at[shooter_id] <= AMBUSH_SECONDS:
			ambushes[shooter.team_id] = ambushes.get(shooter.team_id, 0) + 1


## A new round puts everybody in at once: those lives did not begin by coming back.
func _on_round_started(_number: int) -> void:
	_back_at.clear()


func _has_clear_line(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = _ctx.world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	return space.intersect_ray(query).is_empty()


func _sum(counts: Dictionary[int, int]) -> int:
	var total: int = 0
	for team_id: int in counts:
		total += counts[team_id]
	return total


func _percent(part: int, whole: int) -> int:
	return int(round(100.0 * float(part) / maxf(float(whole), 1.0)))
