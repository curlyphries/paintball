class_name Spawner
extends RefCounted
## Creates the bodies for a match and picks where they stand.

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const BOT_SPEED_SCALE := 0.9
## How far along the path out of a spawn to look when deciding which way to face.
const FACING_LOOK_AHEAD := 3.0
## Closer than this to somebody and a spawn spot counts as taken.
const CROWDED_GAP := 1.0
const CROWDED_SHIFT := 1.3
const FALLBACK_SPAWNS: Array[Vector3] = [
	Vector3(3, 1, 3),
	Vector3(-3, 1, 3),
	Vector3(3, 1, -3),
	Vector3(-3, 1, -3),
	Vector3(0, 1, 5),
	Vector3(0, 1, -5),
	Vector3(5, 1, 0),
	Vector3(-5, 1, 0),
]


## Builds one body for every roster member and adds it under parent.
static func spawn_all(ctx: MatchContext, parent: Node3D) -> void:
	var slot_by_team: Dictionary[int, int] = {}
	for id: int in ctx.roster.all_members():
		var team_id: int = ctx.roster.team_of(id)
		var slot: int = slot_by_team.get(team_id, 0)
		slot_by_team[team_id] = slot + 1
		spawn_one(ctx, parent, id, slot)


static func spawn_one(ctx: MatchContext, parent: Node3D, id: int, team_slot: int) -> Combatant:
	var is_bot: bool = ctx.roster.is_bot(id)
	var is_local_human: bool = id == ctx.local_id and not is_bot
	var owned: bool = is_local_human or (is_bot and ctx.is_host)
	var combatant: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	combatant.setup(ctx, id, ctx.roster.name_of(id), ctx.roster.team_of(id), owned)
	parent.add_child(combatant)
	ctx.combatants.add(combatant)
	ctx.stats.register(id, combatant.display_name, combatant.team_id)
	LoadoutSetup.offer(ctx, id, team_slot)
	var kit: Array[WeaponDef] = ctx.loadouts.defs_for(id)
	if kit.is_empty():
		kit = LoadoutSetup.default_kit(ctx.catalog)
	combatant.weapon_mount.set_loadout(kit, kit[0].key)
	if is_bot:
		combatant.mover.speed_scale = BOT_SPEED_SCALE
		combatant.mover.can_slide = false
	combatant.set_brain(BrainFactory.create(ctx, combatant, team_slot))
	_apply_skin(ctx, combatant)
	ctx.events.combatant_spawned.emit(combatant)
	return combatant


## Where a combatant should appear: a spot in its base for team modes, anywhere for free-for-all.
static func pick_spawn(ctx: MatchContext, combatant: Combatant) -> Transform3D:
	if ctx.config.is_team_mode() and ctx.map.has_base(combatant.team_id):
		var spots: Array[Transform3D] = ctx.map.base_spawns(combatant.team_id)
		if not spots.is_empty():
			return _least_crowded(ctx, spots)
	var free: Array[Vector3] = ctx.map.free_spawns()
	if free.is_empty():
		free = FALLBACK_SPAWNS.duplicate()
	var transforms: Array[Transform3D] = []
	for position: Vector3 in free:
		transforms.append(
			Transform3D(Basis(Vector3.UP, Navigator.yaw_toward(position, Vector3.ZERO)), position)
		)
	return _furthest_from_enemies(ctx, combatant, transforms)


## The base spawn spot with the shortest walk to the fight. The person at the controls gets
## it, so the round never starts with a teammate's back filling their screen.
static func front_spawn(ctx: MatchContext, combatant: Combatant) -> Transform3D:
	if not ctx.config.is_team_mode() or not ctx.map.has_base(combatant.team_id):
		return pick_spawn(ctx, combatant)
	var spots: Array[Transform3D] = ctx.map.base_spawns(combatant.team_id)
	if spots.is_empty():
		return pick_spawn(ctx, combatant)
	var goal: Vector3 = ctx.map.enemy_base_position(combatant.team_id)
	var nav_map: RID = ctx.world.get_world_3d().navigation_map
	var best: Transform3D = spots[0]
	var best_length: float = INF
	for spot: Transform3D in spots:
		var path: PackedVector3Array = NavigationServer3D.map_get_path(
			nav_map, spot.origin, goal, true
		)
		var length: float = _path_length(path, spot.origin.distance_to(goal))
		if length < best_length:
			best_length = length
			best = spot
	return best


