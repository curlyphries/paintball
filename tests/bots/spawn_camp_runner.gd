extends Node
## Checks that a wiped team is not camped as it comes back. A bots-only Team Deathmatch
## runs, then one whole team is tagged at once.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/bots/spawn_camp_runner.tscn -- \
##       [map=arena] [team=5] [seed=N] [wipe_at=8] [wiped=0] [seconds=90] [tagged=base]
## The usual way, the five come back somewhere new a few seconds later, all at once and
## with the whole other team in play. None of them may land closer to an enemy than half
## the safe distance in data/returns.tres.
## With tagged=base they come back at their own base instead. Then no enemy bot may
## stand inside their base ring at any re-entry.
## Either way nobody may come back on top of somebody else, and the other team must not
## go hunting while nobody is in play to hunt.

const MATCH_SCENE: PackedScene = preload("res://scenes/match.tscn")
## A body that comes back this close to somebody in play came back on top of them.
const ON_TOP_METRES := 1.0

var _match: Match
var _wiped_team: int = 0
var _wipe_at: float = 8.0
var _limit: float = 90.0
var _elapsed: float = 0.0
var _hooked: bool = false
var _wiped: bool = false
var _finished: bool = false
var _back_in: Dictionary[int, bool] = {}
var _hunt_seconds: float = 0.0
var _campers_met: int = 0
var _nearest_met: float = INF
## The nearest enemy to any place a body came back at.
var _nearest_at_return: float = INF
var _shared_places: int = 0


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	var options := MatchOptions.new()
	options.bots_only = true
	options.seed_value = 20261223
	options.map_key = &"arena"
	options.team_size = 5
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=")
		if parts.size() != 2:
			continue
		match parts[0]:
			"map":
				options.map_key = StringName(parts[1])
			"team":
				options.team_size = int(parts[1])
			"seed":
				options.seed_value = int(parts[1])
			"wipe_at":
				_wipe_at = float(parts[1])
			"wiped":
				_wiped_team = int(parts[1])
			"seconds":
				_limit = float(parts[1])
			"tagged":
				if parts[1] == "base":
					options.when_tagged = MatchOptions.WhenTagged.AT_BASE
	GameSettings.next_match = options
	_match = MATCH_SCENE.instantiate() as Match
	add_child(_match)
	print("[spawn_camp] map=%s seed=%d" % [options.map_key, options.seed_value])


func _physics_process(delta: float) -> void:
	if _finished or _match == null or _match.ctx == null or _match.flow == null:
		return
	var ctx: MatchContext = _match.ctx
	if not _hooked:
		_hooked = true
		ctx.events.combatant_back_in.connect(_on_back_in)
	if ctx.phase == MatchStage.Phase.MATCH_OVER:
		_finish(ctx, "the match ended first")
		return
	if ctx.phase != MatchStage.Phase.PLAYING:
		return
	_elapsed += delta
	if not _wiped:
		if _elapsed >= _wipe_at:
			_wipe(ctx)
		return
	if ctx.combatants.enemies_of_team(_hunting_team(ctx)).is_empty():
		var captain: TeamCoordinator = TeamCoordinator.for_team(ctx, _hunting_team(ctx))
		if captain.is_hunting():
			_hunt_seconds += delta
	if _back_in.size() >= ctx.combatants.on_team(_wiped_team).size():
		_finish(ctx, "")
	elif _elapsed >= _limit:
		_finish(ctx, "not everyone was back in %ds" % int(_limit))


## Takes the whole team out in one frame.
func _wipe(ctx: MatchContext) -> void:
	_wiped = true
	var shooters: Array[Combatant] = ctx.combatants.on_team(_hunting_team(ctx))
	for victim: Combatant in ctx.combatants.on_team(_wiped_team):
		if victim.is_in_play():
			ctx.tags.apply_tag(victim.id, shooters[0].id, victim.chest_position())
	print("[spawn_camp] t=%d team %d wiped" % [int(_elapsed), _wiped_team])


func _hunting_team(ctx: MatchContext) -> int:
	for team_id: int in ctx.roster.team_ids():
		if team_id != _wiped_team:
			return team_id
	return _wiped_team


func _on_back_in(id: int, position: Vector3) -> void:
	var ctx: MatchContext = _match.ctx
	if not _wiped or ctx.roster.team_of(id) != _wiped_team or _back_in.has(id):
		return
	_back_in[id] = true
	_note_return_place(ctx, id, position)
	var base: Vector3 = ctx.map.base_position(_wiped_team)
	var inside: PackedStringArray = []
	var nearest: float = INF
	for enemy: Combatant in ctx.combatants.enemies_of_team(_wiped_team):
		var bot: BotBrain = enemy.brain as BotBrain
		if bot == null:
			continue
		var distance: float = BotField.flat_distance(enemy.global_position, base)
		nearest = minf(nearest, distance)
		if BotField.in_enemy_base(ctx, enemy.team_id, enemy.global_position):
			inside.append(
				(
					"%s (%s %s) at %.1f m"
					% [enemy.display_name, bot.debug_role(), bot.debug_state(), distance]
				)
			)
	_campers_met += inside.size()
	_nearest_met = minf(_nearest_met, nearest)
	print(
		(
			"[spawn_camp] t=%d %s back in at %s: nearest enemy %.1f m from the base, %d in its ring %s"
			% [
				int(_elapsed),
				ctx.roster.name_of(id),
				position.snapped(Vector3.ONE * 0.1),
				nearest,
				inside.size(),
				", ".join(inside)
			]
		)
	)


## How near the nearest enemy is to where a body came back, and whether it came back on
## top of somebody who is standing there.
func _note_return_place(ctx: MatchContext, id: int, position: Vector3) -> void:
	for enemy: Combatant in ctx.combatants.enemies_of_team(_wiped_team):
		_nearest_at_return = minf(_nearest_at_return, enemy.global_position.distance_to(position))
	for other: Combatant in ctx.combatants.in_play():
		if other.id != id and other.global_position.distance_to(position) < ON_TOP_METRES:
			_shared_places += 1


func _finish(ctx: MatchContext, problem: String) -> void:
	_finished = true
	var at_base: bool = ctx.comes_back_at_base(_wiped_team)
	print(
		(
			"[spawn_camp] RESULT back_in=%d in_ring_at_re_entry=%d nearest_to_base=%.1f m"
			% [_back_in.size(), _campers_met, _nearest_met]
		)
	)
	print(
		(
			"[spawn_camp] RESULT nearest_to_a_return=%.1f m on_top_of_somebody=%d hunt_while_wiped=%.1fs"
			% [_nearest_at_return, _shared_places, _hunt_seconds]
		)
	)
	var failures: PackedStringArray = []
	if problem != "":
		failures.append(problem)
	var too_near: float = ctx.return_rules().enemy_distance * 0.5
	if not at_base and _nearest_at_return < too_near:
		failures.append(
			"a body came back %.1f m from an enemy (under %.0f m)" % [_nearest_at_return, too_near]
		)
	if _shared_places > 0:
		failures.append("%d bodies came back on top of somebody" % _shared_places)
	if at_base and _campers_met > 0:
		failures.append("%d enemy bots stood in the base ring at a re-entry" % _campers_met)
	if _hunt_seconds > 0.0:
		failures.append("the other team hunted for %.1fs with nobody in play" % _hunt_seconds)
	for failure: String in failures:
		print("[spawn_camp] FAIL: ", failure)
	print("[spawn_camp] %s" % ("PASS" if failures.is_empty() else "FAILED (%d)" % failures.size()))
	get_tree().quit(0 if failures.is_empty() else 1)
