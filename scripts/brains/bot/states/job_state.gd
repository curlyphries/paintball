class_name BotJobState
extends BotState
## Nobody to shoot: the bot does its role's job. Walks to where the role wants it,
## waits there the way the role says, then asks again.

## Top the marker up when it is this empty and things are quiet.
const QUIET_RELOAD_FRACTION := 0.5
const SPRINT_MIN_DISTANCE := 5.0
const SCAN_ANGLE := 0.6
const SCAN_SPEED := 0.7
const MOVED_ON_DISTANCE := 1.0

var _arrived: bool = false
var _arrived_goal: Vector3 = Vector3.ZERO
var _hold_left: float = 0.0
var _scan_time: float = 0.0
var _scan_yaw: float = 0.0


func enter() -> void:
	_arrived = false
	_hold_left = 0.0


## True while the bot is standing at the spot its role gave it.
func is_waiting() -> bool:
	return _arrived


func tick(delta: float) -> StringName:
	var engage: StringName = engage_key()
	if engage != STAY:
		return engage
	if duck_key() != STAY:
		return REPOSITION
	if bb.percept.under_fire or bb.percept.has_heard:
		return INVESTIGATE
	_reload_if_quiet()
	var goal: Vector3 = bb.role.pick_objective(bb)
	bb.anchor = goal
	if _arrived:
		_wait(goal, delta)
	else:
		_walk(goal, delta)
	return STAY


func _walk(goal: Vector3, delta: float) -> void:
	bb.aim.relax(delta)
	var sprint: bool = (
		bb.role.def.sprint_to_objective and bb.distance_to(goal) > SPRINT_MIN_DISTANCE
	)
	match bb.motion.travel(goal, sprint, delta):
		BotMotion.Result.ARRIVED:
			_begin_wait(goal)
			bb.role.on_arrived(bb)
		BotMotion.Result.BLOCKED:
			# Can't get there. Treat here as the spot and let the role move things on.
			_begin_wait(goal)
			bb.role.on_blocked(bb)


func _begin_wait(goal: Vector3) -> void:
	_arrived = true
	_arrived_goal = goal
	_hold_left = bb.role.def.hold_seconds
	_scan_time = 0.0
	_scan_yaw = bb.role.facing_yaw(bb)


func _wait(goal: Vector3, delta: float) -> void:
	_hold_left -= delta
	if _hold_left <= 0.0 and goal.distance_to(_arrived_goal) > MOVED_ON_DISTANCE:
		_arrived = false
		return
	bb.intent.crouch = bb.role.wants_crouch()
	# Sweep the marker left and right so a waiting bot is watching, not frozen.
	_scan_time += delta
	var centre: float = bb.role.facing_yaw(bb) if bb.role.has_facing() else _scan_yaw
	bb.aim.face_yaw(centre + sin(_scan_time * SCAN_SPEED) * SCAN_ANGLE, delta)


func _reload_if_quiet() -> void:
	var def: WeaponDef = bb.weapon()
	if def == null or bb.percept.has_lead():
		return
	if float(bb.body.weapon_mount.ammo()) < float(def.magazine) * QUIET_RELOAD_FRACTION:
		bb.intent.reload = true
