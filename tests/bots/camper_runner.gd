extends Node
## Checks that bots hunt down a team that will not come out. One team stands at its
## base firing toward the other end. The bot team has to score on it in time.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/bots/camper_runner.tscn -- \
##       [map=arena] [team=3] [seconds=60] [campers=0]
## Exits 0 if the bots scored within the time, 1 if they did not.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")

var _match: Match
var _limit: float = 60.0
var _camping_team: int = 0
var _elapsed: float = 0.0
var _set_up: bool = false
var _finished: bool = false
var _bot_shots: int = 0
var _trace: bool = false
var _next_trace: float = 5.0


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.bots_only = true
	options.seed_value = 20261223
	options.map_key = &"arena"
	options.team_size = 3
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=")
		if parts.size() != 2:
			continue
		match parts[0]:
			"map":
				options.map_key = StringName(parts[1])
			"team":
				options.team_size = int(parts[1])
			"seconds":
				_limit = float(parts[1])
			"campers":
				_camping_team = int(parts[1])
			"trace":
				_trace = parts[1] == "1"
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	print("[camper] map=%s team=%d seconds=%d" % [options.map_key, options.team_size, int(_limit)])


func _physics_process(delta: float) -> void:
	if _finished or _match == null or _match.ctx == null or _match.flow == null:
		return
	var ctx: MatchContext = _match.ctx
	if not _set_up:
		_set_up = _make_campers(ctx)
		return
	if ctx.phase != MatchStage.Phase.PLAYING and ctx.phase != MatchStage.Phase.MATCH_OVER:
		return
	_elapsed += delta
	if _trace and _elapsed >= _next_trace:
		_next_trace += 5.0
		_print_trace(ctx)
	var scored: int = _hunter_points(ctx)
	if scored > 0 or _elapsed >= _limit or ctx.phase == MatchStage.Phase.MATCH_OVER:
		_finish(scored)


## Swaps the brains of one team for campers. False until the bodies exist.
func _make_campers(ctx: MatchContext) -> bool:
	var bodies: Array[Combatant] = ctx.combatants.on_team(_camping_team)
	if bodies.is_empty():
		return false
	var toward: Vector3 = ctx.map.enemy_base_position(_camping_team)
	for body: Combatant in bodies:
		var camper := CamperBrain.new()
		camper.name = "Brain"
		camper.target = toward
		body.set_brain(camper)
	ctx.events.shot_fired.connect(_on_shot)
	return true


func _on_shot(id: int, _key: StringName, _origin: Vector3, _directions: PackedVector3Array) -> void:
	if _match.ctx.roster.team_of(id) != _camping_team:
		_bot_shots += 1


## Where every bot is and what it is doing, for working out why a check failed.
func _print_trace(ctx: MatchContext) -> void:
	for body: Combatant in ctx.combatants.all():
		var bot: BotBrain = body.brain as BotBrain
		if bot == null:
			continue
		var spot: Vector3 = body.global_position.snapped(Vector3.ONE * 0.1)
		var goal: Vector3 = body.navigator.goal().snapped(Vector3.ONE * 0.1)
		print(
			(
				"[camper] t=%d %s %s %s at %s goal %s %s"
				% [
					int(_elapsed),
					body.display_name,
					bot.debug_role(),
					bot.debug_state(),
					spot,
					goal,
					_nearest_enemy_line(ctx, body)
				]
			)
		)


## How far the nearest enemy is and whether anything is in the way of seeing it.
func _nearest_enemy_line(ctx: MatchContext, body: Combatant) -> String:
	var nearest: Combatant = null
	for enemy: Combatant in ctx.combatants.enemies_of_team(body.team_id):
		if (
			nearest == null
			or (
				body.global_position.distance_to(enemy.global_position)
				< body.global_position.distance_to(nearest.global_position)
			)
		):
			nearest = enemy
	if nearest == null:
		return "no enemy in play"
	var query := PhysicsRayQueryParameters3D.create(
		body.eye_position(), nearest.chest_position(), PhysicsLayers.WORLD
	)
	var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(query)
	var blocker: String = "clear" if hit.is_empty() else "blocked by %s" % hit["collider"].name
	var target: String = bot_target(body)
	return (
		"| enemy %.0f m %s, target '%s'"
		% [body.global_position.distance_to(nearest.global_position), blocker, target]
	)


func bot_target(body: Combatant) -> String:
	var bot: BotBrain = body.brain as BotBrain
	return "" if bot == null else bot.debug_target_name()


func _hunter_points(ctx: MatchContext) -> int:
	var points: int = 0
	for team_id: int in ctx.roster.team_ids():
		if team_id != _camping_team:
			points += ctx.scores.team_points(team_id)
	return points


func _finish(scored: int) -> void:
	_finished = true
	print(
		"[camper] bots scored %d after %ds and fired %d times" % [scored, int(_elapsed), _bot_shots]
	)
	if scored > 0:
		print("[camper] PASS")
	else:
		print("[camper] FAILED: the bots never tagged a camper in %ds" % int(_limit))
	get_tree().quit(0 if scored > 0 else 1)
