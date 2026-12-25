class_name Announcer
extends Node
## Watches the score and the clock and calls out the moments worth a banner or a stinger.

const ONE_MINUTE := 60

var _ctx: MatchContext
var _leader: int = ScoreKeeper.TIE
var _match_point_called: Dictionary[int, bool] = {}


func setup(ctx: MatchContext) -> void:
	_ctx = ctx
	_ctx.events.clock_tick.connect(_on_clock_tick)
	_ctx.events.score_changed.connect(_on_score_changed)


func _on_clock_tick(seconds_left: int) -> void:
	if seconds_left == ONE_MINUTE and _ctx.clock.limited:
		_ctx.events.announcement.emit(&"one_minute_left")


func _on_score_changed() -> void:
	if not _ctx.is_playing() or not _ctx.config.is_team_mode():
		return
	var leader: int = _ctx.scores.leader()
	if leader != _leader and leader != ScoreKeeper.TIE and _leader != ScoreKeeper.TIE:
		_ctx.events.announcement.emit(&"lead_change")
	if leader != ScoreKeeper.TIE or _leader == ScoreKeeper.TIE:
		_leader = leader
	var target: int = (
		_ctx.config.rounds_to_win if _ctx.config.uses_rounds() else _ctx.config.score_to_win
	)
	if target <= 1:
		return
	for team_id: int in _ctx.roster.team_ids():
		if _ctx.scores.team_points(team_id) == target - 1 and not _match_point_called.has(team_id):
			_match_point_called[team_id] = true
			_ctx.events.announcement.emit(&"match_point")
