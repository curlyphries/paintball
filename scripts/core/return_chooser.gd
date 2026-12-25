class_name ReturnChooser
extends RefCounted
## Picks the place a tagged player comes back in at. A place is thrown out if it is too
## near an enemy, in an enemy's line of sight, in the other team's base, where this player
## was just tagged, or taken. When no place passes, the rules are let go one at a time,
## always in the same order, and the place furthest from every enemy is taken. A body is
## always given a place.

## What is asked of a place, the whole list first. Each line lets go of one more rule.
enum Level {
	## Every rule.
	EVERYTHING,
	## The spot this player was just tagged at will do.
	TAG_SPOT,
	## A place an enemy can see will do.
	IN_SIGHT,
	## Half the safe distance from an enemy will do.
	HALF_DISTANCE,
	## Any distance from an enemy will do.
	ANY_DISTANCE,
	## A place somebody is standing on will do. Whoever gets one steps to the side.
	TAKEN,
	## The other team's base will do. Only a map with nowhere else at all gets this far,
	## so no machine ever expects it of an honest player.
	BARRED,
}

## How many rules the last pick had to let go of. Level.EVERYTHING when none.
var relaxed: Level = Level.EVERYTHING

var _rules: ReturnRules
var _scene: ReturnScene
## Place index to whether an enemy sees it, so no line is looked along twice in one pick.
var _seen: Dictionary[int, bool] = {}


func _init(rules: ReturnRules) -> void:
	_rules = rules


## Which of the scene's places to come back at, or -1 if it has none. A pick that every
## rule allows is a random one of those. A pick that had to let a rule go is the place
## furthest from every enemy.
func pick(scene: ReturnScene, rng: RandomNumberGenerator) -> int:
	_scene = scene
	_seen.clear()
	relaxed = Level.EVERYTHING
	var chosen: int = -1
	for level: int in Level.size():
		var passing: Array[int] = _passing(level as Level)
		if passing.is_empty():
			continue
		relaxed = level as Level
		if level == Level.EVERYTHING:
			chosen = passing[rng.randi_range(0, passing.size() - 1)]
		else:
			chosen = _furthest(passing, rng)
		break
	_scene = null
	return chosen


func _passing(level: Level) -> Array[int]:
	var passing: Array[int] = []
	for index: int in _scene.places.size():
		if _passes(index, level):
			passing.append(index)
	return passing


## The cheap rules first, the line of sight last: that one is asked of the physics.
func _passes(index: int, level: Level) -> bool:
	var place: Vector3 = _scene.places[index]
	if level < Level.BARRED and _scene.is_barred(place):
		return false
	if level < Level.TAKEN and _is_taken(place):
		return false
	if _scene.nearest_enemy(place) < _safe_distance(level):
		return false
	if level < Level.TAG_SPOT and _is_tag_spot(place):
		return false
	return level >= Level.IN_SIGHT or not _is_seen(index)


func _safe_distance(level: Level) -> float:
	if level >= Level.ANY_DISTANCE:
		return 0.0
	if level == Level.HALF_DISTANCE:
		return _rules.enemy_distance * 0.5
	return _rules.enemy_distance


func _is_taken(place: Vector3) -> bool:
	for other: Vector3 in _scene.taken:
		if other.distance_to(place) < _rules.crowd_distance:
			return true
	return false


func _is_tag_spot(place: Vector3) -> bool:
	if _scene.tag_spot == Vector3.INF:
		return false
	return _scene.tag_spot.distance_to(place) < _rules.tag_spot_distance


func _is_seen(index: int) -> bool:
	if _seen.has(index):
		return _seen[index]
	var seen: bool = false
	var place: Vector3 = _scene.places[index]
	if _scene.sees.is_valid():
		for enemy: int in _scene.enemies.size():
			if _scene.enemies[enemy].distance_to(place) > _rules.sight_distance:
				continue
			if _scene.sees.call(enemy, place):
				seen = true
				break
	_seen[index] = seen
	return seen


## The place furthest from its nearest enemy. Places that are level (nobody is in play to
## be far from) are picked between at random.
func _furthest(passing: Array[int], rng: RandomNumberGenerator) -> int:
	var best: Array[int] = []
	var best_distance: float = -1.0
	for index: int in passing:
		var distance: float = minf(_scene.nearest_enemy(_scene.places[index]), 100000.0)
		if distance > best_distance + 0.01:
			best_distance = distance
			best = [index]
		elif absf(distance - best_distance) <= 0.01:
			best.append(index)
	return best[rng.randi_range(0, best.size() - 1)]
