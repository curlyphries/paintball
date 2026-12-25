class_name HudTargetFinder
extends RefCounted
## Finds who the crosshair is resting on, with one ray from the camera that walls stop.

const RANGE_METRES := 45.0
const MASK := PhysicsLayers.WORLD | PhysicsLayers.COMBATANT


## The combatant in play under the crosshair and in plain sight of viewer, or null. Call it
## from a physics frame.
static func under_crosshair(camera: Camera3D, viewer: Combatant) -> Combatant:
	if camera == null or viewer == null or not camera.is_inside_tree():
		return null
	var from: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	# A camera behind the shoulder starts further back, so reach that much further.
	var reach: float = RANGE_METRES + from.distance_to(viewer.eye_position())
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * reach, MASK)
	query.exclude = [viewer.get_rid()]
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var found: Combatant = hit["collider"] as Combatant
	if found == null or not found.is_in_play():
		return null
	if found.global_position.distance_to(viewer.global_position) > RANGE_METRES:
		return null
	return found
