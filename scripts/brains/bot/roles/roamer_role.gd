class_name RoamerRole
extends BotRole
## Runs a loop of stops, pausing at each. Uses a PatrolRoute if the map has one, a
## lane between the two bases if it doesn't, and plain wandering in free-for-all.
## When a teammate calls out the other side, it skips to the stop on its own loop that
## is nearest them, so it stays in its lane but does not walk away from the fight.

const ROUTE_POOL := &"route"
const LANE_POOL := &"lane"
## Sideways offset of each fallback lane, as a share of the distance between bases.
const LANE_SIDES: Array[float] = [0.0, -0.3, 0.3]
const LANE_WIDTH_MIN := 5.0
const LANE_WIDTH_MAX := 13.0
const WANDER_STOPS := 4
const WANDER_RADIUS := 14.0
## A callout this fresh is worth changing course for, in seconds.
const FRESH_CALLOUT_SECONDS := 2.0
## After changing course for one, the bot keeps to its loop for this long.
const REROUTE_GAP_SECONDS := 10.0

var _stops := PackedVector3Array()
var _index: int = 0
## Team time this bot last changed course for a callout.
var _rerouted_at: float = -100.0


func label() -> String:
	return "Roamer"


func pick_objective(bb: BotBlackboard) -> Vector3:
	if _stops.is_empty():
		_choose_route(bb)
	if _answers_callouts():
		_head_for_the_fight(bb)
	return _stops[_index]


func on_arrived(bb: BotBlackboard) -> void:
	if _stops.is_empty():
		return
	_index = (_index + 1) % _stops.size()
	if _index == 0 and not bb.ctx.config.is_team_mode():
		# A lone wolf picks a new loop each lap so it isn't predictable.
		_stops = PackedVector3Array()


func release(bb: BotBlackboard) -> void:
	super.release(bb)
	_stops = PackedVector3Array()
	_index = 0


## True for a role that skips along its loop toward a fresh callout. A hunter goes
## straight to the callout instead.
func _answers_callouts() -> bool:
	return true


## Skips to the stop on this bot's loop nearest where the other side was just seen.
func _head_for_the_fight(bb: BotBlackboard) -> void:
	if not bb.ctx.config.is_team_mode():
		return
	var intel: TeamIntel = bb.coordinator.intel
	var seen_at: float = intel.last_report_at()
	if seen_at < 0.0 or intel.now() - seen_at > FRESH_CALLOUT_SECONDS:
		return
	if intel.now() - _rerouted_at < REROUTE_GAP_SECONDS:
		return
	_rerouted_at = intel.now()
	_index = _nearest_stop(intel.last_enemy_position())


## Route indices, best first. Flankers reorder this.
func _route_order(bb: BotBlackboard, routes: Array[PackedVector3Array]) -> Array[int]:
	return BotRole.shuffled(routes.size(), bb.ctx.rng)


func _lane_pool() -> StringName:
	return LANE_POOL


func _lane_sides() -> Array[float]:
	return LANE_SIDES


## Lane indices, best first. Flankers reorder this.
func _lane_order(bb: BotBlackboard, _home: Vector3, _enemy: Vector3) -> Array[int]:
	return BotRole.shuffled(_lane_sides().size(), bb.ctx.rng)


func _choose_route(bb: BotBlackboard) -> void:
	var team_id: int = bb.body.team_id
	var routes: Array[PackedVector3Array] = bb.ctx.map.patrol_routes(team_id)
	if not routes.is_empty():
		var taken: int = bb.coordinator.claim_first_free(
			bb.body.id, ROUTE_POOL, _route_order(bb, routes)
		)
		if taken < 0:
			taken = posmod(bb.body.id, routes.size())
		_stops = routes[taken]
	elif bb.ctx.config.is_team_mode():
		_stops = _lane_stops(bb)
	else:
		_stops = _wander_stops(bb)
	for index: int in _stops.size():
		_stops[index] = BotField.keep_out_of_enemy_bases(bb.ctx, team_id, _stops[index])
	_index = _nearest_stop(bb.body.global_position)


## Out along one lane and back: near home, the middle, short of their base, the middle.
func _lane_stops(bb: BotBlackboard) -> PackedVector3Array:
	var team_id: int = bb.body.team_id
	var home: Vector3 = BotField.home(bb.ctx, team_id, bb.spawn_position)
	var enemy: Vector3 = BotField.enemy_home(bb.ctx, team_id, home)
	var sides: Array[float] = _lane_sides()
	var lane: int = bb.coordinator.claim_first_free(
		bb.body.id, _lane_pool(), _lane_order(bb, home, enemy)
	)
	if lane < 0:
		lane = posmod(bb.body.id, sides.size())
	var length: float = BotField.flat_distance(home, enemy)
	var width: float = clampf(absf(sides[lane]) * length, LANE_WIDTH_MIN, LANE_WIDTH_MAX * 1.4)
	var side: float = signf(sides[lane]) * width
	return PackedVector3Array(
		[
			BotField.lane_point(home, enemy, 0.2, side * 0.5),
			BotField.lane_point(home, enemy, 0.5, side),
			BotField.lane_point(home, enemy, 0.8, side * 0.6),
			BotField.lane_point(home, enemy, 0.5, side * 0.5),
		]
	)


## Free-for-all has no "their end", so walk between a few spawn points.
func _wander_stops(bb: BotBlackboard) -> PackedVector3Array:
	var spawns: Array[Vector3] = bb.ctx.map.free_spawns()
	var stops := PackedVector3Array()
	if spawns.size() >= 2:
		for index: int in BotRole.shuffled(spawns.size(), bb.ctx.rng):
			if stops.size() < WANDER_STOPS:
				stops.append(spawns[index])
		return stops
	for step: int in WANDER_STOPS:
		var angle: float = bb.ctx.rng.randf_range(0.0, TAU)
		var reach: float = bb.ctx.rng.randf_range(WANDER_RADIUS * 0.4, WANDER_RADIUS)
		stops.append(bb.spawn_position + Vector3(cos(angle), 0.0, sin(angle)) * reach)
	return stops


func _nearest_stop(from: Vector3) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in _stops.size():
		var distance: float = BotField.flat_distance(from, _stops[index])
		if distance < best_distance:
			best_distance = distance
			best = index
	return best
