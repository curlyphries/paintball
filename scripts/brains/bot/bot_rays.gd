class_name BotRays
extends RefCounted
## The one ray every bot helper casts: a straight line against the world's walls and
## floors. Bodies and paint don't stop it.


## True if nothing solid is between two points.
static func is_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	return space.intersect_ray(query).is_empty()
