class_name DefendPoint
extends Marker3D
## A post for a Defender bot. It stands here and faces the way the marker's -Z points.

@export var team_id: int = 0
## Overwatch bots only take posts flagged as high ground.
@export var high_ground: bool = false


func facing_yaw() -> float:
	return global_rotation.y
