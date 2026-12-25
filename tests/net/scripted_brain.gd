extends Brain
## Stands in for a person in the net tests. It goes to and fro between the two
## bases along the navmesh and shoots at any enemy it can see nearby. It makes no attempt
## to be good. It exists so a player's own state, shots, tags and returns all cross the
## network with nobody at the controls.

const FIRE_RANGE := 24.0
const AIM_TURN_SPEED := 10.0

var ctx: MatchContext
var weapon_key: StringName = &"smg"
## Hold the trigger the whole time, enemy or not. The message budget test's worst case.
var spray: bool = false

var _equipped: bool = false
var _heading_out: bool = true


func think(delta: float, intent: CombatantIntent) -> void:
	intent.stop()
	if body == null or not body.is_in_play():
		return
	if not _equipped:
		_equipped = true
		intent.weapon_key = weapon_key
	var target: Combatant = _visible_enemy()
	if target != null:
		_shoot_at(target, intent, delta)
		return
	intent.look_pitch = 0.0
	body.navigator.go_to(_goal())
	if not body.navigator.steer(intent, delta):
		_heading_out = not _heading_out
	intent.fire = spray


func on_status_changed(status: Combatant.Status) -> void:
	if status == Combatant.Status.IN_PLAY:
		_heading_out = true


func _shoot_at(target: Combatant, intent: CombatantIntent, delta: float) -> void:
	var offset: Vector3 = target.chest_position() - body.eye_position()
	var wanted_yaw: float = Navigator.yaw_toward(body.global_position, target.global_position)
	var blend: float = clampf(AIM_TURN_SPEED * delta, 0.0, 1.0)
	intent.look_yaw = lerp_angle(intent.look_yaw, wanted_yaw, blend)
	intent.look_pitch = asin(clampf(offset.normalized().y, -1.0, 1.0))
	intent.fire = absf(angle_difference(intent.look_yaw, wanted_yaw)) < 0.15


## Where to walk: the other side's base on the way out, our own on the way back.
func _goal() -> Vector3:
	var wanted_team: int = body.team_id
	if _heading_out:
		for team_id: int in ctx.roster.team_ids():
			if team_id != body.team_id:
				wanted_team = team_id
	if ctx.map.has_base(wanted_team):
		return ctx.map.base_position(wanted_team)
	return Vector3.ZERO


func _visible_enemy() -> Combatant:
	var best: Combatant = null
	var best_distance: float = FIRE_RANGE
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	for other: Combatant in ctx.combatants.enemies_of_team(body.team_id):
		var distance: float = body.global_position.distance_to(other.global_position)
		if distance >= best_distance:
			continue
		var query := PhysicsRayQueryParameters3D.create(
			body.eye_position(), other.chest_position(), PhysicsLayers.WORLD
		)
		if space.intersect_ray(query).is_empty():
			best_distance = distance
			best = other
	return best
