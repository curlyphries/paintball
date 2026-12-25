class_name BotBlackboard
extends RefCounted
## Everything one bot's states and role share: its body, its senses, its helpers and
## the few facts more than one state needs.

## Fight from a little inside the marker's reach so a step back doesn't end the fight.
const APPROACH_FRACTION := 0.9
## Once shooting, the target may drift this far past the range before the bot follows.
const RANGE_SLACK := 1.15
const COMFORT_FRACTION := 0.75
const COMFORT_MAX := 12.0
## How long a bot that can't close with its target stands and fights from where it is.
const HOLD_GROUND_SECONDS := 4.0
## How far ahead a sidestep is checked for walking into an enemy base, in metres.
const SIDESTEP_LOOK_AHEAD := 1.0

var ctx: MatchContext
var body: Combatant
var intent: CombatantIntent
var profile: BotProfile
## The job this bot was given at the start. role is what it is doing now.
var role_def: BotRoleDef
var role: BotRole
var coordinator: TeamCoordinator
var percept := BotPercept.new()
var aim := BotAim.new()
var motion := BotMotion.new()
var cover := BotCover.new()
var footing := BotFooting.new()
## Seconds this bot has been thinking. Its own clock, so nothing here reads the wall time.
var now: float = 0.0
var accuracy: float = 0.55
var reaction: float = 0.75
## Where the bot first stood. Stands in for a base on maps that have none.
var spawn_position: Vector3 = Vector3.ZERO
## Where the role wants the bot. Chases are measured from here.
var anchor: Vector3 = Vector3.ZERO
var last_reposition_at: float = -100.0
## Until this time the bot fights from where it stands, out to the profile's engage range.
var hold_ground_until: float = 0.0
## Until this time the bot won't try to walk to its target (the way was blocked).
var no_chase_until: float = 0.0
## Cover the shoot state picked out for the next duck, or BotCover.NO_COVER.
var cover_spot: Vector3 = BotCover.NO_COVER
## Set by a state that wants the next look-around to go straight to the spot, with no
## waiting and watching first. The investigate state clears it.
var push_now: bool = false


func setup(
	p_ctx: MatchContext, p_body: Combatant, p_profile: BotProfile, p_role_def: BotRoleDef
) -> void:
	ctx = p_ctx
	body = p_body
	intent = p_body.intent
	profile = p_profile
	role_def = p_role_def
	accuracy = profile.roll_accuracy(ctx.rng)
	reaction = profile.roll_reaction(ctx.rng)
	coordinator = TeamCoordinator.for_team(ctx, body.team_id)
	spawn_position = body.global_position
	anchor = spawn_position
	aim.setup(body, ctx, profile, accuracy)
	footing.setup(body)
	motion.setup(body, ctx, footing)
	cover.setup(body, ctx.rng)


func weapon() -> WeaponDef:
	return body.weapon_mount.current


## How far this bot likes to shoot from with the marker in its hands.
func shoot_range() -> float:
	var def: WeaponDef = weapon()
	if def == null:
		return profile.engage_range
	return minf(def.good_range_max, profile.engage_range)


func distance_to(position: Vector3) -> float:
	return body.global_position.distance_to(position)


func is_holding_ground() -> bool:
	return now < hold_ground_until


## Close enough to start shooting.
func in_range(target: Combatant) -> bool:
	var distance: float = distance_to(target.global_position)
	if distance <= shoot_range():
		return true
	return is_holding_ground() and distance <= profile.engage_range


## Still close enough to keep shooting. A little more forgiving than in_range.
func in_range_loose(target: Combatant) -> bool:
	var distance: float = distance_to(target.global_position)
	if distance <= shoot_range() * RANGE_SLACK:
		return true
	return is_holding_ground() and distance <= profile.engage_range


## Where to stand to shoot at a target: inside range, outside enemy bases.
func approach_point(target: Combatant) -> Vector3:
	var theirs: Vector3 = target.global_position
	var back := Vector3(body.global_position.x - theirs.x, 0.0, body.global_position.z - theirs.z)
	if back.length_squared() < 0.01:
		back = Vector3.FORWARD
	var point: Vector3 = theirs + back.normalized() * shoot_range() * APPROACH_FRACTION
	return keep_out(point)


