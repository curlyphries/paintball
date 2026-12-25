class_name DefenderRole
extends BotRole
## Holds a post on its own side of the map and watches the way the post points. It
## likes the posts nearest the fight (where the other side was last seen, or the middle
## of the map before anybody has been), so a tower by the middle gets used and a post
## at the back of the base mostly does not. Moves to a different post every so often
## so it isn't a statue.

const POST_POOL := &"post"
const FALLBACK_POOL := &"fallback_post"
## With no DefendPoint markers a defender stands this far in front of its base.
const FALLBACK_NEAR := 6.0
const FALLBACK_FAR := 10.0
const FALLBACK_SIDES: Array[float] = [0.0, -7.0, 7.0]
## How loosely "nearest the fight" is taken, in metres. A post up to this much further
## off can still be picked first, so a defender is not always found in the same place.
const POST_PICK_SPREAD := 12.0

var _has_post: bool = false
var _post: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _marked_index: int = -1
var _fallback_index: int = -1
var _rotate_at: float = 0.0
var _arrived: bool = false


func label() -> String:
	return "Defender"


func pick_objective(bb: BotBlackboard) -> Vector3:
	if not _has_post or (_arrived and bb.now >= _rotate_at):
		_choose_post(bb)
	return _post


func on_arrived(bb: BotBlackboard) -> void:
	if not _arrived:
		_arrived = true
		_rotate_at = _next_rotation(bb)


func has_facing() -> bool:
	return true


func facing_yaw(_bb: BotBlackboard) -> float:
	return _yaw


func wants_crouch() -> bool:
	return def.crouch_at_post


func release(bb: BotBlackboard) -> void:
	super.release(bb)
	_has_post = false
	_marked_index = -1
	_fallback_index = -1


## Overwatch narrows this to high ground.
func _accepts(_point: DefendPoint) -> bool:
	return true


func _choose_post(bb: BotBlackboard) -> void:
	_rotate_at = _next_rotation(bb)
	if _claim_marked(bb):
		_arrived = false
		_has_post = true
		return
	if _has_post and _marked_index >= 0:
		# Every other post is taken, so this one is kept.
		return
	_claim_fallback(bb)
	_arrived = false
	_has_post = true


## When to move to another post: the role's own pause, so no two bots keep time.
func _next_rotation(bb: BotBlackboard) -> float:
	return bb.now + bb.ctx.rng.randf_range(def.post_rotate_min_seconds, def.post_rotate_max_seconds)


## Takes a free DefendPoint other than the one it holds. False if there is none to take.
func _claim_marked(bb: BotBlackboard) -> bool:
	var points: Array[DefendPoint] = bb.ctx.map.defend_points(bb.body.team_id)
	var order: Array[int] = []
	for index: int in _posts_nearest_the_fight(bb, points):
		if index != _marked_index and _accepts(points[index]):
			order.append(index)
	var taken: int = bb.coordinator.claim_first_free(bb.body.id, POST_POOL, order)
	if taken < 0:
		return false
	bb.coordinator.release(bb.body.id, FALLBACK_POOL)
	_marked_index = taken
	_fallback_index = -1
	_post = points[taken].global_position
	_yaw = points[taken].facing_yaw()
	return true


## Post indices, the ones nearest the fight first. The fight is where the team last saw
## the other side, or the middle of the map if it has not seen them yet.
func _posts_nearest_the_fight(bb: BotBlackboard, points: Array[DefendPoint]) -> Array[int]:
	var front: Vector3 = bb.coordinator.intel.last_enemy_position()
	if front == TeamIntel.NO_POSITION:
		front = bb.ctx.map.middle()
	var order: Array[int] = []
	var scores: Dictionary[int, float] = {}
	for index: int in points.size():
		if not is_instance_valid(points[index]):
			continue
		var distance: float = BotField.flat_distance(points[index].global_position, front)
		scores[index] = distance + bb.ctx.rng.randf_range(0.0, POST_PICK_SPREAD)
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool: return scores[a] < scores[b])
	return order


## No markers to use: stand a little in front of the base, looking at the other end.
func _claim_fallback(bb: BotBlackboard) -> void:
	var team_id: int = bb.body.team_id
	var home: Vector3 = BotField.home(bb.ctx, team_id, bb.spawn_position)
	var enemy: Vector3 = BotField.enemy_home(bb.ctx, team_id, home)
	var order: Array[int] = []
	for index: int in BotRole.shuffled(FALLBACK_SIDES.size(), bb.ctx.rng):
		if index != _fallback_index:
			order.append(index)
	var slot: int = bb.coordinator.claim_first_free(bb.body.id, FALLBACK_POOL, order)
	if slot < 0:
		slot = posmod(bb.body.id, FALLBACK_SIDES.size())
	_fallback_index = slot
	_marked_index = -1
	var forward: float = bb.ctx.rng.randf_range(FALLBACK_NEAR, FALLBACK_FAR)
	var length: float = maxf(BotField.flat_distance(home, enemy), 1.0)
	_post = BotField.lane_point(home, enemy, minf(forward / length, 0.45), FALLBACK_SIDES[slot])
	_post = BotField.keep_out_of_enemy_bases(bb.ctx, team_id, _post)
	_yaw = Navigator.yaw_toward(_post, enemy)