## A spot a step to one side that is still on walkable floor. The original if there is none.
static func step_aside(ctx: MatchContext, origin: Vector3) -> Vector3:
	var nav_map: RID = ctx.world.get_world_3d().navigation_map
	var start: float = ctx.rng.randf_range(0.0, TAU)
	for step: int in 8:
		var angle: float = start + TAU * float(step) / 8.0
		var wanted: Vector3 = origin + Vector3(cos(angle), 0.0, sin(angle)) * CROWDED_SHIFT
		var on_floor: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, wanted)
		if Vector2(on_floor.x - wanted.x, on_floor.z - wanted.z).length() < 0.25:
			return Vector3(wanted.x, origin.y, wanted.z)
	return origin


static func _path_length(path: PackedVector3Array, fallback: float) -> float:
	if path.size() < 2:
		return fallback
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## The yaw that looks along the way out: toward a point a few metres down the walking path
## from a spawn to where the fight is. Spawn spots often sit behind a screen wall, and
## facing "toward the middle of the map" would mean starting the match nose to that wall.
static func facing_from(
	ctx: MatchContext, combatant: Combatant, origin: Vector3, fallback: float
) -> float:
	var goal: Vector3 = Vector3.ZERO
	if ctx.config.is_team_mode() and ctx.map.has_base(combatant.team_id):
		goal = ctx.map.enemy_base_position(combatant.team_id)
	return facing_toward(ctx, origin, goal, fallback)


## The yaw that looks along the first few metres of the walk from origin to goal.
static func facing_toward(
	ctx: MatchContext, origin: Vector3, goal: Vector3, fallback: float
) -> float:
	var nav_map: RID = ctx.world.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, origin, goal, true)
	var walked: float = 0.0
	for i: int in range(1, path.size()):
		walked += path[i - 1].distance_to(path[i])
		if walked >= FACING_LOOK_AHEAD:
			return Navigator.yaw_toward(origin, path[i])
	return fallback


static func _apply_skin(ctx: MatchContext, combatant: Combatant) -> void:
	var is_teammate: bool = (
		ctx.config.is_team_mode()
		and combatant.id != ctx.local_id
		and combatant.team_id == ctx.local_team()
	)
	combatant.skin.apply(
		combatant.display_name, ctx.roster.team_color(combatant.team_id), is_teammate
	)


static func _least_crowded(ctx: MatchContext, spots: Array[Transform3D]) -> Transform3D:
	return _roomiest(ctx, spots, -1, true)


static func _furthest_from_enemies(
	ctx: MatchContext, combatant: Combatant, spots: Array[Transform3D]
) -> Transform3D:
	return _roomiest(ctx, spots, combatant.id, false)


## The spot with the most room around it. Ties go to a random one. If even the best spot
## has somebody standing on it, the newcomer is shifted to one side so no two bodies start
## inside each other.
static func _roomiest(
	ctx: MatchContext, spots: Array[Transform3D], ignore_id: int, keep_facing: bool
) -> Transform3D:
	var best: Array[Transform3D] = []
	var best_gap: float = -1.0
	for spot: Transform3D in spots:
		var gap: float = 1000.0
		for other: Combatant in ctx.combatants.all():
			if other.id != ignore_id and other.status != Combatant.Status.OUT:
				gap = minf(gap, other.global_position.distance_to(spot.origin))
		if gap > best_gap + 0.01:
			best_gap = gap
			best = [spot]
		elif absf(gap - best_gap) <= 0.01:
			best.append(spot)
	var pick: Transform3D = best[ctx.rng.randi_range(0, best.size() - 1)]
	if best_gap < CROWDED_GAP:
		pick.origin = step_aside(ctx, pick.origin)
	if not keep_facing:
		pick.basis = Basis(Vector3.UP, Navigator.yaw_toward(pick.origin, Vector3.ZERO))
	return pick
