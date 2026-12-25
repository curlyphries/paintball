class_name BotField
extends RefCounted
## Works out where "home", "their end" and the lanes between are for a team.
## Still gives sensible answers on a map that has no markers at all.

## Bots don't walk or wait this close to an enemy base. Tagged players come back
## in there and it must not turn into a spawn camp. Not in BotProfile or BotRoleDef on
## purpose: it is a fairness rule, the same for every bot, role and difficulty.
const ENEMY_BASE_KEEP_OUT := 10.0
## How far ahead "their end" is guessed to be on a map with no markers and no spawns.
const BLIND_ADVANCE := 30.0


## The team's own base, or fallback (where the bot first stood) if it has none.
static func home(ctx: MatchContext, team_id: int, fallback: Vector3) -> Vector3:
	if ctx.map != null and ctx.map.has_base(team_id):
		return ctx.map.base_position(team_id)
	return fallback


## Where the other side starts from, as well as it can be worked out.
static func enemy_home(ctx: MatchContext, team_id: int, own_home: Vector3) -> Vector3:
	if ctx.map != null:
		if has_enemy_base(ctx, team_id):
			return ctx.map.enemy_base_position(team_id)
		var furthest: Vector3 = own_home
		var furthest_distance: float = 2.0
		for spawn: Vector3 in ctx.map.free_spawns():
			var distance: float = flat_distance(spawn, own_home)
			if distance > furthest_distance:
				furthest_distance = distance
				furthest = spawn
		if furthest != own_home:
			return furthest
	var flat_home := Vector3(own_home.x, 0.0, own_home.z)
	if flat_home.length() > 5.0:
		# Most maps are built around the origin, so the far side is a fair guess.
		return Vector3(-own_home.x, own_home.y, -own_home.z)
	return own_home + Vector3.FORWARD * BLIND_ADVANCE


static func has_enemy_base(ctx: MatchContext, team_id: int) -> bool:
	if ctx.map == null or not ctx.config.is_team_mode():
		return false
	for other: int in ctx.roster.team_ids():
		if other != team_id and ctx.map.has_base(other):
			return true
	return false


## A point between two ends: along is 0 at home and 1 at the enemy, sideways is
## metres to the right of that line.
static func lane_point(from: Vector3, to: Vector3, along: float, sideways: float) -> Vector3:
	var axis := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if axis.length_squared() < 0.01:
		return from
	var side: Vector3 = axis.normalized().cross(Vector3.UP)
	return from.lerp(to, along) + side * sideways


## Moves a point out of every enemy base's keep-out ring. Other points come back
## unchanged. The point goes straight out from the middle of the base, unless walker
## is given: then it goes to the walker's side of the ring, so getting there never
## means cutting across the base.
static func keep_out_of_enemy_bases(
	ctx: MatchContext, team_id: int, point: Vector3, walker: Vector3 = Vector3.INF
) -> Vector3:
	if ctx.map == null or not ctx.config.is_team_mode() or not _bases_are_spawns(ctx):
		return point
	var result: Vector3 = point
	for other: int in ctx.roster.team_ids():
		if other == team_id or not ctx.map.has_base(other):
			continue
		var center: Vector3 = ctx.map.base_position(other)
		var ring: float = maxf(ENEMY_BASE_KEEP_OUT, ctx.map.base_radius(other) + 2.0)
		var away := Vector3(result.x - center.x, 0.0, result.z - center.z)
		if away.length() >= ring:
			continue
		if walker != Vector3.INF:
			away = Vector3(walker.x - center.x, 0.0, walker.z - center.z)
		if away.length() < 0.1:
			var own: Vector3 = ctx.map.base_position(team_id)
			away = Vector3(own.x - center.x, 0.0, own.z - center.z)
		if away.length() < 0.1:
			away = Vector3.RIGHT
		var pushed: Vector3 = center + away.normalized() * (ring + 0.5)
		result = Vector3(pushed.x, result.y, pushed.z)
	return result


## True if a point is inside an enemy base's keep-out ring.
static func in_enemy_base(ctx: MatchContext, team_id: int, point: Vector3) -> bool:
	return keep_out_of_enemy_bases(ctx, team_id, point).distance_squared_to(point) > 0.01


## Nobody comes back at a base in a mode with no respawn, so there is nothing to keep clear.
static func _bases_are_spawns(ctx: MatchContext) -> bool:
	return ctx.rules == null or ctx.rules.respawn_policy() != ModeConfig.RespawnPolicy.NONE


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
