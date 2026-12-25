extends Node
## Runs a bots-only match with no player and checks it behaves. Headless:
##   godot --headless --fixed-fps 60 --path . res://tests/soak/soak_runner.tscn -- [map=key]
## [seconds=N] [mode=key] [team=N] [seed=N]
## A jam that only happens now and then needs more than one seed to show up.
## Exits 0 when every check passes, 1 otherwise.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")

var _match: Match
var _elapsed: float = 0.0
var _limit: float = 180.0
var _failures: Array[String] = []
## Bodies that wanted to move and could not: stuck on a path, or locked solid in a gap.
var _stuck := StuckWatch.new()
## How long tagged bodies stayed out. One left out past the mode's wait fails the run.
var _outs := OutTimes.new()
var _next_report: float = 15.0
var _tags: int = 0
var _shots_by_team: Dictionary[int, int] = {}
var _finished: bool = false


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.bots_only = true
	options.seed_value = 20261223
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
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	print(
		(
			"[soak] map=%s mode=%s seconds=%d seed=%d"
			% [options.map_key, options.mode_key, int(_limit), options.seed_value]
		)
	)


func _physics_process(delta: float) -> void:
	if _finished or _match == null or _match.ctx == null or _match.flow == null:
		return
	var ctx: MatchContext = _match.ctx
	if not ctx.events.combatant_tagged.is_connected(_on_tagged):
		ctx.events.combatant_tagged.connect(_on_tagged)
		ctx.events.shot_fired.connect(_on_shot)
		_outs.setup(ctx)
	if ctx.phase != MatchStage.Phase.PLAYING and ctx.phase != MatchStage.Phase.MATCH_OVER:
		return
	_elapsed += delta
	if ctx.phase == MatchStage.Phase.PLAYING:
		_stuck.advance(ctx, delta, _elapsed)
		_outs.advance(delta, _elapsed)
	if _elapsed >= _next_report:
		_next_report += 15.0
		print(
			(
				"[soak] t=%ds %s tags=%d shots=%d splats=%d"
				% [
					int(_elapsed),
					_score_line(ctx),
					_tags,
					ctx.projectiles.active_count(),
					ctx.paint.active_count()
				]
			)
		)
	if ctx.phase == MatchStage.Phase.MATCH_OVER or _elapsed >= _limit:
		_finish(ctx)


func _on_tagged(_victim_id: int, _shooter_id: int, _position: Vector3) -> void:
	_tags += 1


func _on_shot(
	shooter_id: int, _key: StringName, _origin: Vector3, _dirs: PackedVector3Array
) -> void:
	var team_id: int = _match.ctx.roster.team_of(shooter_id)
	_shots_by_team[team_id] = _shots_by_team.get(team_id, 0) + 1


func _finish(ctx: MatchContext) -> void:
	_finished = true
	for line: String in _stuck.lines:
		_failures.append(line)
	for line: String in _outs.lines:
		_failures.append(line)
	if ctx.config.uses_rounds():
		if _match.flow.round_number < 2 and ctx.phase != MatchStage.Phase.MATCH_OVER:
			_failures.append("no round finished in %ds" % int(_elapsed))
	elif ctx.config.is_team_mode():
		# A lopsided score is a real result. A side that never pulls a trigger is a bug.
		for team_id: int in ctx.roster.team_ids():
			if _shots_by_team.get(team_id, 0) == 0:
				_failures.append("team %s never fired a shot" % ctx.roster.team_name(team_id))
	if _match.bounds.rescue_count > 0:
		_failures.append("%d bodies fell off the map" % _match.bounds.rescue_count)
	if _tags == 0:
		_failures.append("nobody was tagged")
	print(
		(
			"[soak] finished t=%ds %s tags=%d result=%d"
			% [int(_elapsed), _score_line(ctx), _tags, _match.flow.result]
		)
	)
	print("[soak] tagged bodies: %s" % _outs.line())
	for failure: String in _failures:
		print("[soak] FAIL: ", failure)
	print("[soak] %s" % ("PASS" if _failures.is_empty() else "FAILED (%d)" % _failures.size()))
	get_tree().quit(0 if _failures.is_empty() else 1)


func _score_line(ctx: MatchContext) -> String:
	var parts: PackedStringArray = []
	for team_id: int in ctx.roster.team_ids():
		parts.append("%s %d" % [ctx.roster.team_name(team_id), ctx.scores.team_points(team_id)])
	return " | ".join(parts)
