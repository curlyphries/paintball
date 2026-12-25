class_name HunterRole
extends RoamerRole
## Goes and finds the other side: wherever a teammate last saw one of them, and
## failing that the middle of the map, their end, then everywhere else, coming back
## through the middle between stops. Bots switch to this when
## their team has had nobody to shoot at for a while, so nobody can sit a round out
## or camp their base in peace. A hunter is off the leash: it chases whoever it sees.
## It still keeps out of an enemy base nobody is known to be in.

const SPAWN_STOPS := 3
## The key of the hunter's own BotRoleDef (data/bots/role_hunter.tres).
const DEF_KEY := &"hunter"
## Only used until data/catalog.tres lists role_hunter.tres: the leash of a hunter
## built in code from the roamer's numbers. Longer than any map, so it is off the leash.
const UNLISTED_LEASH := 200.0

## Team time of the sighting this bot last walked to. Newer ones get a visit.
var _answered_at: float = -1.0
var _chasing: bool = false


## The numbers a hunter runs on, whatever job the bot had before: the catalog's hunter
## if it lists one, else the roamer's with the leash let out.
static func make_def(catalog: GameCatalog, own: BotRoleDef) -> BotRoleDef:
	for listed: BotRoleDef in catalog.bot_roles:
		if listed.key == DEF_KEY:
			return listed
	var roamer: BotRoleDef = BotRole.def_for(catalog, BotRoleDef.Kind.ROAMER, own)
	var built: BotRoleDef = roamer.duplicate() as BotRoleDef
	built.key = DEF_KEY
	built.display_name = "Hunter"
	built.chase_distance = UNLISTED_LEASH
	return built


func label() -> String:
	return "Hunter"


func pick_objective(bb: BotBlackboard) -> Vector3:
	var intel: TeamIntel = bb.coordinator.intel
	_chasing = intel.last_report_at() > _answered_at
	if _chasing:
		# Straight to them. Into their base too, but only while there is word of
		# somebody in there. See BotBlackboard.keep_out.
		return bb.keep_out(intel.last_enemy_position())
	return super.pick_objective(bb)


func on_arrived(bb: BotBlackboard) -> void:
	if _chasing:
		# Nobody here any more. Sweep the map until somebody reports a fresh sighting.
		_answered_at = bb.coordinator.intel.now()
		return
	super.on_arrived(bb)


func _answers_callouts() -> bool:
	return false


func _choose_route(bb: BotBlackboard) -> void:
	var team_id: int = bb.body.team_id
	var home: Vector3 = BotField.home(bb.ctx, team_id, bb.spawn_position)
	var enemy: Vector3 = BotField.enemy_home(bb.ctx, team_id, home)
	var middle: Vector3 = BotField.lane_point(home, enemy, 0.5, 0.0)
	# The middle first, and again between every other stop. Both teams' hunters do the
	# same, so they meet there. Heading straight for each other's base, the two teams
	# would swap ends by different ways and never see each other.
	var stops := PackedVector3Array([middle, enemy])
	var spawns: Array[Vector3] = bb.ctx.map.free_spawns()
	var visits: int = 0
	for index: int in BotRole.shuffled(spawns.size(), bb.ctx.rng):
		if visits < SPAWN_STOPS:
			visits += 1
			stops.append(middle)
			stops.append(spawns[index])
	# Their base itself is off limits where players come back in there, so the hunt
	# stops at the edge of it. That is close enough to shoot in.
	for index: int in stops.size():
		stops[index] = BotField.keep_out_of_enemy_bases(bb.ctx, team_id, stops[index])
	_stops = stops
	_index = 0
