class_name HudMatchSummary
extends RefCounted
## Works out the words for the end screen: the headline, why it ended, the final score, the
## top player, how your own match went and where the way out leads.

const PLAY_SCREEN := "play_menu.tscn"

var _ctx: MatchContext


func _init(ctx: MatchContext) -> void:
	_ctx = ctx


## VICTORY, DEFEAT or TIE for somebody who played; "<side> wins" for somebody watching.
func headline(result: int) -> String:
	var decided: bool = _ctx.roster.team_ids().has(result)
	if not _ctx.roster.has_member(_ctx.local_id):
		return "%s wins" % HudNames.team(_ctx, result) if decided else "Tie"
	if not decided:
		return "TIE"
	return "VICTORY" if result == _ctx.local_team() else "DEFEAT"


func headline_color(result: int) -> Color:
	if not _ctx.roster.team_ids().has(result):
		return HudStyle.TEXT
	if not _ctx.roster.has_member(_ctx.local_id):
		return HudNames.team_color(_ctx, result)
	return HudStyle.GOOD if result == _ctx.local_team() else HudStyle.BAD


## One line with every side's score in its colour, or the winner's tags in free-for-all.
## The score is named for what the mode counts: tags or rounds.
func final_score(result: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	if not _ctx.config.is_team_mode():
		row.add_child(HudStyle.label(solo_line(result), 24))
		return row
	row.add_child(HudStyle.label(score_title(), 24, HudStyle.DIM))
	var team_ids: Array[int] = _ctx.roster.team_ids()
	for index: int in team_ids.size():
		var team_id: int = team_ids[index]
		if index > 0:
			row.add_child(HudStyle.label("·", 24, HudStyle.DIM))
		var text: String = (
			"%s %d" % [_ctx.roster.team_name(team_id), _ctx.scores.team_points(team_id)]
		)
		row.add_child(HudStyle.label(text, 24, HudNames.team_color(_ctx, team_id)))
	return row


## What the team score line counts: "Tags:" or "Rounds:".
func score_title() -> String:
	return "%s:" % _counted(HudScoreWords.point_word(_ctx.config), 2).capitalize()


## The player at the top of the table: "Top player: Ana · 5 tags · 40% of shots on target".
## "" if nobody tagged anybody, and if it was you, because own_match() says that.
func top_player() -> String:
	var id: int = HudStandings.leader_id(_ctx)
	if id < 0 or id == _ctx.local_id:
		return ""
	var tags: int = HudStandings.tags_of(_ctx, id)
	var parts: PackedStringArray = [
		"Top player: %s" % HudNames.display(_ctx, id),
		"%d %s" % [tags, _counted("tag", tags)],
		_on_target(id),
	]
	return " · ".join(parts)


## Your own match: "You: 4 tags · 3 outs · 31% of shots on target", or "You were the top
## player: ..." if you were. "" for somebody who only watched.
func own_match() -> String:
	var id: int = _ctx.local_id
	if not _ctx.roster.has_member(id):
		return ""
	var row: Dictionary = HudStandings.row_of(_ctx, id)
	var tags: int = row.get("tags", 0)
	var outs: int = row.get("outs", 0)
	var parts: PackedStringArray = [
		"%d %s" % [tags, _counted("tag", tags)],
		"%d %s" % [outs, _counted("out", outs)],
		_on_target(id),
	]
	var is_top: bool = HudStandings.leader_id(_ctx) == id
	return "%s: %s" % ["You were the top player" if is_top else "You", " · ".join(parts)]


## One line on why the match stopped: "Red reached 10 tags", "Blue won 3 rounds" or "Time
## ran out". "" when none of those is what happened.
func reason(result: int) -> String:
	var decided: bool = _ctx.roster.team_ids().has(result)
	var top: int = _ctx.scores.top_team_points()
	var who: String = HudNames.team(_ctx, result) if decided else ""
	if _ctx.config.uses_rounds():
		if decided and top >= _ctx.config.rounds_to_win:
			return "%s won %d round%s" % [who, top, "" if top == 1 else "s"]
		return ""
	if _reached_target(result):
		return "%s reached %d %s" % [who, top, _counted("tag", top)]
	if _ctx.clock.limited and _ctx.clock.has_expired():
		return "Time ran out"
	return ""


## True when reason() already gives the whole free-for-all result, so the score line under
## it would only say the same thing again.
func reason_covers_score(result: int) -> bool:
	return not _ctx.config.is_team_mode() and _reached_target(result)


func _reached_target(result: int) -> bool:
	var target: int = _ctx.config.score_to_win
	if _ctx.config.uses_rounds() or not _ctx.roster.team_ids().has(result):
		return false
	return target > 0 and _ctx.scores.top_team_points() >= target


func _on_target(id: int) -> String:
	return "%d%% of shots on target" % roundi(_ctx.stats.accuracy_percent(id))


static func _counted(word: String, count: int) -> String:
	return word if count == 1 else word + "s"


## What to call the button that leaves, named for where it goes.
static func leave_words(options: MatchOptions) -> String:
	if options.networked:
		return "Back to the room"
	if options.return_scene.ends_with(PLAY_SCREEN):
		return "Change match"
	return "Main menu"


## The result when everyone is on their own: "You win with 12 tags" or "Level at 9 tags".
func solo_line(result: int) -> String:
	var top: int = _ctx.scores.top_team_points()
	var decided: bool = _ctx.roster.team_ids().has(result)
	var winner: String = HudNames.team(_ctx, result) if decided else ""
	var verb: String = "win" if winner == "You" else "wins"
	if not decided:
		return "Level at %d %s" % [top, _counted("tag", top)]
	return "%s %s with %d %s" % [winner, verb, top, _counted("tag", top)]
