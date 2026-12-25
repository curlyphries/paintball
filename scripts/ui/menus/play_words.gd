class_name PlayWords
extends RefCounted
## The plain-language explanations shown next to each Play screen choice.

## The row that asks where you come back when you are tagged, in a mode that lets you
## come back and gives your team a base. The choices are in the order of
## MatchOptions.WhenTagged.
const WHEN_TAGGED_TITLE := "When you're tagged"
const WHEN_TAGGED_LABELS: PackedStringArray = ["Come back somewhere new", "Come back at your base"]
const WHEN_TAGGED_HINTS: PackedStringArray = [
	"You vanish in a puff of paint and come back at a fresh place on the map.",
	"You vanish in a puff of paint and come back at your own base.",
]
## The same choices, short enough for the one line by the Play button. The usual one
## adds nothing there: that line is full already, and the row above says it.
const WHEN_TAGGED_SHORT: PackedStringArray = ["", "Back at your base."]
const PAINT_LABELS: PackedStringArray = ["Team", "Marker"]
const PAINT_HINTS: PackedStringArray = [
	"Paint takes the colour of the team that fired it.",
	"Each marker leaves its own colour of paint.",
]
## The same choice when everyone is on their own and there are no teams to colour by.
const SOLO_PAINT_LABELS: PackedStringArray = ["Player", "Marker"]
const SOLO_PAINT_HINTS: PackedStringArray = [
	"Paint takes the colour of the player who fired it.",
	"Each marker leaves its own colour of paint.",
]
const MARKER_TITLE := "Marker"


## What a marker is good at on one line and its numbers on the next, in the same words
## the match uses.
static func marker_hint(def: WeaponDef) -> String:
	var lines: PackedStringArray = []
	var first: String = HudLoadoutWords.kind_and_use(def)
	if not first.is_empty():
		lines.append(first)
	lines.append(HudLoadoutWords.short_numbers(def))
	return "\n".join(lines)


## What a difficulty feels like. Uses the profile's own description if it has one.
static func difficulty_hint(profile: BotProfile) -> String:
	var written: Variant = profile.get(&"description")
	if written is String and not (written as String).is_empty():
		return written as String
	var accuracy: float = (profile.accuracy_min + profile.accuracy_max) * 0.5
	return "Bots land about %d%% of their shots." % roundi(accuracy * 100.0)


## The mode in plain words, built from its rules and from how the player chose to come
## back after a tag, so the line can never say something the choices don't do.
static func mode_hint(config: ModeConfig, chosen: MatchOptions.WhenTagged) -> String:
	var parts: PackedStringArray = []
	parts.append("Two teams." if config.is_team_mode() else "Everyone for themselves.")
	var job: String = what_you_do(config)
	if job != "":
		parts.append(job)
	parts.append(when_tagged(config, chosen))
	parts.append(how_to_win(config))
	return " ".join(parts)


## What you are there to do, where "tag the others" doesn't say it all: in Team Deathmatch
## the tags are the score. Kept short on purpose. The whole hint has to fit two lines on the
## Play screen, or the screen outgrows 720 lines.
static func what_you_do(config: ModeConfig) -> String:
	return "Every tag scores." if config.kind == ModeConfig.Kind.TEAM_DEATHMATCH else ""


## What happens to you when you are tagged. Short on purpose: a few more words and
## Team Deathmatch's hint takes a third line.
static func when_tagged(config: ModeConfig, chosen: MatchOptions.WhenTagged) -> String:
	if config.respawn_policy == ModeConfig.RespawnPolicy.NONE:
		return "Get tagged and you're out until the next round."
	var wait: String = _seconds(config.respawn_seconds)
	if not config.asks_where_to_come_back():
		return "Get tagged and you're back in after %s." % wait
	if chosen == MatchOptions.WhenTagged.AT_BASE:
		return "Get tagged and you come back at your base after %s." % wait
	return "Get tagged and you come back somewhere new after %s." % wait


## How the match is won, as a whole sentence or two.
static func how_to_win(config: ModeConfig) -> String:
	if config.uses_rounds():
		var text: String = "The last team with a player in wins the round. "
		text += "First to %d rounds wins." % config.rounds_to_win
		if config.round_seconds > 0:
			text += " A round lasts up to %s." % _minutes(config.round_seconds)
		return text
	var who: String = "First team" if config.is_team_mode() else "First player"
	var clock: String = _minutes(config.time_limit_seconds)
	if config.score_to_win > 0 and config.time_limit_seconds > 0:
		return "%s to %d tags wins, or the most tags after %s." % [who, config.score_to_win, clock]
	if config.score_to_win > 0:
		return "%s to %d tags wins." % [who, config.score_to_win]
	if config.time_limit_seconds > 0:
		return "Most tags after %s wins." % clock
	return "There is no score to reach and no clock."


## The same, short enough for the line next to the Play button. "First to 20 tags, or most
## after 5 minutes." is kept this short on purpose: the footer it sits in has one line, and
## with "Back at your base." after it a longer one wraps and pushes the Play screen past 720
## lines.
static func win_summary(config: ModeConfig) -> String:
	if config.uses_rounds():
		return _rounds_summary(config)
	var clock: String = _minutes(config.time_limit_seconds)
	if config.score_to_win > 0 and config.time_limit_seconds > 0:
		return "First to %d tags, or most after %s." % [config.score_to_win, clock]
	if config.score_to_win > 0:
		return "First to %d tags." % config.score_to_win
	if config.time_limit_seconds > 0:
		return "Most tags after %s." % clock
	return "No score to reach, no clock."


static func _rounds_summary(config: ModeConfig) -> String:
	if config.round_seconds > 0:
		return (
			"First to %d rounds, %s a round."
			% [config.rounds_to_win, _minutes(config.round_seconds)]
		)
	return "First to %d rounds." % config.rounds_to_win


## "5 minutes", "1 minute", or "90 seconds" when it isn't a whole number of minutes.
static func _minutes(seconds: int) -> String:
	if seconds % 60 != 0:
		return "%d seconds" % seconds
	var minutes: int = maxi(seconds / 60, 1)
	return "%d minute%s" % [minutes, "" if minutes == 1 else "s"]


static func _seconds(seconds: float) -> String:
	if seconds > 1.0 and absf(seconds - roundf(seconds)) > 0.05:
		return "%.1f seconds" % seconds
	var whole: int = maxi(roundi(seconds), 1)
	return "%d second%s" % [whole, "" if whole == 1 else "s"]
