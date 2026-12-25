class_name ReturnScene
extends RefCounted
## What the field looks like at the moment somebody comes back in, as plain values: the
## places on offer and everything that can spoil one. ReturnChooser reads it.

## Every place on offer.
var places: Array[Vector3] = []
## Where each enemy in play stands.
var enemies: Array[Vector3] = []
## Everybody in play, friend or foe, and every place handed out a moment ago.
var taken: Array[Vector3] = []
## The middle of each place nobody on this team ever comes back at: the other team's base.
var barred: Array[Vector3] = []
## How far each barred place reaches from its middle, in metres across the ground.
var barred_reach: Array[float] = []
## Where this player was tagged. Vector3.INF when nobody knows.
var tag_spot: Vector3 = Vector3.INF
## Asks whether the enemy at this place in enemies has a clear line to a place:
## func(enemy_index: int, place: Vector3) -> bool. Left empty, nobody sees anything.
var sees: Callable = Callable()


## Adds a place nobody on this team may come back at, and how far it reaches.
func bar(middle: Vector3, reach: float) -> void:
	barred.append(middle)
	barred_reach.append(reach)


## Metres from a place to the nearest enemy. INF with no enemy in play.
func nearest_enemy(place: Vector3) -> float:
	var best: float = INF
	for enemy: Vector3 in enemies:
		best = minf(best, enemy.distance_to(place))
	return best


## True if a place is inside one of the barred ones. slack shrinks each of them by that
## many metres, for a checker that has to allow for a step to the side.
func is_barred(place: Vector3, slack: float = 0.0) -> bool:
	for index: int in barred.size():
		if flat_distance(place, barred[index]) < barred_reach[index] - slack:
			return true
	return false


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
