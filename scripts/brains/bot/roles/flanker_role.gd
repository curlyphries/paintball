class_name FlankerRole
extends RoamerRole
## A roamer that goes the long way round: it takes the route furthest from where
## teammates last saw the other side.

const FLANK_POOL := &"flank_lane"
const FLANK_SIDES: Array[float] = [-0.45, 0.45]


func label() -> String:
	return "Flanker"


func _lane_pool() -> StringName:
	return FLANK_POOL


func _lane_sides() -> Array[float]:
	return FLANK_SIDES


func _route_order(bb: BotBlackboard, routes: Array[PackedVector3Array]) -> Array[int]:
	var scores: Array[float] = []
	for route: PackedVector3Array in routes:
		scores.append(_route_score(bb, route))
	return _best_first(scores)


func _lane_order(bb: BotBlackboard, home: Vector3, enemy: Vector3) -> Array[int]:
	var scores: Array[float] = []
	for side: float in FLANK_SIDES:
		var length: float = BotField.flat_distance(home, enemy)
		var middle := PackedVector3Array([BotField.lane_point(home, enemy, 0.5, side * length)])
		scores.append(_route_score(bb, middle))
	return _best_first(scores)


## How far a route keeps from the last enemy sighting. With no sighting yet, how
## far it swings out from the straight line between the bases.
func _route_score(bb: BotBlackboard, route: PackedVector3Array) -> float:
	var seen: Vector3 = bb.coordinator.intel.last_enemy_position()
	if seen != TeamIntel.NO_POSITION:
		var nearest: float = INF
		for stop: Vector3 in route:
			nearest = minf(nearest, BotField.flat_distance(stop, seen))
		return nearest
	var home: Vector3 = BotField.home(bb.ctx, bb.body.team_id, bb.spawn_position)
	var enemy: Vector3 = BotField.enemy_home(bb.ctx, bb.body.team_id, home)
	var axis := Vector3(enemy.x - home.x, 0.0, enemy.z - home.z).normalized()
	var widest: float = 0.0
	for stop: Vector3 in route:
		var from_home := Vector3(stop.x - home.x, 0.0, stop.z - home.z)
		widest = maxf(widest, (from_home - axis * from_home.dot(axis)).length())
	# A coin toss between equally wide routes, so both flanks get used over a match.
	return widest + bb.ctx.rng.randf_range(0.0, 1.0)


static func _best_first(scores: Array[float]) -> Array[int]:
	var order: Array[int] = []
	for index: int in scores.size():
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool: return scores[a] > scores[b])
	return order
