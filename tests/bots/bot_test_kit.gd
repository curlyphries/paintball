class_name BotTestKit
extends RefCounted
## Builds the least a bot needs to think in a unit test: a match context, a map with
## or without markers, and real bodies that stay where they are put.

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const RED := 0
const BLUE := 1
## Where the eight plain spawn points of a marker-less test map sit.
const PLAIN_SPAWNS: Array[Vector3] = [
	Vector3(-26, 0, -19),
	Vector3(-26, 0, 19),
	Vector3(-27, 0, 0),
	Vector3(-20, 0, 8),
	Vector3(26, 0, -19),
	Vector3(26, 0, 19),
	Vector3(27, 0, 0),
	Vector3(20, 0, -8),
]


## A context for a live round. map_root is searched for markers. Free events yourself
## (it is a Node) or hand it to add_child_autofree.
static func make_context(map_root: Node, mode_key: StringName = &"tdm") -> MatchContext:
	var ctx := MatchContext.new()
	ctx.catalog = GameCatalog.load_default()
	ctx.options = MatchOptions.new()
	ctx.config = ctx.catalog.mode(mode_key).duplicate() as ModeConfig
	ctx.events = MatchEvents.new()
	ctx.scores = ScoreKeeper.new()
	ctx.stats = MatchStats.new()
	ctx.roster = TeamRoster.new()
	ctx.roster.add_team(RED, "Red", Color.RED)
	ctx.roster.add_team(BLUE, "Blue", Color.BLUE)
	ctx.rules = ModeFactory.create(ctx.config)
	ctx.rules.setup(ctx.config, ctx.roster, ctx.scores)
	ctx.map = MapContract.from_map(map_root, ctx.config.team_count)
	ctx.rng.seed = 20261223
	ctx.phase = MatchStage.Phase.PLAYING
	return ctx


## A map with nothing but plain spawn points.
static func make_plain_map() -> Node3D:
	var root := Node3D.new()
	root.name = "PlainMap"
	for spot: Vector3 in PLAIN_SPAWNS:
		var spawn := Node3D.new()
		spawn.position = spot
		spawn.add_to_group(MapContract.FREE_SPAWN_GROUP)
		root.add_child(spawn)
	return root


## A map with bases, two posts a side (one on high ground) and two routes a side.
static func make_marked_map() -> Node3D:
	var root := Node3D.new()
	root.name = "MarkedMap"
	for team_id: int in [RED, BLUE]:
		var side: float = -1.0 if team_id == RED else 1.0
		var base := TeamBase.new()
		base.team_id = team_id
		base.position = Vector3(25.0 * side, 0.0, 0.0)
		root.add_child(base)
		_add_post(root, team_id, Vector3(18.0 * side, 0.0, -6.0), false)
		_add_post(root, team_id, Vector3(18.0 * side, 3.0, 6.0), true)
		_add_route(root, team_id, [Vector3(15.0 * side, 0, -15), Vector3(0, 0, -15)])
		_add_route(root, team_id, [Vector3(15.0 * side, 0, 15), Vector3(0, 0, 15)])
	return root


## A real body in play at a spot, on the roster and in the registry. It does not run
## its own physics, so it only does what the test makes it do.
static func make_body(
	ctx: MatchContext,
	parent: Node,
	id: int,
	team_id: int,
	position: Vector3,
	weapon_key: StringName = &"rifle"
) -> Combatant:
	var body: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	body.setup(null, id, "Bot%d" % id, team_id, true)
	parent.add_child(body)
	body.set_physics_process(false)
	# The body has no context, so a shot must not try to tell the match about itself.
	for connection: Dictionary in body.weapon_mount.fired.get_connections():
		var listener: Callable = connection["callable"]
		body.weapon_mount.fired.disconnect(listener)
	body.global_position = position
	body.status = Combatant.Status.IN_PLAY
	body.weapon_mount.set_loadout(ctx.catalog.weapons, weapon_key)
	ctx.roster.add_member(id, team_id, true, body.display_name)
	ctx.combatants.add(body)
	return body


## A blackboard for a body, doing the job named by role_key.
static func make_blackboard(
	ctx: MatchContext, body: Combatant, role_key: StringName
) -> BotBlackboard:
	var role_def: BotRoleDef = ctx.catalog.bot_role(role_key)
	var bb := BotBlackboard.new()
	bb.setup(ctx, body, ctx.catalog.bot_profile(&"normal"), role_def)
	bb.role = BotRole.create(role_def.kind, role_def)
	bb.coordinator.register(body.id, role_def.kind)
	return bb


static func _add_post(root: Node3D, team_id: int, position: Vector3, high: bool) -> void:
	var post := DefendPoint.new()
	post.team_id = team_id
	post.high_ground = high
	post.position = position
	root.add_child(post)


static func _add_route(root: Node3D, team_id: int, stops: Array) -> void:
	var route := PatrolRoute.new()
	route.team_id = team_id
	root.add_child(route)
	for stop: Vector3 in stops:
		var marker := Marker3D.new()
		marker.position = stop
		route.add_child(marker)
