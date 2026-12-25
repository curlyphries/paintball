extends Node
## Plays one bots-only match and prints how it went: how long, who tagged whom from
## how far, what the bots spent their time doing and how spread out they were.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/bots/pacing_runner.tscn -- \
##       [map=key] [mode=key] [seconds=N] [team=N] [seed=N] [profile=key] [tags=1] [clock=N]
##       [tagged=base]
## tagged=base brings tagged bodies back at their own base, not somewhere new, to compare.
## clock=0 takes the match clock away, so a first-to-20 match runs until somebody gets there.
## It checks nothing. tools/soak.sh is the pass/fail run. This one is for tuning.
## The STUCK line is the one to watch for jams: bodies that wanted to move and could not.
## The OUT line is the one to watch for bodies left out: tagged, and not brought back.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")
const SAMPLE_SECONDS := 1.0
const FELL_BELOW := -10.0

var _match: Match
var _elapsed: float = 0.0
var _limit: float = 300.0
var _print_tags: bool = false
var _finished: bool = false
var _hooked: bool = false
var _tags: int = 0
var _shots: int = 0
var _tag_distance_sum: float = 0.0
var _sample_left: float = SAMPLE_SECONDS
var _samples: int = 0
var _spread_sum: float = 0.0
var _out_samples: int = 0
var _bot_samples: int = 0
var _state_seconds: Dictionary[StringName, float] = {}
var _tags_from_state: Dictionary[StringName, int] = {}
## What each bot was doing a frame ago, because a tagged bot is already "out" when we hear of it.
var _victim_states: Dictionary[int, StringName] = {}
var _tagged_in_state: Dictionary[StringName, int] = {}
var _last_state: Dictionary[int, StringName] = {}
var _switches: Dictionary[String, int] = {}
## Bots seen below the map. They walked off an edge and are gone for good.
var _fallen: Dictionary[int, bool] = {}
var _stuck := StuckWatch.new()
var _tally := PacingTally.new()
var _returns := ReturnTally.new()
var _outs := OutTimes.new()
var _seed: int = 20261223


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.bots_only = true
	options.seed_value = 20261223
	_read_arguments(options)
	_seed = options.seed_value
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	print(
		(
			"[pacing] map=%s mode=%s profile=%s seed=%d"
			% [options.map_key, options.mode_key, options.bot_profile_key, _seed]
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
			"clock":
				options.time_limit_seconds = int(parts[1])
			"profile":
				options.bot_profile_key = StringName(parts[1])
			"tagged":
				if parts[1] == "base":
					options.when_tagged = MatchOptions.WhenTagged.AT_BASE
			"tags":
				_print_tags = parts[1] == "1"


func _physics_process(delta: float) -> void:
	if _finished or _match == null or _match.ctx == null or _match.flow == null:
		return
	var ctx: MatchContext = _match.ctx
	if not _hooked:
		_hooked = true
		ctx.events.combatant_tagged.connect(_on_tagged)
		ctx.events.shot_fired.connect(_on_shot)
		_tally.setup(ctx)
		_returns.setup(ctx)
		_outs.setup(ctx)
	if ctx.phase == MatchStage.Phase.PLAYING:
		_elapsed += delta
		_sample(ctx, delta)
		_stuck.advance(ctx, delta, _elapsed)
		_tally.advance(delta)
		_returns.advance(_elapsed)
		_outs.advance(delta, _elapsed)
	if ctx.phase == MatchStage.Phase.MATCH_OVER or _elapsed >= _limit:
		_finish(ctx)


func _sample(ctx: MatchContext, delta: float) -> void:
	for combatant: Combatant in ctx.combatants.all():
		var bot: BotBrain = combatant.brain as BotBrain
		if bot != null:
			var key: StringName = bot.debug_state()
			_state_seconds[key] = _state_seconds.get(key, 0.0) + delta
			if key != BotState.OUT:
				_victim_states[combatant.id] = key
			var before: StringName = _last_state.get(combatant.id, key)
			if before != key:
				var change: String = "%s>%s" % [before, key]
				_switches[change] = _switches.get(change, 0) + 1
			_last_state[combatant.id] = key
	_sample_left -= delta
	if _sample_left > 0.0:
		return
	_sample_left = SAMPLE_SECONDS
	_samples += 1
	for combatant: Combatant in ctx.combatants.all():
		_bot_samples += 1
		if combatant.global_position.y < FELL_BELOW:
			_fallen[combatant.id] = true
		if combatant.status == Combatant.Status.OUT:
			_out_samples += 1
	for team_id: int in ctx.roster.team_ids():
		_spread_sum += _team_spread(ctx, team_id) / float(ctx.roster.team_ids().size())


## Mean distance between teammates who are in play. Small means they are bunched up.
func _team_spread(ctx: MatchContext, team_id: int) -> float:
	var mates: Array[Combatant] = []
	for combatant: Combatant in ctx.combatants.on_team(team_id):
		if combatant.is_in_play():
			mates.append(combatant)
	var total: float = 0.0
	var pairs: int = 0
	for a: int in mates.size():
		for b: int in range(a + 1, mates.size()):
			total += mates[a].global_position.distance_to(mates[b].global_position)
			pairs += 1
	return total / float(pairs) if pairs > 0 else 0.0


func _on_shot(id: int, _key: StringName, _origin: Vector3, directions: PackedVector3Array) -> void:
	_shots += directions.size()
	_tally.on_shot(id, directions.size())


func _on_tagged(victim_id: int, shooter_id: int, _position: Vector3) -> void:
	_tags += 1
	var ctx: MatchContext = _match.ctx
	var victim: Combatant = ctx.combatants.find(victim_id)
	var shooter: Combatant = ctx.combatants.find(shooter_id)
	if victim == null or shooter == null:
		return
	_tally.on_tagged(victim, shooter)
	var distance: float = victim.global_position.distance_to(shooter.global_position)
	_tag_distance_sum += distance
	var shooter_bot: BotBrain = shooter.brain as BotBrain
	var victim_bot: BotBrain = victim.brain as BotBrain
	var shooter_state: StringName = &"?" if shooter_bot == null else shooter_bot.debug_state()
	_tags_from_state[shooter_state] = _tags_from_state.get(shooter_state, 0) + 1
	var victim_state: StringName = _victim_states.get(victim_id, &"?")
	_tagged_in_state[victim_state] = _tagged_in_state.get(victim_state, 0) + 1
	if _print_tags:
		print(
			(
				"[pacing] t=%5.1f %s (%s %s) tagged %s (%s %s) from %.0f m"
				% [
					_elapsed,
					shooter.display_name,
					"?" if shooter_bot == null else shooter_bot.debug_role(),
					shooter_state,
					victim.display_name,
					"?" if victim_bot == null else victim_bot.debug_role(),
					_victim_states.get(victim_id, &"?"),
					distance
				]
			)
		)


func _finish(ctx: MatchContext) -> void:
	_finished = true
	var score: PackedStringArray = []
	for team_id: int in ctx.roster.team_ids():
		score.append("%s %d" % [ctx.roster.team_name(team_id), ctx.scores.team_points(team_id)])
	print("[pacing] RESULT seconds=%d tags=%d score=%s" % [int(_elapsed), _tags, " | ".join(score)])
	print(
		(
			"[pacing] shots=%d per_tag=%.0f mean_tag_distance=%.1f m"
			% [
				_shots,
				float(_shots) / maxf(float(_tags), 1.0),
				_tag_distance_sum / maxf(float(_tags), 1.0)
			]
		)
	)
	print(
		(
			"[pacing] mean_team_spread=%.1f m out_share=%d%% fell_off_map=%d"
			% [
				_spread_sum / maxf(float(_samples), 1.0),
				int(100.0 * float(_out_samples) / maxf(float(_bot_samples), 1.0)),
				_fallen.size()
			]
		)
	)
	var total: float = 0.0
	for key: StringName in _state_seconds:
		total += _state_seconds[key]
	var shares: PackedStringArray = []
	for key: StringName in _state_seconds:
		shares.append("%s %d%%" % [key, int(100.0 * _state_seconds[key] / maxf(total, 0.001))])
	print("[pacing] state_time ", ", ".join(shares))
	print("[pacing] shooter_state_at_tag ", _tags_from_state)
	print("[pacing] victim_state_at_tag ", _tagged_in_state)
	print("[pacing] switches ", _switches)
	_print_tally(ctx)
	get_tree().quit(0)


## The lines the tuning tables are built from: pace, who got the tags, and the jams.
func _print_tally(ctx: MatchContext) -> void:
	var minutes: float = maxf(_elapsed / 60.0, 0.001)
	var over: bool = ctx.phase == MatchStage.Phase.MATCH_OVER
	print(
		(
			"[pacing] PACE minutes=%.2f finished=%s tags_per_minute=%.1f shots_per_tag=%.0f"
			% [minutes, "yes" if over else "no", float(_tags) / minutes, _shots_per_tag()]
		)
	)
	print(
		(
			"[pacing] SHARE %s middle_tags=%d%%"
			% [_tally.share_line(), _tally.percent(_tally.middle_tags, _tally.placed_tags)]
		)
	)
	print("[pacing] MARKERS balls/tags (balls per tag) middle tag distance: ", _tally.marker_line())
	print(
		(
			"[pacing] POSTS holders_at_post=%d%% upstairs=%d%%"
			% [
				_tally.percent(_tally.holder_post_seconds, _tally.holder_seconds),
				_tally.percent(_tally.upstairs_seconds, _tally.in_play_seconds)
			]
		)
	)
	_print_returns()
	_print_places(ctx)
	_print_rounds_and_jams(ctx)


## What happened to bodies just after they came back in. The first number is the one to
## watch: lives that were over within three seconds of starting. ambushes is the other
## way round: tags a body made within three seconds of coming back in.
func _print_returns() -> void:
	print(
		(
			"[pacing] RETURNS ended_within_3s=%d of %d (%d%%) by_side: %s"
			% [
				_returns.total_soon(),
				_returns.total_lives(),
				_returns.soon_percent(),
				_returns.soon_line()
			]
		)
	)
	print(
		(
			"[pacing] RETURNS nearest_enemy middle=%.0f m closest=%.0f m in_sight=%d%% ambushes=%d"
			% [
				_returns.middle_nearest(),
				_returns.closest_nearest(),
				_tally.percent(_returns.seen_returns, _returns.total_lives()),
				_returns.total_ambushes()
			]
		)
	)


## How many places the map offers to come back at, and how many returns had to let go
## of a rule to find one. "everything" is a return every rule allowed.
func _print_places(ctx: MatchContext) -> void:
	if ctx.returns == null:
		return
	var parts: PackedStringArray = []
	for level: int in ReturnChooser.Level.size():
		var count: int = ctx.returns.relaxed_counts.get(level, 0)
		if count > 0:
			parts.append("%s %d" % [str(ReturnChooser.Level.keys()[level]).to_lower(), count])
	print(
		(
			"[pacing] PLACES on_offer=%d picked_with: %s"
			% [ctx.returns.places().size(), ", ".join(parts)]
		)
	)


## Rounds for the mode that has them, then the jams.
func _print_rounds_and_jams(ctx: MatchContext) -> void:
	if ctx.config.uses_rounds():
		print("[pacing] ROUNDS played=%d hit_clock=%d" % [_tally.rounds, _tally.clocked_rounds])
	print(
		(
			"[pacing] STUCK stuck=%d locked=%d fell_off_map=%d"
			% [_stuck.count, _stuck.locked_count, _fallen.size()]
		)
	)
	for line: String in _stuck.lines:
		print("[pacing] STUCK ", line)
	var at_base: bool = ctx.options.when_tagged == MatchOptions.WhenTagged.AT_BASE
	print("[pacing] OUT comes_back=%s %s" % ["base" if at_base else "new", _outs.line()])
	for line: String in _outs.lines:
		print("[pacing] OUT ", line)


func _shots_per_tag() -> float:
	return float(_shots) / maxf(float(_tags), 1.0)
