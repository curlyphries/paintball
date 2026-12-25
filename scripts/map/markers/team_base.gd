class_name TeamBase
extends Node3D
## A team's home. Child Marker3D nodes are spawn points: where the team starts a round,
## and where a tagged player comes back in a match set to "at your base".

@export var team_id: int = 0
## Metres from the centre that count as "inside the base".
@export var radius: float = 5.0


func spawn_transforms() -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for child: Node in get_children():
		if child is Marker3D:
			result.append((child as Marker3D).global_transform)
	if result.is_empty():
		result.append(global_transform)
	return result


func contains(position: Vector3) -> bool:
	var flat := Vector2(position.x - global_position.x, position.z - global_position.z)
	return flat.length() <= radius
