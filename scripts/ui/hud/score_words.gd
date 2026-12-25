class_name HudScoreWords
extends RefCounted
## The words the HUD uses for the score: what a mode counts, and what it takes to win.


## What one of a team's score is called in a mode: "tag" or "round". Never "point": the
## game has no points, only the thing it counts.
static func point_word(config: ModeConfig) -> String:
	return "round" if config.uses_rounds() else "tag"


## What it takes to win, for the line under the score and the card at the countdown.
static func goal(config: ModeConfig) -> String:
	if config.uses_rounds():
		return "First to %d rounds" % config.rounds_to_win
	if config.score_to_win > 0:
		return "First to %d tags" % config.score_to_win
	if config.time_limit_seconds > 0:
		return "Most tags when time runs out"
	return ""