## True if the bot may walk to where it could shoot this target from: not past its
## role's leash, not into an enemy base and not down a way it just found blocked.
func can_chase(target: Combatant) -> bool:
	if now < no_chase_until:
		return false
	var point: Vector3 = approach_point(target)
	if BotField.flat_distance(point, target.global_position) > shoot_range():
		return false
	if role is HunterRole:
		return true
	# How far off a bot bothers with somebody it can see is the difficulty's own number.
	if distance_to(target.global_position) > shoot_range() * profile.chase_notice_factor:
		return false
	return BotField.flat_distance(point, anchor) <= role.def.chase_distance


## Moves a spot out of the no-go ring round an enemy base, where tagged players come
## back in. Nobody waits in there. Only a hunter goes in, and only after an enemy it
## has word of in there right now: a camper, never an empty base.
func keep_out(point: Vector3) -> Vector3:
	if _may_enter_enemy_base():
		return point
	# To this bot's side of the ring: it must not cut across their base to get there.
	return BotField.keep_out_of_enemy_bases(ctx, body.team_id, point, body.global_position)


## True if this bot has word of an enemy inside an enemy base's ring right now: one it
## sees or has just lost sight of, one shooting at it, one a teammate called out, or
## one the team can hear shooting from in there.
func knows_enemy_in_base() -> bool:
	if percept.sees_target() and _in_enemy_base(percept.best_target.global_position):
		return true
	if percept.under_fire and _in_enemy_base(percept.threat_position):
		return true
	if percept.has_last_known and _in_enemy_base(percept.last_known_position):
		return true
	for position: Vector3 in coordinator.intel.known_positions(body.id):
		if _in_enemy_base(position):
			return true
	return false


## True if stepping this way would take the bot deeper into an enemy base's ring. For
## moves a state makes by hand (a sidestep, backing off), which have no goal for
## keep_out to move. local_move is x to the right and y forward of where the bot looks.
func heads_into_enemy_base(local_move: Vector2) -> bool:
	if local_move.length_squared() < 0.01:
		return false
	var forward: Vector3 = BotFooting.direction_for(intent.look_yaw)
	var right: Vector3 = forward.cross(Vector3.UP)
	var step: Vector3 = (right * local_move.x + forward * local_move.y).normalized()
	var here: Vector3 = body.global_position
	var ahead: Vector3 = here + step * SIDESTEP_LOOK_AHEAD
	return not _may_enter_enemy_base() and _depth_in_enemy_base(ahead) > _depth_in_enemy_base(here)


## True if a spot is inside the role's leash.
func in_leash(position: Vector3) -> bool:
	return BotField.flat_distance(position, anchor) <= role.def.chase_distance


func _in_enemy_base(position: Vector3) -> bool:
	return BotField.in_enemy_base(ctx, body.team_id, position)


func _may_enter_enemy_base() -> bool:
	return role is HunterRole and knows_enemy_in_base()


## How far inside an enemy base's ring a spot is, in metres. Zero outside it.
func _depth_in_enemy_base(position: Vector3) -> float:
	var out: Vector3 = BotField.keep_out_of_enemy_bases(ctx, body.team_id, position)
	return BotField.flat_distance(out, position)


func needs_reload() -> bool:
	return body.weapon_mount.is_reloading() or body.weapon_mount.ammo() <= 0


## Nearer than this the bot backs off: the marker's own minimum, or a good part of
## its range, because up close everybody gets tagged.
func too_close_distance() -> float:
	var def: WeaponDef = weapon()
	var marker_min: float = 0.0 if def == null else def.good_range_min
	return maxf(marker_min, minf(shoot_range() * COMFORT_FRACTION, COMFORT_MAX))


## True while this bot should press: its side has the numbers or the round is running
## out, and its difficulty lets bots come after you at all (an Easy bot never does).
## A bot that presses stays out of cover and shoots, and goes after anybody who hides.
func presses() -> bool:
	return profile.push_chance > 0.0 and coordinator.is_pressing()


## Stand and fight for a few seconds instead of closing in.
func hold_ground() -> void:
	hold_ground_until = maxf(hold_ground_until, now + HOLD_GROUND_SECONDS)
