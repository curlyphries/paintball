extends Node
## Plays a bots match with one body that just stands there, and prints how often the
## bots tag it. It is the nearest thing to "how hard is this on a person" that can be
## measured with nobody at the controls: pace numbers say how bots do against bots,
## and this says how fast they find and tag somebody who is not fighting back.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/bots/exposure_runner.tscn -- \
##       [map=key] [mode=key] [seconds=N] [team=N] [seed=N] [profile=key] [spot=open|cover]
##       [side=0|1]
## spot=open stands it in the middle of the map. spot=cover crouches it behind the
## nearest thing to the middle that hides it from the other team's base.
## It checks nothing. Read tags_a_minute beside an earlier run of the same maps and seeds.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")
const COVER_RADII: Array[float] = [3.0, 5.0, 7.0, 9.0, 12.0]
const COVER_STEPS := 16
## Something this near, between a crouched head and the other base, counts as cover.
const COVER_REACH := 2.5
const CROUCHED_HEAD := 0.9
const EYE_HEIGHT := 1.5

var _match: Match
var _limit: float = 300.0
var _spot_kind: String = "open"
var _side: int = 0
var _elapsed: float = 0.0
var _body: Combatant
var _brain: IdleBrain
var _spot: Vector3 = Vector3.INF
## True while the body is standing at its spot, in play.
var _standing: bool = false
var _stood_since: float = 0.0
var _standing_seconds: float = 0.0
var _waits: PackedFloat32Array = []
var _balls_at_it: int = 0
var _tag_distance_sum: float = 0.0
var _finished: bool = false


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.bots_only = true
	options.seed_value = 20261223
	options.time_limit_seconds = 0
	_read_arguments(options)
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	print(
		(
			"[exposure] map=%s mode=%s profile=%s seed=%d spot=%s side=%d"
			% [
				options.map_key,
				options.mode_key,
				options.bot_profile_key,
				options.seed_value,
				_spot_kind,
				_side
			]
		)
	)


func _read_arguments(options: MatchOptions) -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=")
		if parts.size() != 2:
			continue
		match parts[0]:
			"map":
				options.map_key = StringName(parts[1])
			"mode":
				options.mode_key = StringName(parts[1])
			"seconds":
				_limit = float(parts[1])
			"team":
				options.team_size = int(parts[1])
			"seed":
				options.seed_value = int(parts[1])
			"profile":
				options.bot_profile_key = StringName(parts[1])
			"spot":
				_spot_kind = parts[1]
			"side":
				_side = int(parts[1])


func _physics_process(delta: float) -> void:
	if _finished or _match == null or _match.ctx == null or _match.flow == null:
		return
	var ctx: MatchContext = _match.ctx
	if _body == null:
		_take_a_body(ctx)
		return
	if ctx.phase == MatchStage.Phase.MATCH_OVER or _elapsed >= _limit:
		_finish()
		return
	if ctx.phase != MatchStage.Phase.PLAYING:
		return
	_elapsed += delta
	if _body.status != Combatant.Status.IN_PLAY:
		return
	if _standing:
		_standing_seconds += delta
	else:
		_stand_at_the_spot(ctx)


## Swaps one bot's brain for the idle one. Its team plays on a body short, as a team
## with a person who has put the controls down would.
func _take_a_body(ctx: MatchContext) -> void:
	var bodies: Array[Combatant] = ctx.combatants.on_team(_side)
	if bodies.is_empty():
		return
	_body = bodies[0]
	_brain = IdleBrain.new()
	_brain.name = "Brain"
	_body.set_brain(_brain)
	ctx.events.combatant_tagged.connect(_on_tagged)
	ctx.events.shot_fired.connect(_on_shot)


func _stand_at_the_spot(ctx: MatchContext) -> void:
	if _spot == Vector3.INF:
		_spot = _choose_spot(ctx)
		print("[exposure] standing at %s" % _spot.snapped(Vector3.ONE * 0.1))
	_brain.yaw = Navigator.yaw_toward(_spot, ctx.map.enemy_base_position(_side))
	_brain.crouched = _spot_kind == "cover"
	_body.teleport(_spot, _brain.yaw)
	_standing = true
	_stood_since = _elapsed


func _choose_spot(ctx: MatchContext) -> Vector3:
	var nav_map: RID = _body.get_world_3d().navigation_map
	var middle: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, ctx.map.middle())
	if _spot_kind != "cover":
		return middle
	var their_eye: Vector3 = ctx.map.enemy_base_position(_side) + Vector3.UP * EYE_HEIGHT
	for radius: float in COVER_RADII:
		for step: int in COVER_STEPS:
			var angle: float = TAU * float(step) / float(COVER_STEPS)
			var raw: Vector3 = middle + Vector3(cos(angle), 0.0, sin(angle)) * radius
			var spot: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw)
			if Vector2(spot.x - raw.x, spot.z - raw.z).length() > 0.3:
				continue
			if _is_hidden_from(spot, their_eye):
				return spot
	print("[exposure] no cover found near the middle, standing in the open")
	return middle


## True if something close by stands between a crouched head at spot and the eye.
func _is_hidden_from(spot: Vector3, eye: Vector3) -> bool:
	var head: Vector3 = spot + Vector3.UP * CROUCHED_HEAD
	var toward: Vector3 = (eye - head).normalized()
	var query := PhysicsRayQueryParameters3D.create(
		head, head + toward * COVER_REACH, PhysicsLayers.WORLD
	)
	return not _body.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_shot(id: int, _key: StringName, _origin: Vector3, directions: PackedVector3Array) -> void:
	if _standing and _match.ctx.roster.team_of(id) != _side:
		_balls_at_it += directions.size()


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	if victim_id != _body.id or not _standing:
		return
	_standing = false
	_waits.append(_elapsed - _stood_since)
	var shooter: Combatant = _match.ctx.combatants.find(shooter_id)
	if shooter != null:
		_tag_distance_sum += shooter.global_position.distance_to(_body.global_position)


func _finish() -> void:
	_finished = true
	var tags: int = _waits.size()
	var sorted: Array[float] = []
	sorted.assign(_waits)
	sorted.sort()
	@warning_ignore("integer_division")
	var median: float = -1.0 if tags == 0 else sorted[tags / 2]
	print(
		(
			"[exposure] RESULT tags=%d standing_seconds=%d tags_a_minute=%.2f median_wait=%.1f"
			% [tags, int(_standing_seconds), 60.0 * tags / maxf(_standing_seconds, 0.001), median]
		)
	)
	print(
		(
			"[exposure] balls_from_the_other_team=%d balls_per_tag=%.0f mean_tag_distance=%.1f m"
			% [
				_balls_at_it,
				float(_balls_at_it) / maxf(float(tags), 1.0),
				_tag_distance_sum / maxf(float(tags), 1.0)
			]
		)
	)
	get_tree().quit(0)
