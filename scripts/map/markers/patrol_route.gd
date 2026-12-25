class_name PatrolRoute
extends Node3D
## A loop for a Roamer bot. Child Marker3D nodes are the stops, in tree order.

@export var team_id: int = 0


func stops() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for child: Node in get_children():
		if child is Marker3D:
			result.append((child as Marker3D).global_position)
	return result
