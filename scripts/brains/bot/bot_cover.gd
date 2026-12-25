class_name BotCover
extends RefCounted
## Finds a spot near a bot that a threat can't see. Casts a handful of rays when a bot
## decides to duck, so states don't have to.

const NO_COVER := Vector3.INF
## Which ways the bot looks for cover, in degrees off "straight away from the threat".
## Sideways and a little back first: that is where a bot can pop out of again. Each is
## tried to the left and to the right, in a coin-toss order. Never by compass direction:
## on a mirrored map that had one team trying "sideways and forward" first and the other
## "straight back" first. Nobody showed that it cost either team tags, but the two
## sides of a mirrored map should play by the same rule.
const ANGLES_DEG: Array[float] = [72.0, 36.0, 0.0, 108.0]
const RADII: Array[float] = [3.0, 5.5, 8.0]
## The top of a crouching body, which is what has to be hidden.
const HIDE_HEIGHT := 1.0
const WALK_HEIGHT := 0.9
const THREAT_EYE_HEIGHT := 1.5
## The shooter won't stand still, so cover has to hide the bot from a few steps
## either side of where the shooter is now.
const THREAT_SIDESTEP := 2.5

var _body: Combatant
var _rng: RandomNumberGenerator


## rng is the match's own, so a seeded match plays out the same way twice.
func setup(body: Combatant, rng: RandomNumberGenerator = null) -> void:
	_body = body
	_rng = rng if rng != null else RandomNumberGenerator.new()


## The nearest spot the bot can walk straight to that the threat has no line to.
## max_radius limits how far the bot is willing to run for it.
func find(threat: Vector3, max_radius: float = INF) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var here: Vector3 = _body.global_position
	var threat_eye: Vector3 = threat + Vector3.UP * THREAT_EYE_HEIGHT
	var away := Vector3(here.x - threat.x, 0.0, here.z - threat.z).normalized()
	if away == Vector3.ZERO:
		away = Vector3.BACK
	for radius: float in RADII:
		if radius > max_radius:
			break
		for offset: Vector3 in _directions(away):
			var spot: Vector3 = here + offset * radius
			if _is_good(space, here, spot, threat_eye):
				return spot
	return NO_COVER


## The flat directions to try, in order, measured from "straight away from the threat".
## Cover is not found by running at the person shooting, so none of them points that way.
func _directions(away: Vector3) -> Array[Vector3]:
	var directions: Array[Vector3] = []
	for degrees: float in ANGLES_DEG:
		var angle: float = deg_to_rad(degrees)
		if is_zero_approx(angle):
			directions.append(away)
			continue
		var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
		directions.append(away.rotated(Vector3.UP, angle * side))
		directions.append(away.rotated(Vector3.UP, -angle * side))
	return directions


func _is_good(
	space: PhysicsDirectSpaceState3D, here: Vector3, spot: Vector3, threat_eye: Vector3
) -> bool:
	var head: Vector3 = spot + Vector3.UP * HIDE_HEIGHT
	var across: Vector3 = (threat_eye - head).cross(Vector3.UP)
	across = (
		across.normalized() * THREAT_SIDESTEP if across.length_squared() > 0.01 else Vector3.ZERO
	)
	for shift: float in [0.0, -1.0, 1.0]:
		if BotRays.is_clear(space, threat_eye + across * shift, head):
			return false
	if not BotRays.is_clear(
		space, here + Vector3.UP * WALK_HEIGHT, spot + Vector3.UP * WALK_HEIGHT
	):
		return false
	# There has to be floor there, not the edge of a platform.
	if BotRays.is_clear(space, spot + Vector3.UP * WALK_HEIGHT, spot + Vector3.DOWN * 0.6):
		return false
	# And floor the bot can walk on and away from: not the gap behind a boulder, where a
	# body can wedge itself in for good.
	return Navigator.is_on_mesh(_body.get_world_3d(), spot)
