class_name MatchContext
extends RefCounted
## Handed to everything spawned in a match. Ask this for what you need instead of
## reaching across the scene tree. It lives and dies with one match.

## The input-block reason used while a solo player's controller has dropped out.
const BLOCK_PAD_LOST := &"pad_lost"

var world: Node3D
var events: MatchEvents
var catalog: GameCatalog
var options: MatchOptions
var config: ModeConfig
var roster: TeamRoster
var scores: ScoreKeeper
var stats: MatchStats
var rules: ModeRules
var clock: MatchClock
var map: MapContract
var combatants := CombatantRegistry.new()
var loadouts := LoadoutBook.new()
var projectiles: ProjectileService
var paint: PaintService
var tags: TagAuthority
## Picks where a tagged body comes back in, and says whether another machine's claim to
## have come back somewhere is believable. Null where a test has none.
var returns: ReturnSpots
## One team captain per team id (a TeamCoordinator). Typed loosely so this file doesn't depend on
## bot code.
var coordinators: Dictionary[int, RefCounted] = {}
var rng := RandomNumberGenerator.new()
## True in solo play and for the room host. The host runs the bots.
var is_host: bool = true
## The combatant this machine's player controls, or -1 if nobody (bot-only matches).
var local_id: int = -1
var phase: MatchStage.Phase = MatchStage.Phase.WAITING
## Who the local player's camera is following while they are out, or -1 for nobody.
var spectating_id: int = -1

var _input_blockers: Dictionary[StringName, bool] = {}
var _default_returns: ReturnRules


func is_playing() -> bool:
	return phase == MatchStage.Phase.PLAYING


## Lets go of everything, so a finished match can be freed. Match calls this as it leaves.
func dispose() -> void:
	tags = null
	projectiles = null
	paint = null
	returns = null
	coordinators.clear()
	combatants.clear()
	loadouts = LoadoutBook.new()
	_input_blockers.clear()


## A menu calls this while it is open so the player doesn't walk or shoot behind it.
func block_input(reason: StringName, blocked: bool) -> void:
	if blocked:
		_input_blockers[reason] = true
	else:
		_input_blockers.erase(reason)


## True while a particular reason is blocking input, such as &"pad_lost".
func is_blocked_by(reason: StringName) -> bool:
	return _input_blockers.has(reason)


func is_input_blocked() -> bool:
	return not _input_blockers.is_empty()


## True if a tagged body on this team comes back at its own base in this match: the match
## was set up that way and the team has a base. False where it comes back somewhere new,
## and in modes where nobody comes back or nobody has a base.
func comes_back_at_base(team_id: int) -> bool:
	if rules == null or options == null or map == null or config == null:
		return false
	if rules.respawn_policy() == ModeConfig.RespawnPolicy.NONE or not config.is_team_mode():
		return false
	if options.when_tagged != MatchOptions.WhenTagged.AT_BASE:
		return false
	return map.has_base(team_id)


## The numbers for coming back in: the catalog's, or the usual ones where a test has no
## catalog.
func return_rules() -> ReturnRules:
	if catalog != null and catalog.returns != null:
		return catalog.returns
	if _default_returns == null:
		_default_returns = ReturnRules.new()
	return _default_returns


func local_combatant() -> Combatant:
	return combatants.find(local_id)


func local_team() -> int:
	return roster.team_of(local_id)


## The colour of paint a shooter leaves. Pass null for def to get the team colour.
func paint_color_for(shooter_id: int, def: WeaponDef) -> Color:
	if def != null and not options.team_paint:
		return def.paint_color
	return roster.team_color(roster.team_of(shooter_id))


## Called by a Combatant when its marker fires. Spawns the paintballs and tells everyone.
func report_shot(
	shooter: Combatant, def: WeaponDef, origin: Vector3, directions: PackedVector3Array
) -> void:
	# One trigger pull is one shot, however many paintballs it lets go.
	stats.record_shot_fired(shooter.id)
	projectiles.fire(shooter.id, def, origin, directions)
	events.shot_fired.emit(shooter.id, def.key, origin, directions)
